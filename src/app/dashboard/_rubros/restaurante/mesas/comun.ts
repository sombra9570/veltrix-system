import type { DictKey } from '../../../../i18n/es';
import { modsError, type Mod, type Picked } from '../mods';

/** Tipos y utilidades que comparten las pantallas de mesas. */

export type Branch = { id: string; name: string; company: string; currency: string };
export type Table = {
  id: string; name: string; seats: number; area: string | null; active: boolean;
  order_id: string | null; guests: number | null; opened_at: string | null; waiter: string | null; mine?: boolean;
  total: number; ready: number; cooking: number;
  reservation?: { id: string; at: string; name: string; guests: number } | null;
};
type Item = { id: string; description: string; qty: number; price: number; total: number; notes: string | null; kitchen: string | null; course?: number | null; held?: boolean };
export type Customer = { id: string; name: string; phone: string | null; visits: number };
export type Order = { id: string; status: string; guests: number | null; currency: string; table: string; items: Item[]; courses?: boolean; customer?: Customer | null };
export type Product = { id: string; name: string; price: number; type: string; stock: number | null; sku: string; sold_out?: boolean; left?: number | null; mods?: Mod[] };
export type Line = { product: Product; qty: number; notes: string; opts?: Picked | null };

export const okBox = 'border-emerald-300 bg-emerald-50 text-emerald-700 dark:border-emerald-500/30 dark:bg-emerald-500/10 dark:text-emerald-300';
export const errBox = 'border-red-300 bg-red-50 text-red-700 dark:border-red-500/30 dark:bg-red-500/10 dark:text-red-400';
export const statusPill: Record<string, string> = {
  pending: 'bg-amber-50 text-amber-700 dark:bg-amber-500/10 dark:text-amber-300',
  preparing: 'bg-blue-50 text-blue-700 dark:bg-blue-500/10 dark:text-blue-300',
  ready: 'bg-emerald-50 text-emerald-700 dark:bg-emerald-500/10 dark:text-emerald-300',
  served: 'bg-slate-100 text-slate-600 dark:bg-slate-800 dark:text-slate-300',
};

/** Errores del servidor del restaurante en palabras para quien atiende */
export function restError(m: string, t: (k: DictKey, v?: Record<string, string | number>) => string) {
  const sold = m.match(/SOLD_OUT:(.+?)(?:$|\n|")/);
  if (sold) return t('rest.soldOutErr', { name: sold[1].trim() });
  const opt = modsError(m, t);
  if (opt) return opt;
  if (m.includes('TABLE_BUSY')) return t('rest.busy');
  if (m.includes('MERGE_SAME') || m.includes('MERGE_BRANCH')) return t('rest.mergeErr');
  if (m.includes('SERVICE_OFF')) return t('err.serviceOff');
  if (m.includes('PERM_DENIED') || m.includes('TABLE_NOT_YOURS')) return t('err.permDenied');
  const over = m.match(/DISCOUNT_OVER_LIMIT:([\d.]+)/);
  if (over) return t('pos.discountOver', { n: Number(over[1]) });
  return t('err.generic');
}
