// Taller: tipos y reglas comunes de la orden de trabajo
import type { DictKey } from '../../../i18n/es';
import { friendlyError, type ErrorRule, type Translate } from '../../_nucleo/datos/errores';
import { whatsappLink } from '../../_nucleo/datos/format';
import { publicUrl } from '../../../copy';
import { UNITS_ERRORS } from '../../_nucleo/ventas/equipos';

export type Status = 'received' | 'diagnosing' | 'waiting_approval' | 'waiting_parts' | 'in_progress' | 'done' | 'delivered' | 'cancelled';
export const STATUSES: Status[] = ['received', 'diagnosing', 'waiting_approval', 'waiting_parts', 'in_progress', 'done', 'delivered', 'cancelled'];
/** Estados en que se piden repuestos nuevos (la misma regla que aplica la base en wo_part_request) */
export const PARTS_STATUSES: Status[] = ['received', 'diagnosing', 'waiting_approval', 'waiting_parts', 'in_progress'];
/** Lo que entra al taller. Cada tipo pertenece a un grupo, y del grupo salen el checklist, la inspección,
 *  el kilometraje y el diagrama de daños. Qué tipos ve cada empresa lo decide la base según su rubro (workshop_setup, en perfil.ts):
 *  taller mecánico solo automotores; reparación técnica, celulares y equipos. 'vehicle' es Auto. */
export type KindGroup = 'light' | 'heavy' | 'moto' | 'device' | 'equipment' | 'other';
export const KIND_GROUP: Record<string, KindGroup> = {
  vehicle: 'light', pickup: 'light', suv: 'light', motorcycle: 'moto',
  truck: 'heavy', dump_truck: 'heavy', bus: 'heavy', minibus: 'heavy',
  device: 'device', equipment: 'equipment', other: 'other',
};
/** Orden en que se muestran los tipos */
export const KINDS = Object.keys(KIND_GROUP);
export const groupOf = (kind: string | null | undefined): KindGroup => KIND_GROUP[kind ?? ''] ?? 'other';
/** Automotores llevan kilometraje y combustible; equipos y celulares no */
export const hasKm = (kind: string | null | undefined) => ['light', 'heavy', 'moto'].includes(groupOf(kind));
/** Diagrama de golpes y rayones: autos, camionetas y pesados */
export const hasDamageMap = (kind: string | null | undefined) => ['light', 'heavy'].includes(groupOf(kind));

/** Lo que la persona puede hacer en el taller (permisos del administrador, uno por acción) */
export type Perms = Record<'create' | 'assign' | 'diagnose' | 'add_parts' | 'add_labor' | 'price' | 'remove_line' | 'quote'
  | 'progress' | 'view_all' | 'invoice' | 'deliver' | 'deliver_unpaid' | 'cancel' | 'advance' | 'parts_order'
  | 'warranty' | 'appointments' | 'reminders' | 'reports' | 'parts_receive' | 'packages'
  | 'invoice_credit' | 'pay_commission' | 'diag_fee' | 'decline' | 'tests' | 'owner_change'
  | 'units_view' | 'units_receive' | 'units_setup' | 'used_buy' | 'unclaimed' | 'abandon' | 'storage_waive' | 'notes' | 'label' | 'location' | 'followup' | 'followup_dismiss' | 'booking', boolean>;

/** Checklist de recepción: qué se revisa según lo que entra (vehículo o equipo) */
export type Checklist = { [item: string]: boolean | string | Damage[] | undefined; damages?: Damage[] };
export const FUEL = ['0', '1/4', '1/2', '3/4', '1'] as const;
export const CHECKS: Record<KindGroup, string[]> = {
  light: ['spare', 'jack', 'tools', 'radio', 'documents', 'keys'],
  heavy: ['spare', 'jack', 'tools', 'radio', 'documents', 'keys', 'extinguisher', 'triangles'],
  moto: ['helmet', 'tools', 'documents', 'keys'],
  device: ['powers_on', 'screen_broken', 'wet', 'back_broken', 'charger', 'case', 'sim', 'memory'],
  equipment: ['charger', 'case'],
  other: [],
};
/** Daños marcados en el diagrama del vehículo al recibirlo (posición en % del dibujo) */
export type Damage = { x: number; y: number; t: 'dent' | 'scratch' | 'broken' };
export const DAMAGES: Damage['t'][] = ['dent', 'scratch', 'broken'];

/** Puntos de la inspección por semáforo según lo que entra; se guardan con su nombre en el idioma de quien revisa */
export const INSPECTION: Record<KindGroup, string[]> = {
  light: ['brakes', 'tires', 'oil', 'battery', 'lights', 'suspension', 'coolant', 'belts', 'wipers', 'exhaust'],
  heavy: ['brakes', 'air_brakes', 'tires', 'oil', 'battery', 'lights', 'suspension', 'coolant', 'belts', 'wipers', 'exhaust', 'hydraulics'],
  moto: ['brakes', 'tires', 'oil', 'battery', 'lights', 'chain'],
  device: ['screen', 'battery', 'port', 'camera', 'speaker', 'buttons'],
  equipment: ['power', 'cables', 'cleaning'],
  other: [],
};
export type Light = 'green' | 'yellow' | 'red';
export type Inspection = { id: string; item: string; status: Light; note: string | null; estimate: number | null; photo: string | null; decision: 'approved' | 'declined' | null };
export const light: Record<Light, string> = { green: 'bg-emerald-500', yellow: 'bg-amber-400', red: 'bg-red-500' };

/** Enlace del cliente: seguimiento, proforma con aprobación en línea y orden para imprimir */
export const publicLink = (token: string) => publicUrl(`/taller/${token}`);

export type Tech = { id: string; name: string };
/** Producto del catálogo de la sucursal (pos_catalog) */
export type CatalogItem = { id: string; name: string; price: number; stock: number | null; type: string; units?: unknown[] | null };
/** Acción sobre la orden: llama a la base, avisa y vuelve a cargar; devuelve si salió bien */
/** Llama a la base; onResult recibe lo que devolvió (por ejemplo, el cobro del adelanto para su recibo) */
export type Call = (fn: string, args: Record<string, unknown>, ok?: string, onResult?: (r: unknown) => void) => Promise<boolean>;
export type WO = {
  id: string; status: Status; problem: string; received_at: string; promised_at: string | null;
  customer: string; phone: string | null; asset: string; plate: string | null; kind: string | null; technician: string | null;
  total: number; invoiced: boolean; paid: boolean; warranty: boolean;
  /** Dónde está guardado el equipo en el local (interno) */
  location: string | null;
};
export type Board = { perms: Perms; manager: boolean; technicians: Tech[]; orders: WO[]; clock: { work_order_id: string; since: string } | null };
export type Line = { id: string; kind: string; description: string; qty: number; price: number; total: number };
/** Prueba de funciones del equipo: cada punto ok, falla o no aplica; antes de reparar y después */
export type TestResult = 'ok' | 'fail' | 'na';
export type Tests = { before?: Record<string, TestResult>; after?: Record<string, TestResult> };
export const TESTS = ['touch', 'display', 'charge', 'battery', 'camera', 'speaker', 'mic', 'wifi', 'signal', 'biometric', 'buttons'] as const;
/** Servicio técnico: pickup_until = plazo de retiro (AAAA-MM-DD) de un equipo Terminado; pickup_days y storage_fee = regla
 *  de retiro de la empresa (sale en la orden desde la recepción); storage = almacenaje que corre; storage_order = cobrado aparte */
export type Repair = {
  fee: number; tests: Tests; declined: boolean; pickup_until?: string | null;
  pickup_days?: number | null; storage_fee?: number | null;
  storage?: { days: number; fee: number; due: number } | null;
  storage_order?: { total: number; due: number } | null;
  abandoned?: { at: string; destination: 'stock' | 'parts' | 'recycle'; by: string | null } | null;
};
export type Detail = {
  id: string; branch_id: string; status: Status; problem: string; diagnosis: string | null; received_at: string; promised_at: string | null;
  delivered_at: string | null; odometer: number | null; odometer_out: number | null; warranty_days: number;
  quote_sent_at: string | null; approved_at: string | null; approved_by: string | null; approval_note: string | null;
  technician_id: string | null; currency: string; invoiced: boolean; total: number; due: number | null; paid: boolean;
  customer: { name: string; phone: string | null };
  asset: { id: string; kind: string; brand: string | null; model: string | null; identifier: string | null; year: number | null; color: string | null; visits: number } | null;
  lines: Line[];
  public_token: string; checklist: Checklist; accessories: string | null; unlock_code: string | null;
  /** Notas internas del personal (nunca le llegan al cliente) */
  notes: { id: string; body: string; at: string; by: string | null }[];
  /** Dónde está guardado el equipo en el local (estante, caja); interno, no le llega al cliente */
  location: string | null;
  warranty_of: string | null; warranty_of_at: string | null;
  next_service_date: string | null; next_service_km: number | null; next_service_note: string | null;
  advance: number;
  parts: Part[];
  signed: boolean; credit: boolean; credit_pending: boolean; customer_credit: boolean | null;
  /** Servicio técnico: cobro de revisión, prueba de funciones y si el cliente no aprobó la reparación */
  repair: Repair;
  survey: { rating: number; comment: string | null } | null;
  cost: number | null; hours: number; std_hours: number | null;
  clock: { user: string; running: boolean; mine: boolean; hours: number; since: string }[];
  inspection: Inspection[];
  recommended: { item: string; status: Light; note: string | null; estimate: number | null; at: string }[];
  events: { from: Status | null; to: Status; at: string; by: string | null }[];
};
/** Cita del taller */
export type Appointment = {
  id: string; customer_id: string | null; asset_id: string | null; customer: string; phone: string | null; vehicle: string | null;
  reason: string | null; at: string; status: 'requested' | 'scheduled' | 'arrived' | 'cancelled' | 'no_show'; work_order_id: string | null;
};
/** Abre WhatsApp con el mensaje, al cliente o proveedor (sin teléfono: elige el contacto). Se llama directo desde el toque:
 *  el celular no deja abrirlo después de esperar al servidor. */
export const openWa = (phone: string | null | undefined, text: string) =>
  window.open(`${phone?.trim() ? whatsappLink(phone) : 'https://wa.me/'}?text=${encodeURIComponent(text)}`, '_blank', 'noopener');

export type Part = { id: string; description: string; qty: number; status: 'requested' | 'ordered' | 'received'; product_id: string | null; supplier: { name: string; phone: string | null } | null; at: string };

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
  { match: /WO_KIND/, key: 'shop.e.kind' },
  { match: /WO_TESTS/, key: 'shop.e.tests' },
  { match: /WO_IMEI/, key: 'shop.e.imei' },
  { match: /WO_OTHER_OWNER/, key: 'shop.e.otherOwner' },
  { match: /WO_PKG_BRAND/, key: 'shop.e.pkBrand' },
  { match: /WO_PKG_DUP/, key: 'shop.e.pkDup' },
  { match: /WO_PKG_FIT/, key: 'shop.e.pkFit' },
  ...UNITS_ERRORS,
  { match: 'USED_ATT_REPORTED', key: 'used.e.reported' },
  { match: 'USED_ATT', key: 'used.e.att' },
  { match: 'USED_SELLER', key: 'used.e.seller' },
  { match: 'USED_IDENT', key: 'used.e.ident' },
  { match: 'USED_CONSENT', key: 'used.e.consent' },
  { match: 'USED_DOC', key: 'used.e.doc' },
  { match: 'USED_PRICE', key: 'used.e.price' },
  { match: 'USED_METHOD', key: 'used.e.method' },
  { match: 'USED_NO_SHIFT', key: 'used.e.noShift' },
  { match: 'UNCLAIMED_NOTICE', key: 'unc.e.notice' },
  { match: 'UNCLAIMED_LIMIT', key: 'unc.e.limit' },
  { match: 'UNCLAIMED_FINAL', key: 'unc.e.final' },
  { match: 'WO_NOTE', key: 'note.e.body' },
  { match: 'WO_LOCATION', key: 'loc.e.long' },
  { match: 'WO_RECO_DONE', key: 'fu.e.done' },
  { match: 'BOOKING_DAYS', key: 'bk.e.days' },
  { match: 'BOOKING_HOURS', key: 'bk.e.hours' },
  { match: 'BOOKING_RANGE', key: 'bk.e.range' },
  { match: 'REVIEW_URL', key: 'rv.e.url' },
  { match: 'UNCLAIMED_FEE', key: 'unc.e.fee' },
  { match: 'WO_STORAGE_DUE', key: 'stor.e.due' },
  { match: 'WO_STORAGE_UNPAID', key: 'stor.e.unpaid' },
  { match: 'WO_STORAGE_PENDING', key: 'stor.e.unpaid' },
  { match: 'WO_STORAGE_DRAFT', key: 'stor.e.draft' },
  { match: 'WO_STORAGE_NONE', key: 'stor.e.none' },
  { match: 'WO_ABANDON_NOT_READY', key: 'aband.e.notReady' },
  { match: 'WO_ABANDON_INVOICED', key: 'aband.e.invoiced' },
  { match: 'WO_ABANDON_ADVANCE', key: 'aband.e.advance' },
  { match: 'WO_ABANDON_DEST', key: 'aband.e.dest' },
  { match: /Kilometraje inválido/, key: 'shop.e.km' },
  { match: /WO_ADVANCE_EXCEEDS/, key: 'shop.e.advance' },
  { match: /WO_NO_WARRANTY/, key: 'shop.e.noWarranty' },
  { match: /WO_BAD_DATE/, key: 'shop.e.date' },
  { match: /turno de caja/, key: 'shop.e.shift' },
  { match: /WO_CREDIT_PENDING/, key: 'shop.e.creditPending' },
  { match: /WO_PART_PRODUCT/, key: 'shop.e.partProduct' },
  { match: /WO_DECIDED/, key: 'shop.e.decided' },
  { match: /facturada/i, key: 'shop.alreadyInvoiced' },
  { match: /factura|confirma/i, key: 'shop.invoiceFirst' },
];
export const woError = (msg: string, t: Translate) => friendlyError(msg, t, WORKSHOP_ERRORS);
