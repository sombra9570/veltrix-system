// Taller: tipos y reglas comunes de la orden de trabajo
import type { DictKey } from '../../../i18n/es';
import { friendlyError, type ErrorRule, type Translate } from '../../_nucleo/datos/errores';

export type Status = 'received' | 'diagnosing' | 'waiting_approval' | 'waiting_parts' | 'in_progress' | 'done' | 'delivered' | 'cancelled';
export const STATUSES: Status[] = ['received', 'diagnosing', 'waiting_approval', 'waiting_parts', 'in_progress', 'done', 'delivered', 'cancelled'];
export const KINDS = ['vehicle', 'motorcycle', 'equipment', 'device', 'other'] as const;
/** Vehículos llevan kilometraje; equipos y celulares no */
export const hasKm = (kind: string | null | undefined) => kind === 'vehicle' || kind === 'motorcycle';

/** Lo que la persona puede hacer en el taller (permisos del administrador, uno por acción) */
export type Perms = Record<'create' | 'assign' | 'diagnose' | 'add_parts' | 'add_labor' | 'price' | 'remove_line' | 'quote'
  | 'progress' | 'view_all' | 'invoice' | 'deliver' | 'deliver_unpaid' | 'cancel', boolean>;

export type Tech = { id: string; name: string };
export type WO = {
  id: string; status: Status; problem: string; received_at: string; promised_at: string | null;
  customer: string; phone: string | null; asset: string; plate: string | null; kind: string | null; technician: string | null;
  total: number; invoiced: boolean; paid: boolean;
};
export type Board = { perms: Perms; technicians: Tech[]; orders: WO[] };
export type Line = { id: string; kind: string; description: string; qty: number; price: number; total: number };
export type Detail = {
  id: string; status: Status; problem: string; diagnosis: string | null; received_at: string; promised_at: string | null;
  delivered_at: string | null; odometer: number | null; odometer_out: number | null; warranty_days: number;
  quote_sent_at: string | null; approved_at: string | null; approved_by: string | null; approval_note: string | null;
  technician_id: string | null; currency: string; invoiced: boolean; total: number; due: number | null; paid: boolean;
  customer: { name: string; phone: string | null };
  asset: { id: string; kind: string; brand: string | null; model: string | null; identifier: string | null; year: number | null; color: string | null; visits: number } | null;
  lines: Line[];
};

export const pill: Record<Status, string> = {
  received: 'bg-slate-100 text-slate-700 dark:bg-slate-800 dark:text-slate-300',
  diagnosing: 'bg-blue-50 text-blue-700 dark:bg-blue-500/10 dark:text-blue-300',
  waiting_approval: 'bg-amber-50 text-amber-700 dark:bg-amber-500/10 dark:text-amber-300',
  waiting_parts: 'bg-orange-50 text-orange-700 dark:bg-orange-500/10 dark:text-orange-300',
  in_progress: 'bg-indigo-50 text-indigo-700 dark:bg-indigo-500/10 dark:text-indigo-300',
  done: 'bg-emerald-50 text-emerald-700 dark:bg-emerald-500/10 dark:text-emerald-300',
  delivered: 'bg-slate-100 text-slate-500 dark:bg-slate-800 dark:text-slate-400',
  cancelled: 'bg-red-50 text-red-700 dark:bg-red-500/10 dark:text-red-300',
};
export const statusLabel = (s: Status) => `shop.s.${s}` as DictKey;

/** Errores de órdenes de trabajo (además de los comunes) */
const WORKSHOP_ERRORS: ErrorRule[] = [
  { match: /WO_NOT_APPROVED/, key: 'shop.e.notApproved' },
  { match: /WO_NOT_DONE/, key: 'shop.e.notDone' },
  { match: /WO_UNPAID/, key: 'shop.e.unpaid' },
  { match: /WO_BAD_STEP/, key: 'shop.e.badStep' },
  { match: /WO_NO_LINES/, key: 'shop.e.noLines' },
  { match: /WO_CLOSED/, key: 'shop.e.closed' },
  { match: /Kilometraje inválido/, key: 'shop.e.km' },
  { match: /facturada/i, key: 'shop.alreadyInvoiced' },
  { match: /factura|confirma/i, key: 'shop.invoiceFirst' },
];
export const woError = (msg: string, t: Translate) => friendlyError(msg, t, WORKSHOP_ERRORS);
