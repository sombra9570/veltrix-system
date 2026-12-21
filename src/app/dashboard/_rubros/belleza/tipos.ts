// Belleza: tipos de la pantalla y errores de la base traducidos.
import { friendlyError, type ErrorRule, type Translate } from '../../_nucleo/datos/errores';

export type Perms = Record<string, boolean>;
export type SlBranch = {
  id: string; name: string; company: string; today: string; currency: string; timezone: string;
  me: string; all: boolean; staff_only: boolean; perms: Perms;
};
export type Service = {
  id: string; name: string; price: number; duration: number; processing_start: number | null; processing: number | null;
  commission_pct: number; rebook_days: number | null; resource_kind: string | null; deposit: boolean; consent: boolean;
  staff: { user_id: string; commission_pct: number | null }[];
  /** Consumo por servicio: null si el rol no tiene el permiso */
  consumption: { product_id: string; name: string; qty: number; unit: string }[] | null;
};
export type Resource = { id: string; name: string; kind: string };
export type StaffRow = {
  id: string; name: string; role: string;
  hours: { weekday: number; start: string; end: string }[];
  time_off: { id: string; from: string; to: string; note: string | null }[];
};
export type Package = { id: string; name: string; product_id: string; service: string; sessions: number; price: number; valid_days: number };
export type ProductOpt = { id: string; name: string; price: number; unit: string; type: string };
export type Setup = {
  settings: {
    slot_minutes: number; product_commission_pct: number; inactive_days: number; cancel_hours: number | null; deposit_pct: number;
    consent_text: string | null;
  };
  services: Service[]; resources: Resource[]; staff: StaffRow[]; packages: Package[]; products: ProductOpt[]; perms: Perms;
};
export type Status = 'booked' | 'arrived' | 'done' | 'cancelled' | 'no_show';
export type Item = {
  id: string; product_id: string; service: string; staff_id: string; staff: string; resource: string | null;
  starts_at: string; ends_at: string; proc_from: string | null; proc_to: string | null; price: number;
};
export type Appointment = {
  id: string; status: Status; starts_at: string; ends_at: string; note: string | null; customer_id: string; customer: string;
  phone: string | null; late_cancel: boolean; allergies: string | null; deposit: number; needs_consent: boolean;
  /** Cuenta de la cita ya cobrada en la agenda y lo que falta pagar */
  order_id: string | null; balance: number | null;
  items: Item[];
};
export type Waiting = {
  id: string; customer_id: string; customer: string; phone: string | null; service: string | null; product_id: string | null;
  staff_id: string | null; from: string; to: string; note: string | null;
};
export type Day = {
  date: string; appointments: Appointment[];
  hours: { user_id: string; start: string; end: string }[];
  time_off: { user_id: string; from: string; to: string; note: string | null }[];
  /** null si el rol no tiene la lista de espera */
  waitlist: Waiting[] | null;
};
export type Slot = { starts_at: string; time: string; staff_id: string };
export type ClientRow = { id: string; name: string; phone: string | null; last_visit: string | null; next: string | null };
export type ClientFile = {
  customer: { id: string; name: string; phone: string | null; doc: string | null };
  notes: { preferences: string | null; allergies: string | null; updated_at: string } | null;
  history: { id: string; starts_at: string; status: Status; late_cancel: boolean; services: string | null; total: number | null }[];
  formulas: { id: string; formula: string; note: string | null; staff: string | null; created_at: string; removable: boolean }[] | null;
  photos: { id: string; kind: 'before' | 'after'; path: string; appointment_id: string | null; created_at: string }[] | null;
  packages: { id: string; name: string; product_id: string; service: string; sessions_left: number; sessions_total: number; expires_on: string; order_id: string; balance: number }[];
  consent: { signed_at: string; signer: string; health_flag: boolean | null } | null;
  org_id: string;
  perms: Perms;
};
export type AlertKind = 'waitlist' | 'tomorrow' | 'no_show' | 'rebook' | 'inactive';
export type Alert = {
  kind: AlertKind; customer_id: string; appointment_id?: string; waitlist_id?: string; name: string; phone: string | null;
  date: string | null; time?: string; detail?: string | null;
};
export type Commissions = {
  staff: { staff_id: string; name: string; services: number | null; products: number; tips: number; total: number; paid: number }[];
  rows: { date: string; staff: string; kind: 'service' | 'product' | 'tip'; description: string; client: string | null; base: number; pct: number; amount: number }[];
  can_pay: boolean;
};
export type Report = {
  appointments: { total: number; done: number; cancelled: number; late_cancel: number; no_show: number };
  sales: { services: number | null; products: number | null; tips: number; tickets: number };
  clients: { total: number; new: number }; rebooked: number;
  services: { name: string; count: number; amount: number }[];
  staff: { name: string; services: number; amount: number; booked_min: number; available_min: number }[];
  deposits_kept: number; packages_sold: number;
  gift_cards: { sold: number; sold_amount: number; outstanding: number };
};
export type GiftCard = { id: string; code: string; amount: number; balance: number; to_name: string | null; buyer: string; expires_on: string; order_id: string; balance_due: number; created_at: string };
export type Consent = {
  id: string; signer: string; text: string; health: Record<string, boolean>; health_flag: boolean; health_note: string | null;
  signature: string; signed_at: string; customer: string; doc: string | null; company: string;
};

/** Las 6 preguntas de la ficha de salud de belleza (sí/no) */
export const HEALTH_QUESTIONS = ['q1', 'q2', 'q3', 'q4', 'q5', 'q6'] as const;
export const WEEKDAYS = [1, 2, 3, 4, 5, 6, 7];

export const statusTone: Record<Status, string> = {
  booked: 'bg-blue-500/10 text-blue-700 dark:text-blue-300',
  arrived: 'bg-violet-500/10 text-violet-700 dark:text-violet-300',
  done: 'bg-emerald-500/10 text-emerald-700 dark:text-emerald-300',
  cancelled: 'bg-slate-500/10 text-slate-600 dark:text-slate-300',
  no_show: 'bg-amber-500/10 text-amber-700 dark:text-amber-300',
};

const SL_ERRORS: ErrorRule[] = [
  { match: 'SALON_OFF', key: 'sl.e.off' },
  { match: 'SL_NOT_YOURS', key: 'sl.e.notYours' },
  { match: 'SL_NOT_FOUND', key: 'sl.e.notFound' },
  { match: 'SL_SERVICE_NAME', key: 'sl.e.serviceName' },
  { match: 'SL_SERVICE_EXISTS', key: 'sl.e.serviceExists' },
  { match: 'SL_SERVICE_NOT_FOUND', key: 'sl.e.notFound' },
  { match: 'SL_SERVICE_IN_USE', key: 'sl.e.serviceInUse' },
  { match: 'SL_SERVICE_HAS_PACKAGES', key: 'sl.e.serviceHasPackages' },
  { match: 'SL_DURATION', key: 'sl.e.duration' },
  { match: 'SL_PROCESSING', key: 'sl.e.processing' },
  { match: 'SL_COMMISSION', key: 'sl.e.commission' },
  { match: 'SL_REBOOK_DAYS', key: 'sl.e.rebookDays' },
  { match: 'SL_SLOT', key: 'err.invalidData' },
  { match: 'SL_INACTIVE_DAYS', key: 'sl.e.inactiveDays' },
  { match: 'SL_DEPOSIT_PCT', key: 'sl.e.depositPct' },
  { match: 'SL_CANCEL_HOURS', key: 'sl.e.cancelHours' },
  { match: 'SL_DEPOSIT_EXCEEDS', key: 'sl.e.depositExceeds' },
  { match: 'SL_CONSUMPTION_PRODUCT', key: 'sl.e.consumptionProduct' },
  { match: 'SL_RESOURCE_NAME', key: 'sl.e.resourceName' },
  { match: 'SL_RESOURCE_EXISTS', key: 'sl.e.resourceExists' },
  { match: 'SL_RESOURCE_NOT_FOUND', key: 'sl.e.notFound' },
  { match: 'SL_RESOURCE_IN_USE', key: 'sl.e.resourceInUse' },
  { match: 'SL_RESOURCE_KIND', key: 'sl.e.resourceKind' },
  { match: 'SL_RESOURCE_BUSY', key: 'sl.e.resourceBusy' },
  { match: 'SL_NO_RESOURCE', key: 'sl.e.noResource' },
  { match: 'SL_HOURS_OVERLAP', key: 'sl.e.hoursOverlap' },
  { match: 'SL_HOURS', key: 'sl.e.hours' },
  { match: 'SL_TIME_OFF_DATES', key: 'sl.e.timeOffDates' },
  { match: 'SL_TIME_OFF_BUSY', key: 'sl.e.timeOffBusy' },
  { match: 'SL_TIME_OFF_NOT_FOUND', key: 'sl.e.notFound' },
  { match: 'SL_STAFF_SERVICE', key: 'sl.e.staffService' },
  { match: 'SL_STAFF_HOURS', key: 'sl.e.staffHours' },
  { match: 'SL_STAFF_OFF', key: 'sl.e.staffOff' },
  { match: 'SL_STAFF_BUSY', key: 'sl.e.staffBusy' },
  { match: 'SL_STAFF', key: 'sl.e.staff' },
  { match: 'SL_START', key: 'sl.e.start' },
  { match: 'SL_NO_SERVICES', key: 'sl.e.noServices' },
  { match: 'SL_NAME', key: 'sl.e.name' },
  { match: 'SL_NOT_BOOKED', key: 'sl.e.notBooked' },
  { match: 'SL_NOT_TODAY', key: 'sl.e.notToday' },
  { match: 'SL_NOT_STARTED', key: 'sl.e.notStarted' },
  { match: 'SL_CONSENT_TEXT', key: 'sl.e.consentText' },
  { match: 'SL_CONSENT', key: 'sl.e.consent' },
  { match: 'SL_SIGNER', key: 'sl.e.signer' },
  { match: 'SL_SIGNATURE', key: 'sl.e.signature' },
  { match: 'SL_WAITLIST_DATE', key: 'sl.e.waitlistDate' },
  { match: 'SL_WAITLIST_TIME', key: 'sl.e.waitlistTime' },
  { match: 'SL_WAITLIST_NOT_FOUND', key: 'sl.e.notFound' },
  { match: 'SL_PACKAGE_NAME', key: 'sl.e.packageName' },
  { match: 'SL_PACKAGE_SESSIONS', key: 'sl.e.packageSessions' },
  { match: 'SL_PACKAGE_DAYS', key: 'sl.e.packageDays' },
  { match: 'SL_PACKAGE_EXISTS', key: 'sl.e.packageExists' },
  { match: 'SL_PACKAGE_NOT_FOUND', key: 'sl.e.notFound' },
  { match: 'SL_PACKAGE_UNPAID', key: 'sl.e.packageUnpaid' },
  { match: 'SL_PACKAGE_USED', key: 'sl.e.packageUsed' },
  { match: 'SL_PACKAGE', key: 'sl.e.package' },
  { match: 'SL_GIFT_NOT_FOUND', key: 'sl.e.giftNotFound' },
  { match: 'SL_GIFT_EMPTY', key: 'sl.e.giftEmpty' },
  { match: 'SL_GIFT_UNPAID', key: 'sl.e.giftUnpaid' },
  { match: 'SL_GIFT_NOTHING', key: 'sl.e.giftNothing' },
  { match: 'SL_GIFT_DAYS', key: 'err.invalidData' },
  { match: 'SL_FORMULA_LOCKED', key: 'sl.e.formulaLocked' },
  { match: 'SL_FORMULA_NOT_FOUND', key: 'sl.e.notFound' },
  { match: 'SL_FORMULA', key: 'sl.e.formula' },
  { match: 'SL_PHOTO_PATH', key: 'err.invalidData' },
  { match: 'SL_PHOTO_NOT_FOUND', key: 'sl.e.notFound' },
  { match: /Monto inválido|Precio inválido|Cantidad inválida/i, key: 'cash.invalidAmount' },
  { match: /Rango de fechas/i, key: 'sl.e.dates' },
  { match: /Cliente inexistente/i, key: 'sl.e.name' },
  { match: /turno de caja abierto/i, key: 'sl.e.shift' },
  { match: /Producto no disponible/i, key: 'sl.e.product' },
];
export const slError = (msg: string, t: Translate) => friendlyError(msg, t, SL_ERRORS);

/** Lo que cada parte de la pantalla recibe de la pantalla del módulo */
export type ScreenProps = {
  branch: SlBranch; onChanged: () => void; flash: (ok: boolean, text: string) => void; fmt: (n: number) => string; soloLectura: boolean;
};
/** Nombre del primero: para el saludo del mensaje de WhatsApp */
export const firstName = (name: string) => name.trim().split(/\s+/)[0] ?? name;
