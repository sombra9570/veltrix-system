import { MODS_ERRORS, type Mod, type Picked } from '../mods';
import { friendlyError, type ErrorRule, type Translate } from '../../../_nucleo/datos/errores';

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

export const statusPill: Record<string, string> = {
  pending: 'bg-amber-50 text-amber-700 dark:bg-amber-500/10 dark:text-amber-300',
  preparing: 'bg-blue-50 text-blue-700 dark:bg-blue-500/10 dark:text-blue-300',
  ready: 'bg-emerald-50 text-emerald-700 dark:bg-emerald-500/10 dark:text-emerald-300',
  served: 'bg-slate-100 text-slate-600 dark:bg-slate-800 dark:text-slate-300',
};

/** Errores del servidor del restaurante en palabras para quien atiende */
/** Errores de mesas y pedidos de mesa (además de los comunes) */
export const REST_ERRORS: ErrorRule[] = [
  { match: /SOLD_OUT:(.+?)(?:$|\n|")/, key: 'rest.soldOutErr', vars: (m) => ({ name: m[1].trim() }) },
  ...MODS_ERRORS,
  { match: 'TABLE_BUSY', key: 'rest.busy' },
  { match: /MERGE_SAME|MERGE_BRANCH/, key: 'rest.mergeErr' },
  { match: 'TABLE_NOT_YOURS', key: 'err.permDenied' },
];
export const restError = (m: string, t: Translate) => friendlyError(m, t, REST_ERRORS);
