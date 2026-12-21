'use client';
import { readPinned } from './dashboard/_nucleo/organizacion/perfil-anclado';
import { suggestedModules } from './business-catalog';
// =====================================================================
//  Veltrix · Sistema de acceso conectado a Supabase
//
//  Mantiene EXACTAMENTE los mismos nombres que usaban las pantallas
//  (useVeltrixAuth, login, registerCompany, addWorkerToCompany, ...),
//  pero ahora los datos viven en la base de datos real, no en el navegador.
//  La versión anterior (demo con localStorage) quedó en /respaldo.
// =====================================================================
import { useEffect, useSyncExternalStore } from 'react';
import { supabase, rpc } from '../lib/supabase';
import { COUNTRIES, CountryCode, TaxRegimeId, BusinessSectorId } from './language-selector';
import { recargarEn } from '../lib/hooks';

export type UserRole = 'superadmin' | 'owner' | 'cashier' | 'vendor' | 'collector' | 'supervisor' | 'manager' | 'waiter' | 'kitchen' | 'technician'
  | 'storekeeper' | 'accountant' | 'director' | 'secretary' | 'reception' | 'delivery' | 'housekeeping' | 'instructor' | 'teacher' | 'professional' | 'support' | 'none'; // none: sin acceso activo (usuario desactivado o empresa sin terminar)

// Panel de inicio de cada rol (un solo botón "Ingresar" para todos).
// El administrador que ancló uno de sus perfiles propios entra directo a ese panel (con su userId).
export function homeForRole(role: UserRole, userId?: string): string {
  switch (role) {
    case 'superadmin': return '/dashboard/admin';
    case 'owner': return readPinned(userId) ?? '/dashboard/owner';
    case 'supervisor': return '/dashboard/supervisor';
    case 'manager': return '/dashboard/supervisor';
    case 'cashier': return '/dashboard/cashier';
    case 'reception': return '/dashboard/cashier';
    case 'delivery': return '/dashboard/collector/entregas';
    case 'collector': return '/dashboard/collector';
    case 'waiter': return '/dashboard/waiter';
    case 'kitchen': return '/dashboard/kitchen';
    case 'technician': return '/dashboard/workshop';
    case 'housekeeping': return '/dashboard/housekeeping';
    case 'instructor': return '/dashboard/instructor';
    case 'teacher': return '/dashboard/teacher';
    case 'professional': return '/dashboard/professional';
    case 'storekeeper': return '/dashboard/storekeeper';
    case 'accountant': return '/dashboard/accountant';
    case 'support': return '/dashboard/admin/soporte';
    case 'director': return '/dashboard/director';
    case 'secretary': return '/dashboard/secretary';
    case 'vendor': return '/dashboard/vendor';
    default: return '/ingresar';
  }
}

export interface WorkerAccount {
  id: string;
  companyId: string;
  name: string;
  email: string;
  password: string; // ya no se guarda: siempre vacío (la clave vive en Supabase Auth)
  role: 'cashier' | 'vendor' | 'collector' | 'supervisor';
  active: boolean;
}

export interface TenantCompany {
  id: string;        // id de la empresa (companies.id); para el superadmin, id de la organización
  orgId: string;
  name: string;
  taxId: string;
  type: string;
  countryCode: CountryCode;
  regime: TaxRegimeId;
  sector: BusinessSectorId;
  modules: string[];
  plan: number;
  daysOverdue: number; // 0 = Activa | 1-7 = Gracia | 8-30 = Suspendida (solo lectura)
  /** Cuenta vencida sin pago: la empresa entera queda en solo lectura (la base rechaza toda escritura) */
  readOnly: boolean;
  ownerName: string;
  ownerEmail: string;
  ownerPassword: string; // siempre vacío
}

export interface ActiveSession {
  userId: string;
  name: string;
  email: string;
  role: UserRole;
  companyId: string | null;
  alsoRoles?: UserRole[]; // roles propios: funciones de otros roles que también cubre
  demo?: { niche: string; name: string }; // el superadmin está dentro de un negocio de demostración (zona de pruebas)
  /** Superadmin y equipo de la plataforma: falta vincular la aplicación de autenticación ('enroll') o escribir su código en esta sesión ('verify') */
  mfa?: 'enroll' | 'verify';
}

/** Resultado de crear la cuenta: el registro muestra el motivo en su propia pantalla (no en una ventana emergente). */
export type RegistroResultado =
  | { ok: true }
  | { ok: false; motivo: 'correo_existe' | 'confirmar_correo' | 'error'; detalle?: string };

type NewCompany = {
  name: string; taxId: string; type: string; plan: number; modules: string[];
  ownerName: string; ownerEmail: string; ownerPassword: string;
  categories?: string[];   // rubros elegidos (business-catalog.ts)
  planCode?: string;       // plan recomendado: la prueba de 14 días empieza ya en ese plan
};

const PENDING_KEY = 'veltrix_pending_org';
const DAY = 24 * 60 * 60 * 1000;

// ---------- utilidades ----------
function readLocal(key: string): string | null {
  try { return localStorage.getItem(key); } catch { return null; }
}

function daysOverdueFrom(status: string, graceEndsAt: string | null): number {
  if (status === 'active') return 0;
  const ends = graceEndsAt ? new Date(graceEndsAt).getTime() : Date.now();
  if (status === 'past_due_grace') {
    const left = Math.ceil((ends - Date.now()) / DAY);
    return Math.min(7, Math.max(1, 7 - left));
  }
  return Math.min(30, 8 + Math.max(0, Math.floor((Date.now() - ends) / DAY)));
}

function regionFromBrowser() {
  let geo: string | null = null;
  try { geo = sessionStorage.getItem('veltrix_geo'); } catch { /* */ }
  const code = ((readLocal('veltrix_country') ?? geo) as CountryCode | null) ?? 'BO';
  const country = COUNTRIES.find((c) => c.code === code) ?? COUNTRIES[0];
  const regime = (readLocal('veltrix_tax_regime') as TaxRegimeId | null) ?? 'general';
  const sector = (readLocal('veltrix_sector') as BusinessSectorId | null) ?? 'standard';
  return { country, regime, sector };
}

function alertError(e: unknown) {
  const msg = e instanceof Error ? e.message : String(e);
  console.error('Veltrix:', msg);
  if (typeof window !== 'undefined') window.alert(msg);
}

// Crea la organización completa para el usuario ya autenticado
async function finishRegistration(details: NewCompany, email: string) {
  const { country, regime, sector } = regionFromBrowser();
  // La prueba de 14 días corre en el plan recomendado, con sus límites reales.
  await rpc('create_organization', {
    p_org_name: details.name,
    p_billing_email: email,
    p_plan_code: details.planCode || 'basic',
    p_full_name: details.ownerName,
    p_legal_name: details.name,
    p_country: country.code,
    p_currency: country.currency,
    p_tax_id: details.taxId || null,
  });
  const { data: userData } = await supabase.auth.getUser();
  const uid = userData.user?.id;
  if (uid) await supabase.from('profiles').update({ email }).eq('id', uid);
  // País y ciudad aproximados (por la conexión), para soporte; si falla no afecta el registro
  try {
    const { data: ses } = await supabase.auth.getSession();
    await fetch('/api/geo', { method: 'POST', headers: { Authorization: `Bearer ${ses.session?.access_token ?? ''}` } });
  } catch { /* */ }

  const { data: comp } = await supabase.from('companies').select('id').limit(1).single();
  if (comp) {
    await supabase.from('companies')
      .update({ business_type: details.type, business_categories: details.categories ?? [],
                tax_regime: regime, business_sector: sector,
                tax_rate: country.taxRate / 100 })
      .eq('id', comp.id);
    const mods = details.categories?.length ? Array.from(new Set([...suggestedModules(details.categories), 'finance'])) : null;
    await rpc('bootstrap_company', { p_company: comp.id, p_modules: mods });
  }
  // Si lo invitó otro negocio: 7 días de prueba y premio para quien invitó cuando pague
  try {
    const ref = localStorage.getItem('vx_ref');
    if (ref) { await rpc('apply_referral', { p_code: ref }); localStorage.removeItem('vx_ref'); }
  } catch { /* la invitación es opcional */ }
}

// ---------- hook principal ----------
// ----- Sesión guardada para poder abrir la app sin internet -----
const SESSION_KEY = 'vx_last_session';
function readCachedSession(): ActiveSession | null {
  try { return JSON.parse(localStorage.getItem(SESSION_KEY) ?? 'null'); } catch { return null; }
}
function writeCachedSession(s: ActiveSession | null) {
  try { if (s) localStorage.setItem(SESSION_KEY, JSON.stringify(s)); else localStorage.removeItem(SESSION_KEY); } catch { /* sin almacenamiento */ }
}
/* Con la sesión vencida y sin internet, supabase.auth.getSession() y getUser() intentan renovarla y se quedan esperando
 * hasta ~30 s cada vez (la app parece colgada). Por eso la sesión guardada se reconoce leyendo lo que Supabase dejó en el
 * teléfono, sin tocar la red. */
function storedUserId(): string | null {
  try {
    for (let i = 0; i < localStorage.length; i++) {
      const k = localStorage.key(i);
      if (k && /^sb-.+-auth-token$/.test(k)) return JSON.parse(localStorage.getItem(k) ?? 'null')?.user?.id ?? null;
    }
  } catch { /* sin almacenamiento */ }
  return null;
}
/** Sesión guardada de este teléfono, si sigue siendo la del usuario que ingresó */
function cachedSessionIfSignedIn(): ActiveSession | null {
  const c = readCachedSession();
  return c && c.userId === storedUserId() ? c : null;
}
/** Segundos que se espera a internet al abrir antes de seguir con la sesión guardada */
const ESPERA_RED_MS = 8000;
/** Zona de pruebas: al entrar o salir de una demo cambia el rol; se borra la copia guardada para que la pantalla espere al rol nuevo */
export function clearCachedSession() { writeCachedSession(null); }
function isOfflineError(e: { message?: string; name?: string }) {
  return (typeof navigator !== 'undefined' && !navigator.onLine)
    || /fetch|network|Retryable/i.test(`${e.name ?? ''} ${e.message ?? ''}`);
}

// ----- Sesión compartida por toda la app: se carga UNA vez y la usan todos los paneles -----
// Antes cada pantalla volvía a pedir la sesión y los datos al servidor; ahora hay un solo estado
// en memoria, que se valida en segundo plano y se refresca solo al entrar/salir o al sincronizar.
type AuthState = { companies: TenantCompany[]; workers: WorkerAccount[]; session: ActiveSession | null; loaded: boolean };
// Al hidratar se dibuja como en el servidor (sesión sin cargar) y enseguida con la del navegador
const AUTH_INICIAL: AuthState = { companies: [], workers: [], session: null, loaded: false };
let authState: AuthState = AUTH_INICIAL;
const authListeners = new Set<(s: AuthState) => void>();
const subscribeAuth = (cb: () => void) => { authListeners.add(cb); return () => { authListeners.delete(cb); }; };
const emitAuth = (patch: Partial<AuthState>) => { authState = { ...authState, ...patch }; authListeners.forEach((l) => l(authState)); };
const setCompanies = (v: TenantCompany[]) => { emitAuth({ companies: v }); try { localStorage.setItem(COMPANIES_KEY, JSON.stringify(v)); } catch { /* */ } };
const setWorkers = (v: WorkerAccount[]) => emitAuth({ workers: v });
const setSession = (v: ActiveSession | null) => emitAuth({ session: v });
const setLoaded = (v: boolean) => emitAuth({ loaded: v });
const COMPANIES_KEY = 'vx_last_companies';
let authInflight: Promise<ActiveSession | null> | null = null;
let authStarted = false;

/** Carga (o recarga) la sesión; si ya hay una carga en curso, se reutiliza */
export function loadAuth(): Promise<ActiveSession | null> {
  if (!authInflight) authInflight = loadAuthImpl().finally(() => { authInflight = null; });
  return authInflight;
}

/* ---------- Un usuario, un dispositivo (dueño/administrador: 2) ---------- */
const DEVICE_KEY = 'vx_device_id';
export function deviceId(): string {
  try {
    let id = localStorage.getItem(DEVICE_KEY);
    if (!id) { id = crypto.randomUUID(); localStorage.setItem(DEVICE_KEY, id); }
    return id;
  } catch { return 'sin-almacenamiento-' + Math.random().toString(36).slice(2, 12); }
}
function deviceLabel(): string {
  const ua = typeof navigator !== 'undefined' ? navigator.userAgent : '';
  const os = /iPhone|iPad/.test(ua) ? 'iOS' : /Android/.test(ua) ? 'Android' : /Windows/.test(ua) ? 'Windows' : /Mac/.test(ua) ? 'Mac' : /Linux/.test(ua) ? 'Linux' : 'Otro';
  const br = /Edg\//.test(ua) ? 'Edge' : /Chrome\//.test(ua) ? 'Chrome' : /Safari\//.test(ua) ? 'Safari' : /Firefox\//.test(ua) ? 'Firefox' : 'Navegador';
  return `${os} · ${br}`;
}
/** Registra el dispositivo. Devuelve 'ok', 'limit' (ya hay otro activo) o 'net' (sin conexión) */
async function registerThisDevice(): Promise<'ok' | 'limit' | 'net'> {
  const { error } = await supabase.rpc('register_device', { p_device: deviceId(), p_label: deviceLabel() });
  if (!error) return 'ok';
  if (/DEVICE_LIMIT/.test(error.message)) return 'limit';
  return 'net';
}
let deviceChecking = false;
/** Con conexión: confirma que este dispositivo sigue activo; si el dueño lo liberó, cierra la sesión */
async function checkThisDevice() {
  if (deviceChecking || typeof navigator === 'undefined' || !navigator.onLine) return;
  deviceChecking = true;
  try {
    const { data: s } = await supabase.auth.getSession();
    if (!s.session) return;
    const { data, error } = await supabase.rpc('check_device', { p_device: deviceId() });
    if (error) return; // sin red o servidor caído: no se cierra nada
    if (data === 'new') {
      const r = await registerThisDevice();
      if (r === 'limit') await endSessionForDevice();
    } else if (data === 'revoked') await endSessionForDevice();
  } catch { /* sin conexión */ } finally { deviceChecking = false; }
}
async function endSessionForDevice() {
  try { sessionStorage.setItem('vx_device_msg', '1'); } catch { /* */ }
  await supabase.auth.signOut();
  if (typeof window !== 'undefined') recargarEn('/ingresar');
}
function startDeviceWatch() {
  if (typeof window === 'undefined') return;
  const run = () => { if (document.visibilityState === 'visible') void checkThisDevice(); };
  window.addEventListener('online', () => setTimeout(run, 1500));
  document.addEventListener('visibilitychange', run);
  setInterval(run, 5 * 60 * 1000);
  setTimeout(run, 4000);
}

/** Primera vez: muestra al instante la sesión guardada en el teléfono y la valida en segundo plano */
async function startAuth() {
  if (authStarted) return;
  authStarted = true;
  const cached = cachedSessionIfSignedIn();
  if (cached) {
    let comps: TenantCompany[] = [];
    try { comps = JSON.parse(localStorage.getItem(COMPANIES_KEY) ?? '[]'); } catch { /* */ }
    emitAuth({ session: cached, companies: comps, loaded: true });
  }
  loadAuth();
  startDeviceWatch();
  supabase.auth.onAuthStateChange((event) => {
    if (event === 'SIGNED_OUT') {
      emitAuth({ session: null, companies: [], workers: [] });
      writeCachedSession(null);
      try { localStorage.removeItem(COMPANIES_KEY); } catch { /* */ }
    }
  });
}

async function loadAuthImpl(): Promise<ActiveSession | null> {
    // Sin internet (cobrador en la calle): se usa la última sesión guardada en el teléfono, sin esperar a la red
    if (typeof navigator !== 'undefined' && !navigator.onLine) {
      const cached = cachedSessionIfSignedIn();
      if (cached) { setSession(cached); setLoaded(true); return cached; }
    }
    const res = await Promise.race([supabase.auth.getUser(), new Promise<null>((r) => setTimeout(() => r(null), ESPERA_RED_MS))]);
    const authError = res?.error ?? (res ? null : new Error('network timeout'));
    if (authError && isOfflineError(authError)) {
      const cached = cachedSessionIfSignedIn();
      if (cached) { setSession(cached); setLoaded(true); return cached; }
    }
    const user = res?.data.user;
    if (!user) {
      setSession(null); setCompanies([]); setWorkers([]); setLoaded(true);
      return null;
    }

    const [{ data: admin }, { data: profile }, { data: myMems }, accessRes] = await Promise.all([
      supabase.from('platform_admins').select('user_id').eq('user_id', user.id).maybeSingle(),
      supabase.from('profiles').select('id, full_name, email, org_id').eq('id', user.id).maybeSingle(),
      supabase.from('memberships').select('role, company_id, org_id, extra_roles, custom_roles(also_roles)').eq('user_id', user.id)
        .eq('is_active', true).is('deleted_at', null),
      supabase.rpc('platform_access'),
    ]);
    // Cuentas de la plataforma: sus poderes exigen la verificación en dos pasos en esta sesión (la base la revisa en cada acción)
    const access = accessRes.data as { admin: boolean; staff: boolean; factor: boolean; aal2: boolean } | null;
    const mfa: ActiveSession['mfa'] = access && (access.admin || access.staff) && !access.aal2 ? (access.factor ? 'verify' : 'enroll') : undefined;

    // Zona de pruebas: el superadmin dentro de un negocio demo funciona como el rol elegido, no como superadmin
    const demo = admin ? await rpc<{ niche: string; name: string } | null>('admin_demo_state').catch(() => null) : null;
    const roles = (myMems ?? []).map((m) => m.role as string);
    const role: UserRole = admin && !demo ? 'superadmin'
      : access?.staff && !demo ? 'support'
      : roles.includes('owner') ? 'owner'
      : ((roles[0] ?? 'none') as UserRole);

    // ----- Empresas visibles -----
    const { data: orgs } = await supabase.from('organizations')
      .select('id, name, billing_email, subscription_status, grace_ends_at, plans(price_usd)');
    const { data: mods } = await supabase.from('org_modules').select('org_id, module').eq('enabled', true);
    const modsByOrg = new Map<string, string[]>();
    (mods ?? []).forEach((m) => modsByOrg.set(m.org_id, [...(modsByOrg.get(m.org_id) ?? []), m.module]));

    let list: TenantCompany[] = [];
    if (role === 'superadmin') {
      // El superadmin solo ve datos de suscripción, nunca la operación interna
      list = (orgs ?? []).map((o) => ({
        id: o.id, orgId: o.id, name: o.name, taxId: '', type: '', countryCode: 'BO' as CountryCode,
        regime: 'general' as TaxRegimeId, sector: 'standard' as BusinessSectorId,
        modules: modsByOrg.get(o.id) ?? [],
        plan: Number((o.plans as unknown as { price_usd: number } | null)?.price_usd ?? 0),
        daysOverdue: daysOverdueFrom(o.subscription_status, o.grace_ends_at),
        readOnly: o.subscription_status === 'suspended',
        ownerName: '', ownerEmail: o.billing_email, ownerPassword: '',
      }));
    } else {
      const { data: comps } = await supabase.from('companies')
        .select('id, org_id, legal_name, tax_id, country_code, tax_regime, business_type, business_sector')
        .is('deleted_at', null);
      const { data: owners } = await supabase.from('memberships').select('user_id, org_id').eq('role', 'owner');
      const ownerIds = (owners ?? []).map((o) => o.user_id);
      const { data: ownerProfiles } = ownerIds.length
        ? await supabase.from('profiles').select('id, full_name, email').in('id', ownerIds)
        : { data: [] as { id: string; full_name: string; email: string | null }[] };

      list = (comps ?? []).map((c) => {
        const o = (orgs ?? []).find((x) => x.id === c.org_id);
        const ownerId = (owners ?? []).find((x) => x.org_id === c.org_id)?.user_id;
        const op = (ownerProfiles ?? []).find((p) => p.id === ownerId);
        return {
          id: c.id, orgId: c.org_id, name: o?.name ?? c.legal_name, taxId: c.tax_id ?? '',
          type: c.business_type ?? '', countryCode: c.country_code as CountryCode,
          regime: (c.tax_regime ?? 'general') as TaxRegimeId,
          sector: (c.business_sector ?? 'standard') as BusinessSectorId,
          modules: modsByOrg.get(c.org_id) ?? [],
          plan: Number((o?.plans as unknown as { price_usd: number } | null)?.price_usd ?? 0),
          daysOverdue: o ? daysOverdueFrom(o.subscription_status, o.grace_ends_at) : 0,
          readOnly: o?.subscription_status === 'suspended',
          ownerName: op?.full_name ?? '', ownerEmail: op?.email ?? o?.billing_email ?? '', ownerPassword: '',
        };
      });

      // ----- Trabajadores (solo el dueño/supervisor los ve todos) -----
      const { data: mems } = await supabase.from('memberships')
        .select('user_id, company_id, role, is_active').neq('role', 'owner').is('deleted_at', null);
      const ids = Array.from(new Set((mems ?? []).map((m) => m.user_id)));
      const { data: profs } = ids.length
        ? await supabase.from('profiles').select('id, full_name, email, is_active').in('id', ids)
        : { data: [] as { id: string; full_name: string; email: string | null; is_active: boolean }[] };
      setWorkers((mems ?? []).map((m) => {
        const p = (profs ?? []).find((x) => x.id === m.user_id);
        return {
          id: m.user_id, companyId: m.company_id, name: p?.full_name ?? '', email: p?.email ?? '',
          password: '', role: m.role as WorkerAccount['role'],
          active: Boolean(m.is_active && (p?.is_active ?? true)),
        };
      }));
    }
    setCompanies(list);

    const companyId = (myMems ?? []).find((m) => m.company_id)?.company_id
      ?? list.find((c) => c.orgId === profile?.org_id)?.id ?? null;
    const alsoRoles: UserRole[] = [];
    if (role !== 'superadmin') {
      for (const m of (myMems ?? []) as unknown as { extra_roles?: string[] | null; custom_roles?: { also_roles?: string[] } | null }[]) {
        const list = role === 'owner' ? (m.extra_roles ?? []) : (m.custom_roles?.also_roles ?? []);
        for (const r of list) if (!alsoRoles.includes(r as UserRole)) alsoRoles.push(r as UserRole);
      }
    }
    // Recepción cubre la caja y Delivery cubre la ruta de cobro: entran a esas pantallas
    if (role === 'reception' && !alsoRoles.includes('cashier')) alsoRoles.push('cashier');
    // En el rubro taller, Recepción también atiende las órdenes de trabajo (asesor de servicio)
    if (role === 'reception' && !alsoRoles.includes('technician')) alsoRoles.push('technician');
    if (role === 'delivery' && !alsoRoles.includes('collector')) alsoRoles.push('collector');
    // Gerente entra al panel de gestión de la sucursal (el mismo del supervisor)
    if (role === 'manager' && !alsoRoles.includes('supervisor')) alsoRoles.push('supervisor');
    const s: ActiveSession = {
      userId: user.id,
      name: profile?.full_name ?? user.email ?? '',
      email: user.email ?? '',
      role,
      companyId: role === 'superadmin' ? null : companyId,
      alsoRoles,
      demo: demo ? { niche: demo.niche, name: demo.name } : undefined,
      mfa: role === 'superadmin' || role === 'support' ? mfa : undefined,
    };
    setSession(s);
    setLoaded(true);
    writeCachedSession(s);
    return s;
}

export function useVeltrixAuth() {
  const snap = useSyncExternalStore(subscribeAuth, () => authState, () => AUTH_INICIAL);
  useEffect(() => { startAuth(); }, []);
  const { companies, workers, session, loaded } = snap;
  const load = loadAuth;

  const login = async (
    emailInput: string,
    passInput: string
  ): Promise<{ ok: boolean; error?: string; code?: 'device' | 'net'; session?: ActiveSession }> => {
    const email = emailInput.trim().toLowerCase();
    const { error } = await supabase.auth.signInWithPassword({ email, password: passInput.trim() });
    if (error) return { ok: false, error: 'Correo o contraseña incorrectos.' };
    const dev = await registerThisDevice();
    if (dev !== 'ok') {
      await supabase.auth.signOut();
      setSession(null);
      return { ok: false, code: dev === 'limit' ? 'device' : 'net', error: dev === 'limit' ? 'Esta cuenta ya está abierta en otro dispositivo.' : 'Se necesita conexión a internet para ingresar.' };
    }

    // Si se registró con confirmación por correo, termina de crear su empresa ahora
    try {
      const pending = readLocal(PENDING_KEY);
      if (pending) {
        const details = JSON.parse(pending) as NewCompany;
        const { data: prof } = await supabase.from('profiles').select('org_id').maybeSingle();
        if (details.ownerEmail.toLowerCase() === email && !prof?.org_id) {
          await finishRegistration(details, email);
        }
        localStorage.removeItem(PENDING_KEY);
      }
    } catch (e) { alertError(e); }

    const s = await load();
    if (!s) return { ok: false, error: 'No se pudo cargar la sesión.' };
    if (s.role !== 'superadmin' && s.role !== 'owner') {
      const my = companies.find((c) => c.id === s.companyId);
      if (my && my.daysOverdue > 7) {
        // Suspendida: puede entrar en modo solo lectura (la base bloquea las escrituras)
        console.warn('Veltrix: suscripción suspendida, modo solo lectura');
      }
    }
    return { ok: true, session: s };
  };

  const logout = async () => {
    // Libera este dispositivo; sin conexión no alcanza y el dueño lo libera desde Equipo
    try { if (navigator.onLine) await supabase.rpc('release_device', { p_device: deviceId() }); } catch { /* */ }
    await supabase.auth.signOut();
    try { sessionStorage.removeItem('vx-mgr-home'); } catch { /* */ }
    setSession(null);
    if (typeof window !== 'undefined') recargarEn('/');
  };

  async function registerCompany(newComp: NewCompany): Promise<RegistroResultado> {
    const email = newComp.ownerEmail.trim().toLowerCase();
    const { data, error } = await supabase.auth.signUp({
      email,
      password: newComp.ownerPassword,
      options: { data: { full_name: newComp.ownerName } },
    });
    if (error) {
      console.error('Veltrix:', error.message);
      const existe = error.code === 'user_already_exists' || error.code === 'email_exists' || /already registered/i.test(error.message);
      return { ok: false, motivo: existe ? 'correo_existe' : 'error', detalle: error.message };
    }

    if (!data.session) {
      // Supabase pide confirmar el correo: guardamos los datos y se completa al primer ingreso
      try { localStorage.setItem(PENDING_KEY, JSON.stringify({ ...newComp, ownerPassword: '' })); } catch {}
      return { ok: false, motivo: 'confirmar_correo' };
    }
    try {
      await finishRegistration(newComp, email);
      await load();
      return { ok: true };
    } catch (e) {
      const detalle = e instanceof Error ? e.message : String(e);
      console.error('Veltrix:', detalle);
      return { ok: false, motivo: 'error', detalle };
    }
  }

  const addWorkerToCompany = async (worker: Omit<WorkerAccount, 'id' | 'active'>) => {
    try {
      const { data: s } = await supabase.auth.getSession();
      const res = await fetch('/api/workers', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${s.session?.access_token ?? ''}` },
        body: JSON.stringify(worker),
      });
      const body = await res.json();
      if (!res.ok) throw new Error(body.error ?? 'No se pudo crear el trabajador');
      await load();
    } catch (e) { alertError(e); }
  };

  const toggleWorkerStatus = async (workerId: string) => {
    const w = workers.find((x) => x.id === workerId);
    if (!w) return;
    const { error } = await supabase.from('profiles').update({ is_active: !w.active }).eq('id', workerId);
    if (error) alertError(error); else await load();
  };

  // Solo el superadmin (o la pasarela de pago) cambia el estado de suscripción
  const updateCompanyOverdue = async (companyOrOrgId: string, daysOverdue: number) => {
    const c = companies.find((x) => x.id === companyOrOrgId);
    const orgId = c?.orgId ?? companyOrOrgId;
    const patch = daysOverdue <= 0
      ? { subscription_status: 'active', grace_ends_at: null }
      : daysOverdue <= 7
        ? { subscription_status: 'past_due_grace', grace_ends_at: new Date(Date.now() + (7 - daysOverdue) * DAY).toISOString() }
        : { subscription_status: 'suspended', grace_ends_at: new Date(Date.now() - (daysOverdue - 8) * DAY).toISOString() };
    const { error } = await supabase.from('organizations').update(patch).eq('id', orgId);
    if (error) alertError(error); else await load();
  };

  return {
    loaded,
    companies,
    workers,
    session,
    login,
    logout,
    registerCompany,
    addWorkerToCompany,
    toggleWorkerStatus,
    updateCompanyOverdue,
    reload: load,
  };
}

/** La empresa del usuario está vencida (solo lectura): cada rol ve el aviso y no se deja anotar nada */
export function useSoloLectura(): boolean {
  const { session, companies } = useVeltrixAuth();
  return !!companies.find((c) => c.id === session?.companyId)?.readOnly;
}
