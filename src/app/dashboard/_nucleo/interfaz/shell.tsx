'use client';
import { useOrgBranding, OrgLogo, brandParts } from '../organizacion/branding';
import { Fragment, Suspense, createContext, useCallback, useContext, useEffect, useEffectEvent, useState, type ReactNode } from 'react';
import { rpc } from '../../../../lib/supabase';
import Link from 'next/link';
import { usePathname, useRouter, useSearchParams } from 'next/navigation';
import { ThemeToggle } from '../../../theme';
import { StoreOrdersBell } from '../../_rubros/tienda-virtual/store-orders-alert';
import { ServiceAlerts } from '../../_rubros/restaurante/service-alerts';
import { HelpButton, type HelpScope } from './help';
import { BrandMark, RegionSelectors, ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { useSync, SyncButton, NetBanner } from '../datos/sync';
import { AnnouncementsBanner } from '../comunicacion/announcements';
import { loadAuth, useVeltrixAuth } from '../../../auth-system';
import { usePinnedProfile } from '../organizacion/perfil-anclado';
import type { DictKey } from '../../../i18n/es';
import { useLive } from '../datos/live';
import { AiBubble } from '../ia/ia-bubble';
import { DemoBar } from './demo-bar';
import { IconBack, IconMenu, IconLogout, IconChevronDown, IconChevronRight, EN_LINEA } from '../../../icons';
import { FitText } from './fit';
import { useLoadOnOpen } from '../../../../lib/hooks';

/** Un ítem del menú puede pedir uno o varios módulos ("a,b" = basta con uno) */
export const navHas = (modules: string[] | null, need?: string) =>
  !need || (modules ?? []).some((m) => need.split(',').includes(m));

/** Sub-ítem desplegable del menú (por ejemplo, cada ruta activa); su texto viene de los datos, no del diccionario */
export type NavChild = { href: string; label: string };
export type NavItem = { href: string; icon: string; label: DictKey; soon?: boolean; module?: string; ai?: boolean; supplies?: boolean; delivery?: boolean; charge?: boolean; also?: string[]; group?: DictKey; children?: NavChild[]; pinnable?: boolean };

function ChildLink({ child, onGo }: { child: NavChild; onGo: () => void }) {
  const pathname = usePathname();
  const sp = useSearchParams();
  const [path, query] = child.href.split('?');
  const [wk, wv] = Array.from(new URLSearchParams(query ?? '').entries())[0] ?? [];
  const active = pathname === path && (!wk || sp.get(wk) === wv);
  return (
    <Link href={child.href} onClick={onGo}
      className={`flex items-center gap-2 rounded-lg px-3 py-2 text-[13px] font-semibold transition ${active ? 'bg-blue-100 text-blue-700 dark:bg-blue-500/15 dark:text-blue-300' : 'text-slate-600 hover:bg-slate-100 dark:text-slate-400 dark:hover:bg-slate-800/70'}`}>
      <span className="text-xs">•</span><span className="min-w-0 flex-1 truncate">{child.label}</span>
    </Link>
  );
}

/**
 * Ranura de la barra superior: cada pantalla puede poner ahí su título, el botón atrás
 * y sus botones (por ejemplo la antena del cobrador), sin abrir una segunda barra.
 */
export type HeaderSlot = {
  title?: string; subtitle?: string; onBack?: () => void; onTitle?: () => void;
  extra?: ReactNode; hideSync?: boolean; logout?: boolean;
};
const SlotCtx = createContext<(s: HeaderSlot | null) => void>(() => undefined);
export function useHeaderSlot(slot: HeaderSlot | null, deps: unknown[]) {
  const set = useContext(SlotCtx);
  const publish = useEffectEvent(() => set(slot)); // publica el encabezado actual cuando cambian `deps`
  // `deps` lo define quien usa el encabezado (como en useEffect); el lint no puede revisarlo desde aquí
  // eslint-disable-next-line react-hooks/exhaustive-deps
  useEffect(() => { publish(); return () => set(null); }, [set, ...deps]);
}

/**
 * Estructura común de todos los paneles: menú lateral (en celular, desplegable),
 * barra superior y contenido al centro.
 */
export function AppShell({
  nav, orgName, orgId, userName, roleLabel, onLogout, children, banner, help = false, helpScope,
}: {
  nav: NavItem[];
  orgName: string;
  orgId?: string;
  userName: string;
  roleLabel: string;
  onLogout: () => void;
  children: React.ReactNode;
  banner?: React.ReactNode;
  help?: boolean;
  helpScope?: HelpScope;
}) {
  const pathname = usePathname();
  const { t } = useT();
  const { session } = useVeltrixAuth();
  const [pinned, togglePin] = usePinnedProfile(session?.userId);
  // Pantallas del menú (y de las pestañas) listas de antemano: en el celular el menú está cerrado
  // y sus enlaces no se precargan solos, por eso al tocar una se quedaba un ratito la anterior
  const router = useRouter();
  const navKey = nav.map((n) => n.href).join('|');
  const prefetch = useEffectEvent(() => nav.forEach((n) => { router.prefetch(n.href); (n.also ?? []).forEach((h) => router.prefetch(h)); }));
  useEffect(() => {
    const go = () => prefetch();
    const w = window as Window & { requestIdleCallback?: (cb: () => void) => number };
    if (w.requestIdleCallback) w.requestIdleCallback(go); else setTimeout(go, 800);
  }, [navKey]);
  const [open, setOpen] = useState(false);
  const [unread, setUnread] = useState(0);
  const [slot, setSlot] = useState<HeaderSlot | null>(null);
  const brand = useOrgBranding(orgId);
  const shownName = brand?.name ?? orgName;
  // Lo que la empresa eligió mostrar arriba: logo y nombre, solo logo o solo nombre
  const show = brandParts(brand);

  // Mensajes sin leer del equipo (insignia en "Mensajes")
  const loadUnread = useCallback(() => rpc<number>('chat_unread_total').then((n) => setUnread(n ?? 0)).catch(() => {}), []);
  useLoadOnOpen(loadUnread, true, pathname); // y de nuevo al cambiar de pantalla
  useSync(loadUnread, 0);
  useLive('chat', loadUnread);
  useSync(loadAuth, 0);

  // Menú móvil: se cierra con Escape y no deja mover la página de fondo
  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => e.key === 'Escape' && setOpen(false);
    document.addEventListener('keydown', onKey);
    const prev = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => {
      document.removeEventListener('keydown', onKey);
      document.body.style.overflow = prev;
    };
  }, [open]);

  const [closedKids, setClosedKids] = useState<Record<string, boolean>>({});

  const menu = (
    <nav className="safe-top safe-bottom flex h-full flex-col">
      <div className="px-5 py-5">
        <Link href="/" aria-label="Veltrix System"><BrandMark size={28} className="text-lg" /></Link>
        <div className="mt-2 flex items-center gap-2">
          {show.logo && <OrgLogo day={brand?.logo} night={brand?.logo_dark} name={shownName} size={64} />}
          {show.name && <p className="truncate text-xs font-semibold text-slate-500 dark:text-slate-400">{shownName}</p>}
        </div>
      </div>

      <ul className="flex-1 space-y-0.5 overflow-y-auto px-3">
        {nav.map((item, i) => {
          const active = pathname === item.href || !!item.also?.includes(pathname);
          const heading = item.group !== nav[i - 1]?.group && (item.group || i > 0) ? (
            item.group
              ? <li aria-hidden className={`px-3 pb-1 text-[11px] font-bold uppercase tracking-wider text-slate-400 dark:text-slate-500 ${i === 0 ? 'pt-1' : 'pt-4'}`}>{t(item.group)}</li>
              : <li aria-hidden className="mx-3 my-2 border-t border-slate-200 dark:border-slate-800" />
          ) : null;
          const base = 'flex items-center gap-3 rounded-xl px-3 py-2.5 text-sm font-semibold transition';
          if (item.soon) {
            return (
              <Fragment key={item.href}>{heading}<li>
                <span className={`${base} cursor-not-allowed text-slate-400 dark:text-slate-600`}>
                  <span className="text-base">{item.icon}</span>
                  <span className="flex-1">{t(item.label)}</span>
                  <span className="rounded-full bg-slate-100 px-2 py-0.5 text-[10px] font-bold text-slate-500 dark:bg-slate-800 dark:text-slate-400">
                    {t('nav.soon')}
                  </span>
                </span>
              </li></Fragment>
            );
          }
          return (
            <Fragment key={item.href}>{heading}<li>
              <Link
                href={item.href}
                onClick={() => setOpen(false)}
                className={`${base} ${
                  active
                    ? 'bg-blue-600 text-white shadow-sm'
                    : 'text-slate-700 hover:bg-slate-100 dark:text-slate-300 dark:hover:bg-slate-800/70'
                }`}
              >
                <span className="text-base">{item.icon}</span>
                <span className="flex-1">{t(item.label)}</span>
                {item.pinnable && (
                  <span role="button" aria-label={t(pinned === item.href ? 'nav.unpin' : 'nav.pin')} title={t(pinned === item.href ? 'nav.unpin' : 'nav.pin')} aria-pressed={pinned === item.href}
                    onClick={(e) => { e.preventDefault(); e.stopPropagation(); togglePin(item.href); }}
                    className={`grid h-6 w-6 place-items-center rounded-md text-xs hover:bg-black/10 ${pinned === item.href ? '' : 'opacity-40 hover:opacity-100'}`}>📌</span>
                )}
                {item.children && (
                  <span role="button" aria-label="toggle" onClick={(e) => { e.preventDefault(); e.stopPropagation(); setClosedKids((c) => ({ ...c, [item.href]: !c[item.href] })); }}
                    className="grid h-6 w-6 place-items-center rounded-md text-xs opacity-80 hover:bg-black/10">{closedKids[item.href] ? <IconChevronRight className={EN_LINEA} /> : <IconChevronDown className={EN_LINEA} />}</span>
                )}
                {item.href.endsWith('/mensajes') && unread > 0 && (
                  <span className={`grid h-5 min-w-5 place-items-center rounded-full px-1.5 text-[11px] font-bold ${active ? 'bg-white text-blue-700' : 'bg-blue-600 text-white'}`}>{unread > 99 ? '99+' : unread}</span>
                )}
              </Link>
              {item.children && !closedKids[item.href] && (
                <ul className="ms-5 mt-0.5 space-y-0.5 border-s border-slate-200 ps-2 dark:border-slate-800">
                  <Suspense fallback={null}>
                    {item.children.map((c) => <li key={c.href}><ChildLink child={c} onGo={() => setOpen(false)} /></li>)}
                  </Suspense>
                </ul>
              )}
            </li></Fragment>
          );
        })}
      </ul>

      {/* En celular el país y el idioma viven aquí (arriba no caben) */}
      <div className="border-t border-slate-200 px-4 pt-4 sm:hidden dark:border-slate-800">
        <RegionSelectors stacked />
      </div>

      <div className="border-t border-slate-200 p-4 dark:border-slate-800 max-sm:border-t-0">
        <p className="truncate text-sm font-bold text-blue-900 dark:text-white">{userName}</p>
        <p className="text-xs text-slate-500 dark:text-slate-400">{roleLabel}</p>
        <button type="button" onClick={onLogout} className={`${ui.btnGhost} mt-3 w-full !py-2 text-xs`}>
          {t('shell.logout')}
        </button>
      </div>
    </nav>
  );

  return (
    <SlotCtx.Provider value={setSlot}>
    <div data-app-shell className="flex min-h-dvh bg-slate-50 dark:bg-slate-950">
      {/* Menú lateral fijo en computador y tableta ancha */}
      <aside className="hidden w-64 shrink-0 border-r border-slate-200 bg-white desk:block dark:border-slate-800 dark:bg-slate-900/60">
        <div className="sticky top-0 h-dvh">{menu}</div>
      </aside>

      {/* Menú desplegable en celular y tableta */}
      {open && (
        <div className="fixed inset-x-0 top-0 z-40 h-dvh desk:hidden">
          <div className="absolute inset-0 bg-black/50" onClick={() => setOpen(false)} />
          <aside className="absolute left-0 top-0 h-dvh w-72 max-w-[85vw] overflow-y-auto overscroll-contain bg-white shadow-xl rtl:left-auto rtl:right-0 dark:bg-slate-900">{menu}</aside>
        </div>
      )}

      <div className="flex min-w-0 flex-1 flex-col">
        <div className="sticky top-0 z-30">
        <header className="relative z-20 flex items-center gap-2 border-b border-slate-200 bg-white px-4 pb-3 sm:gap-3 pt-[calc(0.75rem+env(safe-area-inset-top))] dark:border-slate-800 dark:bg-slate-950">
          <button
            type="button"
            onClick={() => setOpen(true)}
            aria-label={t('shell.menu')}
            className="relative grid h-10 w-10 shrink-0 place-items-center rounded-lg border border-slate-300 text-lg desk:hidden dark:border-slate-700 cursor-pointer"
          >
            <IconMenu />
            {unread > 0 && <span className="absolute -end-1 -top-1 h-3 w-3 rounded-full bg-blue-600 ring-2 ring-white dark:ring-slate-950" />}
          </button>
          {slot?.onBack && (
            <button type="button" onClick={slot.onBack} aria-label={t('cx.back')}
              className="grid h-10 w-10 shrink-0 place-items-center rounded-lg border border-slate-300 text-lg cursor-pointer dark:border-slate-700"><IconBack /></button>
          )}
          {show.logo && !slot?.title && <span className="relative h-10 w-14 shrink-0 desk:hidden"><span className="absolute left-0 top-1/2 -translate-y-1/2"><OrgLogo day={brand?.logo} night={brand?.logo_dark} name={shownName} size={56} fit /></span></span>}
          <button type="button" onClick={slot?.onTitle} disabled={!slot?.onTitle}
            className={`min-w-0 text-left ${slot ? '' : 'desk:hidden'} ${slot?.onTitle ? 'cursor-pointer' : 'cursor-default'}`}>
            {/* Si el nombre no cabe, la letra se achica un poco antes de cortarse con "…" */}
            <FitText min={12} className="text-ellipsis text-sm font-bold text-blue-900 dark:text-white">{slot?.title ?? (show.name ? shownName : '')}</FitText>
            {slot?.subtitle && <FitText min={11} className="text-ellipsis text-[11px] text-slate-500 dark:text-slate-400">{slot.subtitle}</FitText>}
          </button>
          <div className="ml-auto flex shrink-0 items-center gap-1.5 sm:gap-2 rtl:ml-0 rtl:mr-auto">
            {slot?.extra}
            <div className="hidden sm:block"><RegionSelectors /></div>
            <StoreOrdersBell />
            {!slot?.hideSync && <SyncButton />}
            {help && <HelpButton scope={helpScope} />}
            <ThemeToggle />
            {slot?.logout && (
              <button type="button" onClick={onLogout} aria-label={t('shell.logout')}
                className="grid h-10 w-10 shrink-0 place-items-center rounded-lg border border-slate-300 text-lg cursor-pointer dark:border-slate-700"><IconLogout /></button>
            )}
          </div>
        </header>
        </div>

        <NetBanner />
        <AnnouncementsBanner />
        {banner}
        <main className="mx-auto w-full min-w-0 max-w-[1600px] flex-1 px-4 pt-5 pb-[calc(1.5rem+env(safe-area-inset-bottom))] sm:px-6 md:p-8">
          {/* Cada pantalla se abre nueva al elegirla en el menú: nunca se ve un instante de la vista anterior */}
          <Fragment key={pathname}>{children}</Fragment>
        </main>
        <ServiceAlerts />
      </div>
      <AiBubble />
      <DemoBar />
    </div>
    </SlotCtx.Provider>
  );
}

/** Barra de uso: "3 de 5" con color según qué tan lleno está */
export function UsageBar({ label, used, max }: { label: string; used: number; max: number | null }) {
  const { t } = useT();
  const pct = max ? Math.min(100, Math.round((used / max) * 100)) : 0;
  const color = pct >= 100 ? 'bg-red-500' : pct >= 80 ? 'bg-amber-500' : 'bg-blue-600';
  return (
    <div>
      <div className="flex items-baseline justify-between text-sm">
        <span className="font-semibold">{label}</span>
        <span className="text-slate-500 dark:text-slate-400">
          {max === null ? used : t('owner.of', { used, max })}
        </span>
      </div>
      <div className="mt-1.5 h-2 rounded-full bg-slate-200 dark:bg-slate-800">
        <div className={`h-2 rounded-full ${color}`} style={{ width: `${Math.max(pct, used > 0 ? 4 : 0)}%` }} />
      </div>
    </div>
  );
}

/** Tarjeta simple para números y secciones */
export function Card({ children, className = '' }: { children: React.ReactNode; className?: string }) {
  return <div className={`rounded-2xl p-4 sm:p-5 ${ui.card} ${className}`}>{children}</div>;
}
