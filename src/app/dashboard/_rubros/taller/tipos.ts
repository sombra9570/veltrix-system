// Taller: tipos y reglas comunes de la orden de trabajo
import type { DictKey } from '../../../i18n/es';
import { friendlyError, type ErrorRule, type Translate } from '../../_nucleo/datos/errores';
import { whatsappLink } from '../../_nucleo/datos/format';

export type Status = 'received' | 'diagnosing' | 'waiting_approval' | 'waiting_parts' | 'in_progress' | 'done' | 'delivered' | 'cancelled';
export const STATUSES: Status[] = ['received', 'diagnosing', 'waiting_approval', 'waiting_parts', 'in_progress', 'done', 'delivered', 'cancelled'];
export const KINDS = ['vehicle', 'motorcycle', 'equipment', 'device', 'other'] as const;
/** Vehículos llevan kilometraje; equipos y celulares no */
export const hasKm = (kind: string | null | undefined) => kind === 'vehicle' || kind === 'motorcycle';

/** Lo que la persona puede hacer en el taller (permisos del administrador, uno por acción) */
export type Perms = Record<'create' | 'assign' | 'diagnose' | 'add_parts' | 'add_labor' | 'price' | 'remove_line' | 'quote'
  | 'progress' | 'view_all' | 'invoice' | 'deliver' | 'deliver_unpaid' | 'cancel' | 'advance' | 'parts_order'
  | 'warranty' | 'appointments' | 'reminders' | 'reports', boolean>;

/** Checklist de recepción: qué se revisa según lo que entra (vehículo o equipo) */
export type Checklist = Record<string, boolean | string>;
export const FUEL = ['0', '1/4', '1/2', '3/4', '1'] as const;
export const CHECKS: Record<string, string[]> = {
  vehicle: ['spare', 'jack', 'tools', 'radio', 'documents', 'keys'],
  motorcycle: ['helmet', 'tools', 'documents', 'keys'],
  device: ['charger', 'case', 'sim', 'memory'],
  equipment: ['charger', 'case'],
  other: [],
};
/** Enlace del cliente: seguimiento, proforma con aprobación en línea y orden para imprimir */
export const publicLink = (token: string) => `${window.location.origin}/taller/${token}`;

export type Tech = { id: string; name: string };
export type WO = {
  id: string; status: Status; problem: string; received_at: string; promised_at: string | null;
  customer: string; phone: string | null; asset: string; plate: string | null; kind: string | null; technician: string | null;
  total: number; invoiced: boolean; paid: boolean; warranty: boolean;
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
  public_token: string; checklist: Checklist; accessories: string | null; unlock_code: string | null;
  warranty_of: string | null; warranty_of_at: string | null;
  next_service_date: string | null; next_service_km: number | null; next_service_note: string | null;
  advance: number;
  parts: Part[];
  events: { from: Status | null; to: Status; at: string; by: string | null }[];
};
/** Cita del taller */
export type Appointment = {
  id: string; customer_id: string | null; asset_id: string | null; customer: string; phone: string | null; vehicle: string | null;
  reason: string | null; at: string; status: 'scheduled' | 'arrived' | 'cancelled' | 'no_show'; work_order_id: string | null;
};
/** Abre WhatsApp con el mensaje, al cliente o proveedor (sin teléfono: elige el contacto). Se llama directo desde el toque:
 *  el celular no deja abrirlo después de esperar al servidor. */
export const openWa = (phone: string | null | undefined, text: string) =>
  window.open(`${phone?.trim() ? whatsappLink(phone) : 'https://wa.me/'}?text=${encodeURIComponent(text)}`, '_blank', 'noopener');

export type Part = { id: string; description: string; qty: number; status: 'requested' | 'ordered' | 'received'; supplier: { name: string; phone: string | null } | null; at: string };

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
  { match: /WO_ADVANCE_EXCEEDS/, key: 'shop.e.advance' },
  { match: /WO_NO_WARRANTY/, key: 'shop.e.noWarranty' },
  { match: /WO_BAD_DATE/, key: 'shop.e.date' },
  { match: /turno de caja/, key: 'shop.e.shift' },
  { match: /facturada/i, key: 'shop.alreadyInvoiced' },
  { match: /factura|confirma/i, key: 'shop.invoiceFirst' },
];
export const woError = (msg: string, t: Translate) => friendlyError(msg, t, WORKSHOP_ERRORS);
