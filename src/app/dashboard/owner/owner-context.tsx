'use client';
import { useOrgServices } from '../_nucleo/organizacion/org-services';
import { modoEntrega, conModoEntrega } from '../_rubros/delivery/modo-entrega';
import { usePerfilTaller, conPerfilTaller } from '../_rubros/taller/perfil';
import Link from 'next/link';
import { createContext, useCallback, useContext, useEffect, useState } from 'react';
import { usePathname, useRouter } from 'next/navigation';
import { useVeltrixAuth, homeForRole } from '../../auth-system';
import { supabase, rpc } from '../../../lib/supabase';
import { AppShell, NavItem, navHas } from '../_nucleo/interfaz/shell';
import { useT } from '../../i18n';
import { Spinner } from '../../spinner';
import { accountMoney } from '../../plan-money';
import { allFoodCategories } from '../_nucleo/organizacion/rubro-comida';
import { useOrgCredit } from '../_nucleo/organizacion/org-credit';
import { RUBRO_ROLES, suggestedRoles } from '../../business-catalog';
import { POS_NAV, conPuntoDeVenta, esCobranza } from '../_nucleo/organizacion/rubro-modulos';
import { useLoadOnOpen, useAhora } from '../../../lib/hooks';

export type Overview = {
  org: {
    name: string; plan_code: string; plan_name: string; price_usd: number;
    status: 'active' | 'past_due_grace' | 'suspended';
    trial_ends_at: string | null; next_billing_date: string | null; grace_ends_at: string | null;
    is_pilot?: boolean; founder_discount_pct?: number; founder_until?: string | null; price_now?: number;
    /** Precio original en la moneda de la cuenta: el que paga al terminar el piloto */
    price_list_local?: number;
    price_local?: number; currency?: string;
  };
  street?: { collectors: { used: number; max: number }; supervisors: { used: number; max: number }; manager_min?: number; manager_ok?: boolean } | null;
  usage: Record<'companies' | 'branches' | 'users' | 'storage_mb', { used: number; max: number | null }>;
  today: { currency: string; amount: number; count: number }[];
  open_shifts: number;
  pending_reversals: number;
  pending_settlements: number;
};

type Ctx = {
  orgId: string;
  overview: Overview | null;
  reload: () => Promise<void>;
  userName: string;
  modules: string[];
  /** Cargos que el dueño confirmó al registrar la empresa (vacío = sin restricción) */
  teamRoles: string[];
  storeEnabled: boolean;
  /** Delivery encendido en alguna sucursal (o rubro transporte): si no, nada de delivery se muestra */
  deliveryOn: boolean;
  /** Rubros que eligió el dueño al registrar la empresa */
  categories: string[];
  refreshTeamRoles: () => Promise<void>;
  /** Empresa de cobranza en calle pura (sin tienda, restaurante ni taller) */
  cobranza: boolean;
  /** Gerente de cobranza en calle usando el panel del administrador (solo con sus permisos) */
  manager: boolean;
  /** Para el gerente: si tiene el permiso; para el administrador siempre true */
  mgrCan: (key: string) => boolean;
};

const OwnerContext = createContext<Ctx | null>(null);
export function useOwner() {
  const c = useContext(OwnerContext);
  if (!c) throw new Error('useOwner fuera del panel del dueño');
  return c;
}

/** Igual que useOwner, pero devuelve null si no está dentro del panel del dueño (p. ej. el supervisor usando la misma pantalla) */
export function useOwnerOptional() { return useContext(OwnerContext); }

const NAV: NavItem[] = [
  { href: '/dashboard/owner', icon: '🏠', label: 'nav.home', group: 'nav.g.today' },
  { href: '/dashboard/owner/mensajes', icon: '💬', label: 'nav.messages', group: 'nav.g.today' },
  { href: '/dashboard/owner/ia', icon: '✨', label: 'nav.ai', group: 'nav.g.today' },
  { href: '/dashboard/owner/vender', icon: '🛒', label: 'nav.pos', module: POS_NAV, group: 'nav.g.sell' },
  { href: '/dashboard/owner/mesas', icon: '🍽️', label: 'nav.tables', module: 'restaurant', group: 'nav.g.sell' },
  { href: '/dashboard/owner/cocina', icon: '🔥', label: 'nav.kitchen', module: 'restaurant', group: 'nav.g.sell' },
  { href: '/dashboard/owner/entregas', icon: '🛵', label: 'nav.delivery', module: 'restaurant,retail,transport', group: 'nav.g.sell', delivery: true },
  { href: '/dashboard/owner/hotel', icon: '🏨', label: 'nav.hotel', module: 'lodging', group: 'nav.g.sell' },
  { href: '/dashboard/owner/inscripciones', icon: '🎟️', label: 'nav.members', module: 'membership', group: 'nav.g.sell' },
  { href: '/dashboard/owner/agenda', icon: '💇', label: 'nav.salon', module: 'salon', group: 'nav.g.sell' },
  { href: '/dashboard/owner/consultorio', icon: '🩺', label: 'nav.clinic', module: 'clinic', group: 'nav.g.sell' },
  { href: '/dashboard/owner/taller', icon: '🔧', label: 'nav.workshop', module: 'workshop', group: 'nav.g.sell' },
  { href: '/dashboard/owner/despacho', icon: '🚚', label: 'nav.dispatch', module: 'retail,distribution', group: 'nav.g.sell' },
  { href: '/dashboard/owner/rutas', icon: '🛵', label: 'nav.routes', module: 'field_collection', group: 'nav.g.sell' },
  { href: '/dashboard/owner/supervisores', icon: '🧑‍💼', label: 'nav.supervisors', module: 'field_collection', group: 'nav.g.sell' },
  { href: '/dashboard/owner/prestamos', icon: '💸', label: 'nav.loans', module: 'field_collection', group: 'nav.g.sell' },
  { href: '/dashboard/owner/mi-caja', icon: '🧮', label: 'nav.myCash', group: 'nav.g.sell' },
  { href: '/dashboard/owner/caja', icon: '💵', label: 'nav.cash', group: 'nav.g.sell' },
  { href: '/dashboard/owner/ventas', icon: '🧾', label: 'nav.sales', module: POS_NAV, group: 'nav.g.sell' },
  { href: '/dashboard/owner/clientes', icon: '🤝', label: 'nav.customers', group: 'nav.g.sell' },
  { href: '/dashboard/owner/productos', icon: '📦', label: 'nav.products', module: 'inventory', group: 'nav.g.business' },
  { href: '/dashboard/owner/inventario', icon: '🗃️', label: 'nav.inventory', module: 'inventory', group: 'nav.g.business' },
  { href: '/dashboard/owner/tienda', icon: '🛍️', label: 'nav.store', module: 'retail,restaurant,workshop', group: 'nav.g.business' },
  { href: '/dashboard/owner/sucursales', icon: '🏢', label: 'nav.branches', group: 'nav.g.business' },
  { href: '/dashboard/owner/reportes', icon: '📊', label: 'nav.reports', group: 'nav.g.reports' },
  { href: '/dashboard/owner/informes', icon: '📑', label: 'nav.informes', group: 'nav.g.reports' },
  { href: '/dashboard/owner/indicadores', icon: '🌎', label: 'nav.indicators', group: 'nav.g.reports' },
  { href: '/dashboard/owner/equipo', icon: '👥', label: 'nav.team', group: 'nav.g.team' },
  { href: '/dashboard/owner/permisos', icon: '🔐', label: 'nav.permissions', group: 'nav.g.team' },
  { href: '/dashboard/owner/plan', icon: '💳', label: 'nav.plan', group: 'nav.g.account' },
  { href: '/dashboard/owner/invitar', icon: '🎁', label: 'nav.invite', group: 'nav.g.account' },
  { href: '/dashboard/owner/ayuda', icon: '🎧', label: 'nav.help', group: 'nav.g.account' },
];

// Gerente (cobranza en calle): pantallas del panel del administrador que puede abrir y el permiso que pide cada una
const MANAGER_PAGES: { path: string; keys: string[] }[] = [
  // Rutas: siempre (es su panel de gestión); cada acción dentro de la ruta pide su permiso
  { path: '/dashboard/owner/rutas', keys: [] },
  { path: '/dashboard/owner/ruta', keys: [] },
  { path: '/dashboard/owner/supervisores', keys: ['routes.assign', 'perms.manage', 'reports.supervisors'] },
  { path: '/dashboard/owner/supervisor', keys: ['routes.assign', 'perms.manage', 'reports.supervisors'] },
  { path: '/dashboard/owner/permisos', keys: ['perms.manage'] },
];

const DAY = 86_400_000;
/** El pago con fecha 'YYYY-MM-DD' vence hoy o en los próximos 7 días */
const dueWithin7 = (date: string, now: number) => {
  const end = new Date(date.slice(0, 10) + 'T23:59:59').getTime();
  return end >= now && end - now < 8 * DAY;
};
/** Pantallas que viven como pestañas dentro de "Punto de venta" */
const POS_INSIDE = ['/dashboard/owner/mesas', '/dashboard/owner/mi-caja', '/dashboard/owner/caja', '/dashboard/owner/ventas'];


/** Pega los perfiles propios del administrador justo antes de Rutas, en su mismo grupo del menú:
 *  primero lo suyo (Mi ruta, Supervisión) y después la gestión de sus trabajadores. */
function withOwnRoles(items: NavItem[], own: NavItem[]): NavItem[] {
  const at = items.findIndex((n) => n.href.endsWith('/rutas') || n.href.endsWith('/supervisores'));
  if (!own.length || at < 0) return [...items, ...own];
  const group = items[at].group;
  return [...items.slice(0, at), ...own.map((n) => ({ ...n, group })), ...items.slice(at)];
}

/** Menú del gerente: sus rutas (panel de supervisión) + la gestión que el administrador le permitió */
function managerNav(can: (k: string) => boolean, routes: { id: string; name: string }[], sups: { membership_id: string; name: string }[]): NavItem[] {
  const out: NavItem[] = [];
  out.push({ href: '/dashboard/owner/rutas', icon: '🛵', label: 'nav.routes', group: 'nav.g.routesSup', children: routes.map((r) => ({ href: `/dashboard/owner/ruta?r=${r.id}`, label: r.name })) });
  if (can('routes.assign') || can('perms.manage') || can('reports.supervisors')) out.push({ href: '/dashboard/owner/supervisores', icon: '🧑‍💼', label: 'nav.supervisors', group: 'nav.g.routesSup', children: sups.map((x) => ({ href: `/dashboard/owner/supervisor?s=${x.membership_id}`, label: x.name })) });
  if (can('perms.manage')) out.push({ href: '/dashboard/owner/permisos', icon: '🔐', label: 'nav.permissions', group: 'nav.g.team' });
  out.push({ href: '/dashboard/supervisor/reportes', icon: '📊', label: 'nav.reports', group: 'nav.g.reports' });
  out.push({ href: '/dashboard/supervisor/mensajes', icon: '💬', label: 'nav.messages' });
  // Sus rutas en la calle (supervisar, bloquear cobradores) según sus permisos
  out.push({ href: '/dashboard/supervisor', icon: '📍', label: 'sp.title', group: 'nav.g.routesSup' });
  return out;
}

export function OwnerProvider({ children }: { children: React.ReactNode }) {
  const router = useRouter();
  const { t } = useT();
  const { loaded, session, logout } = useVeltrixAuth();
  const [orgId, setOrgId] = useState<string>('');
  const [overview, setOverview] = useState<Overview | null>(null);
  // El panel aparece ya con su aviso de suscripción: el contenido no baja después de mostrarse
  const [ovReady, setOvReady] = useState(false);
  const ahora = useAhora();
  const [noAccess, setDenied] = useState(false); // el gerente sin permisos de gestión
  const [modules, setModules] = useState<string[]>([]);
  const [storeEnabled, setStoreEnabled] = useState(false);
  const [deliveryOn, setDeliveryOn] = useState(false); // delivery encendido en alguna sucursal (restaurante o tienda)
  // Al encender o apagar el servicio Delivery en Permisos se vuelve a mirar (aparece o se va el rol Repartidor)
  const orgSvc = useOrgServices();
  const svcDelivery = orgSvc?.delivery;
  const modo = modoEntrega(orgSvc);
  const perfilT = usePerfilTaller();
  // Clientes y créditos: solo si el negocio vende a crédito (se enciende en Permisos)
  const usesCredit = useOrgCredit();
  const [teamRoles, setTeamRoles] = useState<string[]>([]);
  const [categories, setCategories] = useState<string[]>([]);
  const [routes, setRoutes] = useState<{ id: string; name: string }[]>([]);
  const [sups, setSups] = useState<{ membership_id: string; name: string }[]>([]);
  const pathname = usePathname() ?? '';
  const isMgr = session?.role === 'manager';
  const [mgr, setMgr] = useState<Record<string, boolean> | null>(null);
  const mgrCan = useCallback((key: string) => !isMgr || !!mgr?.[key], [isMgr, mgr]);

  // Solo se muestran las herramientas de los rubros que tiene activos la empresa
  useEffect(() => {
    if (!session || (session.role !== 'owner' && session.role !== 'manager')) return;
    rpc<string[]>('my_modules').then((m) => setModules(m ?? [])).catch(() => setModules([]));
  }, [session]);

  useEffect(() => {
    if (!orgId) return;
    rpc<boolean>('store_enabled', { p_org: orgId }).then((b) => setStoreEnabled(!!b)).catch(() => setStoreEnabled(false));
  }, [orgId]);
  useEffect(() => {
    if (!orgId) return;
    rpc<boolean>('org_delivery_on', { p_org: orgId }).then((b) => setDeliveryOn(!!b)).catch(() => setDeliveryOn(false));
  }, [orgId, modules, svcDelivery]);

  const refreshTeamRoles = useCallback(async () => {
    if (!orgId) return;
    try {
      const { data } = await supabase.from('organizations').select('onboarding').eq('id', orgId).limit(1);
      const onb = (data ?? [])[0]?.onboarding as { roles?: string[]; categories?: string[] } | null;
      // Cargos elegidos al registrarse, siempre dentro de la matriz del rubro: si el rubro ya no ofrece un cargo
      // (p. ej. Recepción en restaurante), no aparece en Equipo ni en Permisos. Los cargos generales se mantienen.
      const cats = onb?.categories ?? [];
      const ofRubros = new Set<string>(Object.values(RUBRO_ROLES).flat());
      const allowed = new Set<string>(suggestedRoles(cats));
      setTeamRoles((onb?.roles ?? []).filter((r) => !cats.length || !ofRubros.has(r) || allowed.has(r)));
      setCategories(onb?.categories ?? []);
    } catch { setTeamRoles([]); setCategories([]); }
  }, [orgId]);
  useLoadOnOpen(refreshTeamRoles);

  // Rutas de cobro activas: se despliegan debajo de "Rutas de cobro" en el menú
  const cobranza = esCobranza(modules);
  const fixedHome = cobranza && pathname === '/dashboard/owner';
  const planStrip = pathname === '/dashboard/owner' && !fixedHome;
  const posInside = !isMgr && conPuntoDeVenta(modules);
  useEffect(() => {
    if (!orgId || !modules.includes('field_collection')) return;
    const load = () => rpc<{ id: string; name: string }[]>('owner_routes', { p_org: orgId }).then((r) => setRoutes(r ?? [])).catch(() => setRoutes([]));
    load();
    rpc<{ membership_id: string; name: string }[]>('owner_supervisors', { p_org: orgId }).then((r) => setSups(r ?? [])).catch(() => setSups([]));
    window.addEventListener('vx-routes-changed', load);
    return () => window.removeEventListener('vx-routes-changed', load);
  }, [orgId, modules]);

  useEffect(() => {
    if (!loaded) return;
    if (!session) { router.replace('/ingresar'); return; }
    // Los demás roles van a su propio panel; el gerente entra solo con lo que le permiten (ver más abajo).
    // El supervisor no tiene panel de administración: se le muestra el aviso de acceso denegado.
    if (session.role !== 'owner' && session.role !== 'manager' && session.role !== 'supervisor') router.replace(homeForRole(session.role));
  }, [loaded, session, router]);

  const reload = useCallback(async () => {
    if (session?.role === 'manager') {
      // Gerente: su empresa y sus permisos de gestión (sin plan ni datos de la cuenta)
      let id = orgId;
      if (!id) {
        const { data } = await supabase.from('profiles').select('org_id').eq('id', session.userId).single();
        id = data?.org_id ?? '';
        setOrgId(id);
      }
      if (id) {
        try {
          const a = await rpc<Record<string, boolean> | null>('manager_access', { p_org: id });
          if (a) setMgr(a); else setDenied(true);
        } catch { setDenied(true); }
      }
      return;
    }
    if (!session || session.role !== 'owner') return;
    try {
      let id = orgId;
      if (!id) {
        const { data } = await supabase.from('profiles').select('org_id').eq('id', session.userId).single();
        id = data?.org_id ?? '';
        setOrgId(id);
      }
      if (id) {
        try { setOverview(await rpc<Overview>('owner_overview', { p_org: id })); } catch { /* sin conexión */ }
      }
    } finally { setOvReady(true); }
  }, [session, orgId]);

  useLoadOnOpen(reload);
  // Con internet muy lento no se espera más de 2,5 s: se muestra el panel y el aviso llega después
  useEffect(() => { const h = setTimeout(() => setOvReady(true), 2500); return () => clearTimeout(h); }, []);

  // Gerente: solo las pantallas que sus permisos abren; si no tiene ninguna, vuelve a su panel de rutas
  const mgrPages = MANAGER_PAGES.filter((p) => p.keys.length === 0 || p.keys.some((k) => mgr?.[k]));
  const mgrAllowed = mgrPages.some((p) => pathname === p.path || pathname.startsWith(p.path + '/'));
  useEffect(() => {
    if (!isMgr || !mgr || mgrAllowed) return;
    router.replace(mgrPages.find((p) => p.path !== '/dashboard/owner/ruta' && p.path !== '/dashboard/owner/supervisor')?.path ?? '/dashboard/supervisor');
  }, [isMgr, mgr, mgrAllowed, mgrPages, router]);

  // Quien no es el dueño no debe ver ni un instante el menú del administrador: pantalla de carga hasta que lo redirige
  const denied = noAccess || session?.role === 'supervisor';
  if (!loaded || !session || (session.role === 'owner' && !ovReady) || (session.role !== 'owner' && !denied && !(isMgr && mgr && mgrAllowed))) return <div className="grid min-h-dvh place-items-center bg-slate-50 dark:bg-slate-950"><Spinner /></div>;

  if (denied) {
    return (
      <div className="grid min-h-dvh place-items-center bg-slate-50 p-6 text-center dark:bg-slate-950">
        <div>
          <p className="font-bold">{t('owner.notOwner')}</p>
          <button type="button" onClick={logout} className="mt-4 rounded-xl bg-blue-600 px-5 py-2.5 text-sm font-bold text-white cursor-pointer">
            {t('shell.logout')}
          </button>
        </div>
      </div>
    );
  }

  // Aviso según el estado de la suscripción
  let banner: React.ReactNode = null;
  const o = overview?.org;
  if (o) {
    const trialDays = o.trial_ends_at ? Math.ceil((new Date(o.trial_ends_at).getTime() - ahora) / DAY) : -1;
    if (o.status === 'suspended') {
      banner = <div className="bg-red-600 px-4 py-2.5 text-center text-sm font-semibold text-white">{t('owner.suspended')}</div>;
    } else if (o.status === 'past_due_grace') {
      banner = (
        <div className="bg-amber-500 px-4 py-2.5 text-center text-sm font-semibold text-white">
          {t('owner.grace', { date: o.grace_ends_at ? new Date(o.grace_ends_at).toLocaleDateString() : '' })}
        </div>
      );
    } else if (o.status === 'active' && o.next_billing_date && (o.is_pilot ? Number(o.founder_discount_pct ?? 100) < 100 : trialDays <= 0)
               && dueWithin7(o.next_billing_date, ahora)) {
      // Recordatorio automático: el próximo pago vence en 7 días o menos (cuenta que ya paga, o piloto con descuento menor a 100 %)
      banner = (
        <div className="bg-amber-500 px-4 py-2.5 text-center text-sm font-semibold text-white">
          {t('owner.dueSoon', {
            price: accountMoney(Number(o.price_local ?? o.price_now ?? 0), o.currency ?? 'USD'),
            date: new Date(o.next_billing_date.slice(0, 10) + 'T12:00:00').toLocaleDateString(),
          })}
        </div>
      );
    } else if (trialDays > 0 && o.is_pilot) {
      // Piloto: hasta su fecha con su descuento; después el precio original, en la moneda en que se cobra la cuenta
      const cur = o.currency ?? 'USD';
      const after = accountMoney(Number(o.price_list_local ?? o.price_usd), cur);
      const now = accountMoney(Number(o.price_local ?? o.price_now ?? 0), cur);
      const pct = Number(o.founder_discount_pct ?? 100);
      const date = o.founder_until ? new Date(o.founder_until + 'T12:00:00').toLocaleDateString() : '';
      banner = (
        <div className="bg-blue-600 px-4 py-2.5 text-center text-sm font-semibold text-white">
          {pct >= 100
            ? t('owner.pilotFree', { days: trialDays, date, price: after })
            : t('owner.pilotDiscount', { days: trialDays, date, pct, now, price: after })}
        </div>
      );
    } else if (trialDays > 0) {
      banner = (
        <div className="bg-blue-600 px-4 py-2.5 text-center text-sm font-semibold text-white">
          {t('owner.trialLeft', { days: trialDays })}
        </div>
      );
    }
  }

  // Días de prueba: solo en Inicio y Mi plan (no en cada pantalla). Suspensión y periodo de gracia sí salen en todas.
  if (banner && o && o.status !== 'suspended' && o.status !== 'past_due_grace'
      && pathname !== '/dashboard/owner' && pathname !== '/dashboard/owner/plan') banner = null;
  // Cualquier aviso de suscripción lleva directo a "Mi plan"
  if (banner) banner = <Link href="/dashboard/owner/plan" className="block hover:opacity-95">{banner}</Link>;

  // Perfiles que el administrador activó para sí ("Mis roles"): su ruta y su supervisión
  const ownRoles: NavItem[] = [];
  if (modules.includes('field_collection')) {
    if ((session.alsoRoles ?? []).includes('collector')) ownRoles.push({ href: '/dashboard/collector', icon: '🛵', label: 'nav.route', pinnable: true, also: ['/dashboard/collector/info'] });
    if ((session.alsoRoles ?? []).includes('supervisor')) ownRoles.push({ href: '/dashboard/supervisor', icon: '📍', label: 'sp.title', pinnable: true });
  }

  return (
    <OwnerContext.Provider value={{ orgId, overview, reload, userName: session.name, modules, teamRoles, storeEnabled, deliveryOn, categories, refreshTeamRoles, cobranza, manager: isMgr, mgrCan }}>
      <AppShell
        nav={isMgr ? managerNav(mgrCan, routes, sups) : withOwnRoles(NAV
          .filter((n) => navHas(modules, n.module) && (!n.href.endsWith('/informes') || ['pro', 'enterprise', 'enterprise_plus'].includes(o?.plan_code ?? ''))
            && !(cobranza && ['/clientes', '/prestamos', '/caja'].some((x) => n.href.endsWith(x))))
          .filter((n) => !n.href.endsWith('/supervisores') || cobranza)
          .filter((n) => !n.href.endsWith('/tienda') || storeEnabled)
          .filter((n) => !n.delivery || deliveryOn)
          .filter((n) => !n.href.endsWith('/clientes') || usesCredit === true)
          // Con punto de venta: Mesas, Mi caja, Caja y Ventas van como pestañas dentro de "Punto de venta"
          .filter((n) => !posInside || !POS_INSIDE.includes(n.href))
          .map((n) => (posInside && n.href === '/dashboard/owner/vender' ? { ...n, also: POS_INSIDE } : n))
          .map((n) => (n.href.endsWith('/rutas') ? { ...n, children: routes.map((r) => ({ href: `/dashboard/owner/ruta?r=${r.id}`, label: r.name })) }
            : n.href.endsWith('/supervisores') ? { ...n, children: sups.map((x) => ({ href: `/dashboard/owner/supervisor?s=${x.membership_id}`, label: x.name })) } : n))
          .map((n) => (overview?.street && n.href.endsWith('/plan') ? { ...n, label: 'street.nav' as const } : n))
          // Negocio solo de comida: el inventario son los insumos de la cocina
          .map((n) => (n.href.endsWith('/inventario') && ((modules.includes('restaurant') && !modules.some((m) => ['retail', 'distribution', 'workshop'].includes(m))) || allFoodCategories(categories)) ? { ...n, icon: '🥕', label: 'nav.supplies' as const } : n))
          .map((n) => conModoEntrega(n, modo))
          .map((n) => conPerfilTaller(n, perfilT))
          .map((n) => (cobranza && n.group === 'nav.g.sell' ? { ...n, group: 'nav.g.routesSup' as const } : n))
          , ownRoles)}
        orgName={o?.name ?? ''}
        orgId={orgId}
        userName={session.name || session.email}
        roleLabel={t(isMgr ? 'role.manager' : 'role.owner')}
        onLogout={logout}
        help
        helpScope={{ cobranza, field: modules.includes('field_collection'), store: storeEnabled }}
        banner={banner}
      >
        {/* La franja del plan va solo al pie del Inicio (no en cada pantalla). El plan sigue en el menú,
            y los avisos de pago o de límite salen arriba o donde se necesitan.
            Inicio de cobranza: cabe en una sola pantalla, sin franja */}
        <div className={fixedHome || !planStrip ? '' : 'min-h-[calc(100dvh-5.5rem)]'}>{children}</div>
        {o && planStrip && (
          <Link href="/dashboard/owner/plan"
            className="mt-8 flex flex-wrap items-center justify-between gap-2 rounded-xl border border-slate-200 px-4 py-2.5 text-xs text-slate-500 hover:border-blue-300 dark:border-slate-800">
            <span>💳 {overview?.street ? t('street.nav') : t('owner.planStrip', { plan: o.plan_name })}{o.next_billing_date ? ` · ${t('owner.renews', { date: new Date(o.next_billing_date.slice(0, 10) + 'T12:00:00').toLocaleDateString() })}` : ''}</span>
            <span className="font-bold text-blue-600 dark:text-blue-400">{overview?.street ? t('street.manage') : t('owner.changePlan')} →</span>
          </Link>
        )}
      </AppShell>
    </OwnerContext.Provider>
  );
}
