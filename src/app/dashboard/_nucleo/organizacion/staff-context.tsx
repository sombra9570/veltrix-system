'use client';
import { createContext, useContext, useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useRouter, usePathname } from 'next/navigation';
import { useVeltrixAuth, homeForRole, UserRole } from '../../../auth-system';
import { AppShell, NavItem, navHas } from '../interfaz/shell';
import { ROLE_NAV } from './role-nav';
import { conPuntoDeVenta, esCobranza } from './rubro-modulos';
import { Spinner, NoAccess } from '../../../spinner';
export { Spinner, NoAccess };
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { useOrgCredit } from './org-credit';
import { useModoEntrega, conModoEntrega } from '../../_rubros/delivery/modo-entrega';
import { usePerfilTaller, conPerfilTaller } from '../../_rubros/taller/perfil';

type Ctx = { userId: string; userName: string; modules: string[] | null };
const StaffContext = createContext<Ctx | null>(null);
export function useStaff() {
  const c = useContext(StaffContext);
  if (!c) throw new Error('useStaff fuera de un panel de trabajo');
  return c;
}

/**
 * Panel de trabajo de un empleado (cajero, vendedor, cobrador…):
 * misma estructura que el del dueño, pero solo con sus herramientas.
 */
export function StaffProvider({
  role, nav, children,
}: { role: UserRole; nav: NavItem[]; children: React.ReactNode }) {
  const router = useRouter();
  const pathname = usePathname();
  const { t } = useT();
  const { loaded, session, companies, logout } = useVeltrixAuth();
  // Rubros activos de la empresa: lo que no ocupa no aparece en el menú
  const [modules, setModules] = useState<string[] | null>(null);
  const [storeOk, setStoreOk] = useState(false);
  // Veltrix IA aparece en el menú solo si el usuario tiene el permiso (aunque le falte activar su acceso individual)
  const [aiOk, setAiOk] = useState(false);
  // Insumos aparece solo si el administrador le dio "ver insumos" en su sucursal
  const [suppliesOk, setSuppliesOk] = useState(false);
  // Mi caja del mesero: solo si el administrador le dio "Cobrar las cuentas"
  const [chargeOk, setChargeOk] = useState(false);
  // Delivery aparece solo si hay delivery encendido y el administrador le dio "ver el panel de Delivery"
  const [deliveryOk, setDeliveryOk] = useState(false);
  // Clientes y créditos: solo si el negocio vende a crédito
  const usesCredit = useOrgCredit();
  const modo = useModoEntrega();
  const perfilT = usePerfilTaller();
  const uid = session?.userId;
  const cid = session?.companyId;
  // Gerente de cobranza en calle: la gestión que el administrador le permitió (se abre en el panel del administrador)
  const [mgr, setMgr] = useState<Record<string, boolean> | null>(null);
  const mgrOrg = companies.find((c) => c.id === cid)?.orgId;
  useEffect(() => {
    if (session?.role !== 'manager' || !mgrOrg) return;
    rpc<Record<string, boolean> | null>('manager_access', { p_org: mgrOrg }).then((a) => setMgr(a ?? null)).catch(() => setMgr(null));
  }, [session?.role, mgrOrg]);
  useEffect(() => {
    if (!mgr) return;
    try {
      if (sessionStorage.getItem('vx-mgr-home')) return;
      sessionStorage.setItem('vx-mgr-home', '1');
    } catch { /* sin almacenamiento: igual lo llevamos a gestión */ }
    if (window.location.pathname === '/dashboard/supervisor') router.replace('/dashboard/owner/rutas');
  }, [mgr, router]);
  useEffect(() => {
    if (!uid) return;
    rpc<string[]>('my_modules').then((m) => setModules(m ?? [])).catch(() => setModules([]));
  }, [uid]);
  // La tienda virtual solo aparece si el rubro la usa y el administrador le dio algún permiso de tienda a este usuario
  useEffect(() => {
    if (!uid || !cid) return;
    rpc<boolean>('my_store_access', { p_company: cid }).then((b) => setStoreOk(!!b)).catch(() => setStoreOk(false));
  }, [uid, cid]);
  useEffect(() => {
    if (!uid) return;
    rpc<boolean>('my_supplies_access').then((b) => setSuppliesOk(!!b)).catch(() => setSuppliesOk(false));
    rpc<boolean>('my_can_charge_tables').then((b) => setChargeOk(!!b)).catch(() => setChargeOk(false));
    rpc<boolean>('my_delivery_access').then((b) => setDeliveryOk(!!b)).catch(() => setDeliveryOk(false));
  }, [uid]);
  useEffect(() => {
    if (!uid) return;
    rpc<{ allowed: boolean; reason?: string }>('ai_quota_status')
      .then((r) => setAiOk(!!r?.allowed || r?.reason === 'AI_ADDON_REQUIRED')).catch(() => setAiOk(false));
  }, [uid]);
  // Panel al que pertenece este usuario; si apunta aquí mismo (o a ingresar con sesión) no se redirige: evita bucles
  const target = session ? homeForRole(session.role) : '/ingresar';
  // Un rol propio también cubre las funciones de otros roles: puede entrar a sus pantallas
  const covers = !!session && (session.role === role || (session.alsoRoles ?? []).includes(role));
  const loop = !!session && !covers && (pathname.startsWith(target) || target === '/ingresar');

  useEffect(() => {
    if (!loaded) return;
    if (!session) router.replace('/ingresar');
    else if (!covers && !loop) router.replace(target);
  }, [loaded, session, role, router, target, loop, covers]);

  if (loop) return <NoAccess onLogout={logout} text={t('owner.notOwner')} button={t('shell.logout')} />;
  if (!loaded || !session || !covers) {
    return <div className="grid min-h-dvh place-items-center bg-slate-50 dark:bg-slate-950"><Spinner /></div>;
  }

  // Menú: el de su rol principal + las pantallas de los roles que cubre (sin repetir ni duplicar mensajes)
  // El administrador entra a cada perfil propio desde su panel: dentro de uno ve solo las herramientas de ese perfil
  const also = session.role === 'owner' ? [] : (session.alsoRoles ?? []).filter((r) => r !== session.role && !(session.role === 'manager' && r === 'supervisor'));
  const own = (ROLE_NAV as Record<string, NavItem[]>)[session.role] ?? nav;
  const menuRaw = also.length === 0 ? nav : (() => {
    const seen = new Set(own.map((n) => n.label));
    const extra: NavItem[] = [];
    for (const r of also) for (const n of ((ROLE_NAV as Record<string, NavItem[]>)[r] ?? [])) {
      if (n.label === 'nav.messages' || seen.has(n.label)) continue;
      seen.add(n.label); extra.push({ ...n, group: `role.${r}` as DictKey });
    }
    const chat = own.filter((n) => n.label === 'nav.messages');
    const mine = own.filter((n) => n.label !== 'nav.messages');
    // Con funciones de varios roles, el menú se separa por rol; con uno solo no hace falta
    if (extra.length === 0) return [...mine, ...chat];
    return [...mine.map((n) => ({ ...n, group: `role.${session.role}` as DictKey })), ...extra, ...chat];
  })();
  const mgrItems: NavItem[] = !mgr ? [] : [
    { href: '/dashboard/owner/rutas', icon: '🛵', label: 'nav.routes', group: 'nav.g.routesSup' } as NavItem,
    ...(mgr['routes.assign'] || mgr['perms.manage'] || mgr['reports.supervisors'] ? [{ href: '/dashboard/owner/supervisores', icon: '🧑‍💼', label: 'nav.supervisors', group: 'nav.g.routesSup' } as NavItem] : []),
    ...(mgr['perms.manage'] ? [{ href: '/dashboard/owner/permisos', icon: '🔐', label: 'nav.permissions', group: 'nav.g.team' } as NavItem] : []),
  ];
  const backToOwner: NavItem[] = session.role === 'owner' ? [{ href: '/dashboard/owner', icon: '🏠', label: 'role.owner' } as NavItem] : [];
  const menu = [...backToOwner, ...mgrItems, ...menuRaw].filter((n) => navHas(modules, n.module)).filter((n) => !n.href.endsWith('/tienda') || storeOk).filter((n) => !n.ai || aiOk).filter((n) => !n.supplies || suppliesOk).filter((n) => !n.charge || chargeOk).filter((n) => !n.delivery || deliveryOk).filter((n) => !n.href.endsWith('/clientes') || usesCredit === true)
    .map((n) => conModoEntrega(n, modo))
    .map((n) => conPerfilTaller(n, perfilT))
    .map((n) => (n.label === 'nav.inventory' && modules && modules.includes('restaurant') && !modules.some((m) => ['retail', 'distribution', 'workshop'].includes(m)) ? { ...n, icon: '🥕', label: 'nav.supplies' as DictKey } : n))
    // Cada rol ve solo lo de su rubro. Supervisor de cobranza en calle: únicamente sus rutas, reportes, mensajes y ajustes
    // (lista cerrada, no de exclusión: así nada de otros rubros se cuela, ni siquiera mientras carga el rubro).
    .filter((n) => {
      if (role !== 'supervisor' && session.role !== 'supervisor' && session.role !== 'manager') return true;
      if (modules === null) return false;
      const cobranza = esCobranza(modules);
      return !cobranza || ['/dashboard/supervisor', '/dashboard/supervisor/reportes', '/dashboard/supervisor/ia', '/dashboard/supervisor/mensajes', '/dashboard/supervisor/ajustes', '/dashboard/owner', '/dashboard/owner/rutas', '/dashboard/owner/supervisores', '/dashboard/owner/permisos'].includes(n.href);

    })
    .map((n) => ((role === 'supervisor' || session.role === 'supervisor' || session.role === 'manager') && n.label === 'sup.navRoutes' && modules && !conPuntoDeVenta(modules) ? { ...n, label: 'sup.navRoutesOnly' as DictKey } : n));

  const company = companies.find((c) => c.id === session.companyId);
  return (
    <StaffContext.Provider value={{ userId: session.userId, userName: session.name || session.email, modules }}>
      <AppShell
        nav={menu}
        orgName={company?.name ?? ''}
        orgId={company?.orgId}
        userName={session.name || session.email}
        roleLabel={t(`role.${session.role}` as DictKey)}
        onLogout={logout}
        banner={company?.readOnly ? (
          // Un solo aviso de solo lectura para todas las pantallas del personal, con el candado
          <div className="mx-auto w-full max-w-[1600px] px-4 pt-4 sm:px-6 md:px-8">
            <p className="w-fit rounded-lg border border-red-300 bg-red-50 px-2 py-0.5 text-[11px] font-semibold text-red-700 dark:border-red-500/30 dark:bg-red-500/10 dark:text-red-300">🔒 {t('err.suspended')}</p>
          </div>
        ) : undefined}
      >
        {children}
      </AppShell>
    </StaffContext.Provider>
  );
}

