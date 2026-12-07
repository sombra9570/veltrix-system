import type { DictKey } from '../../../../i18n/es';
import { modsError, pickedKey, type Mod, type Picked } from '../../../_rubros/restaurante/mods';

/** Tipos y utilidades del punto de venta. */

export type Branch = { id: string; name: string; company: string; currency: string };
export type Product = {
  id: string; sku: string; name: string; price: number; type: string; unit: string; stock: number | null;
  mods?: Mod[]; station?: string | null; category?: string | null; photo?: string | null;
};
export type PosCat = { id: string; name: string };
export type Line = { product: Product; qty: number; opts?: Picked | null };
export type Cust = { id: string; name: string; tax_id: string | null; credit_status: string; balance: number; credit_limit: number };
export type PayMethod = 'cash' | 'qr_transfer' | 'card';
export type Translate = (k: DictKey, v?: Record<string, string | number>) => string;

/** Renglón del pedido: mismo producto con las mismas opciones */
export const lkey = (l: Line) => `${l.product.id}|${pickedKey(l.opts)}`;
/** Precio de un renglón: producto más lo que suman sus opciones */
export const lprice = (l: Line) => Number(l.product.price) + Number(l.opts?.delta ?? 0);

/** Frecuencias de pago de la venta a crédito */
export const FREQS = [
  { days: 1, label: 'pos.daily' },
  { days: 7, label: 'pos.weekly' },
  { days: 15, label: 'pos.biweekly' },
  { days: 30, label: 'pos.monthly' },
] as const;

/** Fecha local (AAAA-MM-DD) dentro de d días */
export const addDays = (d: number) => {
  const x = new Date(); x.setDate(x.getDate() + d);
  return `${x.getFullYear()}-${String(x.getMonth() + 1).padStart(2, '0')}-${String(x.getDate()).padStart(2, '0')}`;
};

export const okBox = 'border-emerald-300 bg-emerald-50 text-emerald-700 dark:border-emerald-500/30 dark:bg-emerald-500/10 dark:text-emerald-300';
export const errBox = 'border-red-300 bg-red-50 text-red-700 dark:border-red-500/30 dark:bg-red-500/10 dark:text-red-400';

/** Mensaje claro para cada error que devuelve la base al vender */
export function posError(msg: string, t: Translate) {
  const over = msg.match(/DISCOUNT_OVER_LIMIT:([\d.]+)/);
  if (over) return t('pos.discountOver', { n: Number(over[1]) });
  const opt = modsError(msg, t);
  if (opt) return opt;
  if (/CARD_OFF/.test(msg)) return t('cash.cardOff');
  if (/CREDIT_OFF/.test(msg)) return t('err.creditOff');
  if (/SERVICE_OFF/.test(msg)) return t('err.serviceOff');
  if (/PERM_DENIED/.test(msg)) return t('err.permDenied');
  if (/Stock insuficiente/i.test(msg)) return t('pos.noStock');
  if (/suspendida/i.test(msg)) return t('err.suspended');
  return t('err.generic');
}
