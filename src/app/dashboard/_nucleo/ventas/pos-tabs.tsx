'use client';
// Punto de venta con sus pestañas: Vender · Mesas · Mi caja · Caja · Ventas (según el panel y el rubro).
// El administrador ve todas las ventas; cada trabajador solo las suyas ("Mis ventas").
import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { useOwnerOptional } from '../../owner/owner-context';
import { useModoEntrega, conModoEntrega } from '../../_rubros/delivery/modo-entrega';

type Tab = { href: string; icon: string; label: DictKey; module?: string; delivery?: boolean };

const O = '/dashboard/owner';
export const OWNER_POS_TABS: Tab[] = [
  { href: `${O}/vender`, icon: '🛒', label: 'pos.tabSell' },
  { href: `${O}/mesas`, icon: '🍽️', label: 'nav.tables', module: 'restaurant' },
  { href: `${O}/entregas`, icon: '🛵', label: 'nav.delivery', module: 'restaurant', delivery: true },
  { href: `${O}/mi-caja`, icon: '🧮', label: 'nav.myCash' },
  { href: `${O}/caja`, icon: '💵', label: 'nav.cash' },
  { href: `${O}/ventas`, icon: '🧾', label: 'nav.sales' },
];
const CASHIER_TABS: Tab[] = [
  { href: '/dashboard/cashier/vender', icon: '🛒', label: 'pos.tabSell' },
  { href: '/dashboard/cashier', icon: '💵', label: 'nav.cash' },
  { href: '/dashboard/cashier/ventas', icon: '🧾', label: 'nav.mySales' },
];
const VENDOR_TABS: Tab[] = [
  { href: '/dashboard/vendor', icon: '🛒', label: 'pos.tabSell' },
  { href: '/dashboard/vendor/ventas', icon: '🧾', label: 'nav.mySales' },
];
/** Rubros con punto de venta */
export const POS_MODULES = ['retail', 'restaurant', 'workshop'];

export function PosTabs() {
  const { t } = useT();
  const pathname = usePathname() ?? '';
  const owner = useOwnerOptional();
  const modo = useModoEntrega();
  const modules: string[] = owner?.modules ?? [];
  let tabs: Tab[] = [];
  if (OWNER_POS_TABS.some((x) => x.href === pathname)) {
    if (owner?.manager || !modules.some((m) => POS_MODULES.includes(m))) return null;
    tabs = OWNER_POS_TABS.filter((x) => (!x.module || modules.includes(x.module)) && (!x.delivery || owner?.deliveryOn));
  } else if (CASHIER_TABS.some((x) => x.href === pathname)) tabs = CASHIER_TABS;
  else if (VENDOR_TABS.some((x) => x.href === pathname)) tabs = VENDOR_TABS;
  if (tabs.length < 2) return null;

  return (
    <nav aria-label={t('nav.pos')} className="flex flex-wrap gap-1.5">
      {tabs.map((tab) => conModoEntrega(tab, modo)).map((x) => {
        const on = x.href === pathname;
        return (
          <Link key={x.href} href={x.href} aria-current={on ? 'page' : undefined}
            className={`grow whitespace-nowrap rounded-xl px-3 py-2 text-center text-xs font-bold sm:grow-0 sm:px-4 sm:text-sm ${on ? 'bg-blue-600 text-white' : 'border border-slate-300 hover:border-blue-400 dark:border-slate-700'}`}>
            {x.icon} {t(x.label)}
          </Link>
        );
      })}
    </nav>
  );
}
