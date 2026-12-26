// Salud: tipos de la pantalla y errores de la base traducidos.
import { friendlyError, type ErrorRule, type Translate } from '../../_nucleo/datos/errores';

export type Perms = Record<string, boolean>;
export type ClBranch = {
  id: string; name: string; company: string; today: string; currency: string; timezone: string; me: string; all: boolean; org_id: string; perms: Perms;
};
export type Field = { key: string; label: string; type: 'text' | 'long' | 'number' | 'select' | 'check' | 'date'; options: string[]; required: boolean };
export type Template = { id: string; name: string; specialty: string | null; fields: Field[]; vitals: boolean };
export type Service = {
  id: string; name: string; price: number; duration: number; room_kind: string | null; followup_days: number | null; template_id: string | null; staff: string[];
};
export type Room = { id: string; name: string; kind: string };
export type StaffRow = {
  id: string; name: string; role: string; specialty: string | null; license: string | null;
  hours: { weekday: number; start: string; end: string }[];
  time_off: { id: string; from: string; to: string; note: string | null }[];
};
export type Plan = { id: string; name: string; insurer: string | null; prices: { product_id: string; covered_pct: number }[] };
export type Package = { id: string; name: string; product_id: string; service: string; sessions: number; price: number; valid_days: number };
export type ProductOpt = { id: string; name: string; price: number; unit: string };
export type Question = { key: string; label: string };
export type Setup = {
  settings: { slot_minutes: number; inactive_days: number; print_header: string | null; intake_text: string | null; intake_questions: Question[] };
  services: Service[]; templates: Template[]; rooms: Room[]; staff: StaffRow[]; plans: Plan[]; packages: Package[]; products: ProductOpt[]; perms: Perms;
};
export type Status = 'booked' | 'arrived' | 'done' | 'cancelled' | 'no_show';
export type Appointment = {
  id: string; status: Status; starts_at: string; ends_at: string; note: string | null; customer_id: string; customer: string; phone: string | null;
  product_id: string; service: string; staff_id: string; staff: string; room_id: string | null; room: string | null; price: number;
  allergies: string | null; alerts: string | null; note_status: 'draft' | 'closed' | null;
  /** Cuenta de la consulta ya cobrada en la agenda y lo que falta pagar */
  order_id: string | null; balance: number | null; covered: number;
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
export type PatientRow = { id: string; name: string; phone: string | null; doc: string | null; last_visit: string | null; next: string | null };
export type Vitals = Partial<Record<VitalKey, number>>;
export type Note = {
  id: string; appointment_id: string | null; staff_id: string; staff: string; template: string | null; fields: Field[];
  data: Record<string, string | number | boolean>; vitals: Vitals; reason: string | null; diagnosis: string | null; plan: string | null;
  status: 'draft' | 'closed'; closed_at: string | null; created_at: string; mine: boolean;
  amendments: { text: string; staff: string; created_at: string }[];
};
export type DocKind = 'prescription' | 'exam_order' | 'report' | 'certificate';
export type DocItem = { drug?: string; dose?: string | null; frequency?: string | null; duration?: string | null; exam?: string; note?: string | null };
export type Doc = { id: string; kind: DocKind; items: DocItem[]; body: string | null; staff: string; mine: boolean; voided: boolean; created_at: string; today: boolean };
export type PatientFile = {
  customer: { id: string; name: string; phone: string | null; doc: string | null };
  info: { birth_date: string | null; sex: 'f' | 'm' | 'x' | null; allergies: string | null; alerts: string | null; background: string | null; emergency_contact: string | null; updated_at: string } | null;
  history: { id: string; starts_at: string; status: Status; product_id: string; service: string; staff: string; price: number; covered: number }[];
  /** null si no puede ver la historia clínica de este paciente */
  notes: Note[] | null; documents: Doc[] | null;
  files: { id: string; kind: 'exam' | 'image' | 'document'; label: string | null; path: string; created_at: string }[] | null;
  plans: { plan_id: string; name: string; member_no: string | null; valid_until: string | null }[];
  packages: { id: string; name: string; product_id: string; service: string; sessions_left: number; sessions_total: number; expires_on: string; order_id: string; balance: number }[];
  intake: { signed_at: string; signer: string; flag: boolean | null } | null;
  scores: { scale: string; value: number; date: string }[] | null;
  records: boolean; org_id: string; perms: Perms;
};
export type PrintDoc = {
  id: string; kind: DocKind; items: DocItem[]; body: string | null; voided: boolean; date: string; staff: string; specialty: string | null; license: string | null;
  patient: string; doc: string | null; birth: string | null; age: number | null; company: string; branch: string; header: string | null;
};
export type Intake = {
  id: string; signer: string; text: string; questions: Question[]; answers: Record<string, boolean>; flag: boolean; note: string | null;
  signature: string; signed_at: string; customer: string; doc: string | null; company: string;
};
export type AlertKind = 'waitlist' | 'tomorrow' | 'no_show' | 'followup' | 'inactive';
export type Alert = {
  kind: AlertKind; customer_id: string; appointment_id?: string; waitlist_id?: string; name: string; phone: string | null;
  date: string | null; time?: string; detail?: string | null; staff?: string | null;
};
export type Claim = {
  id: string; plan: string; insurer: string | null; patient: string; member_no: string | null; service: string; date: string; amount: number;
  status: 'pending' | 'paid' | 'rejected'; reference: string | null; settled_at: string | null;
};
export type Report = {
  appointments: { total: number; done: number; cancelled: number; no_show: number };
  sales: { services: number | null; products: number | null; covered: number };
  patients: { total: number; new: number };
  services: { name: string; count: number; amount: number }[];
  staff: { name: string; done: number; no_show: number; amount: number; booked_min: number; available_min: number }[];
  claims: { pending: number; paid: number; rejected: number };
  packages_sold: number; notes_open: number;
};

export const VITALS = ['bp_sys', 'bp_dia', 'pulse', 'resp', 'temp', 'spo2', 'weight', 'height', 'glucose'] as const;
export type VitalKey = (typeof VITALS)[number];
export const FIELD_TYPES: Field['type'][] = ['text', 'long', 'number', 'select', 'check', 'date'];
export const DOC_KINDS: DocKind[] = ['prescription', 'exam_order', 'report', 'certificate'];
/** El permiso de cada tipo de documento */
export const DOC_PERM: Record<DocKind, string> = {
  prescription: 'clinic.prescriptions', exam_order: 'clinic.exam_orders', report: 'clinic.medical_reports', certificate: 'clinic.medical_reports',
};
export const WEEKDAYS = [1, 2, 3, 4, 5, 6, 7];

export const statusTone: Record<Status, string> = {
  booked: 'bg-blue-500/10 text-blue-700 dark:text-blue-300',
  arrived: 'bg-violet-500/10 text-violet-700 dark:text-violet-300',
  done: 'bg-emerald-500/10 text-emerald-700 dark:text-emerald-300',
  cancelled: 'bg-slate-500/10 text-slate-600 dark:text-slate-300',
  no_show: 'bg-amber-500/10 text-amber-700 dark:text-amber-300',
};

const CL_ERRORS: ErrorRule[] = [
  { match: 'CLINIC_OFF', key: 'cl.e.off' },
  { match: 'CL_NOT_YOURS', key: 'cl.e.notYours' },
  { match: 'CL_NOT_FOUND', key: 'cl.e.notFound' },
  { match: 'CL_SERVICE_NAME', key: 'cl.e.serviceName' },
  { match: 'CL_SERVICE_EXISTS', key: 'cl.e.serviceExists' },
  { match: 'CL_SERVICE_NOT_FOUND', key: 'cl.e.notFound' },
  { match: 'CL_SERVICE_IN_USE', key: 'cl.e.serviceInUse' },
  { match: 'CL_SERVICE_HAS_PACKAGES', key: 'cl.e.serviceHasPackages' },
  { match: 'CL_DURATION', key: 'cl.e.duration' },
  { match: 'CL_FOLLOWUP_DAYS', key: 'cl.e.followupDays' },
  { match: 'CL_SLOT', key: 'err.invalidData' },
  { match: 'CL_INACTIVE_DAYS', key: 'cl.e.inactiveDays' },
  { match: 'CL_TEMPLATE_NAME', key: 'cl.e.templateName' },
  { match: 'CL_TEMPLATE_FIELD', key: 'cl.e.templateField' },
  { match: 'CL_TEMPLATE_EXISTS', key: 'cl.e.templateExists' },
  { match: 'CL_TEMPLATE_NOT_FOUND', key: 'cl.e.notFound' },
  { match: 'CL_ROOM_NAME', key: 'cl.e.roomName' },
  { match: 'CL_ROOM_EXISTS', key: 'cl.e.roomExists' },
  { match: 'CL_ROOM_NOT_FOUND', key: 'cl.e.notFound' },
  { match: 'CL_ROOM_IN_USE', key: 'cl.e.roomInUse' },
  { match: 'CL_ROOM_KIND', key: 'cl.e.roomKind' },
  { match: 'CL_ROOM_BUSY', key: 'cl.e.roomBusy' },
  { match: 'CL_NO_ROOM', key: 'cl.e.noRoom' },
  { match: 'CL_HOURS_OVERLAP', key: 'cl.e.hoursOverlap' },
  { match: 'CL_HOURS', key: 'cl.e.hours' },
  { match: 'CL_TIME_OFF_DATES', key: 'cl.e.timeOffDates' },
  { match: 'CL_TIME_OFF_BUSY', key: 'cl.e.timeOffBusy' },
  { match: 'CL_TIME_OFF_NOT_FOUND', key: 'cl.e.notFound' },
  { match: 'CL_STAFF_SERVICE', key: 'cl.e.staffService' },
  { match: 'CL_STAFF_HOURS', key: 'cl.e.staffHours' },
  { match: 'CL_STAFF_OFF', key: 'cl.e.staffOff' },
  { match: 'CL_STAFF_BUSY', key: 'cl.e.staffBusy' },
  { match: 'CL_STAFF', key: 'cl.e.staff' },
  { match: 'CL_START', key: 'cl.e.start' },
  { match: 'CL_NAME', key: 'cl.e.name' },
  { match: 'CL_NOT_BOOKED', key: 'cl.e.notBooked' },
  { match: 'CL_NOT_TODAY', key: 'cl.e.notToday' },
  { match: 'CL_NOT_STARTED', key: 'cl.e.notStarted' },
  { match: 'CL_BIRTH', key: 'cl.e.birth' },
  { match: 'CL_VITALS', key: 'cl.e.vitals' },
  // El campo de la plantilla viene en el mensaje (CL_FIELD_REQUIRED:Etiqueta) para decir cuál falta
  { match: /CL_FIELD_REQUIRED:(.+)/, key: 'cl.e.fieldRequired', vars: (m) => ({ field: m[1].trim() }) },
  { match: /CL_FIELD:(.+)/, key: 'cl.e.field', vars: (m) => ({ field: m[1].trim() }) },
  { match: 'CL_NOTE_NOT_FOUND', key: 'cl.e.notFound' },
  { match: 'CL_NOTE_CLOSED', key: 'cl.e.noteClosed' },
  { match: 'CL_NOTE_OPEN', key: 'cl.e.noteOpen' },
  { match: 'CL_NOTE_EXISTS', key: 'cl.e.noteExists' },
  { match: 'CL_NOTE_EMPTY', key: 'cl.e.noteEmpty' },
  { match: 'CL_AMEND_TEXT', key: 'cl.e.amendText' },
  { match: 'CL_DOC_EMPTY', key: 'cl.e.docEmpty' },
  { match: 'CL_DOC_VOIDED', key: 'cl.e.docVoided' },
  { match: 'CL_DOC_LOCKED', key: 'cl.e.docLocked' },
  { match: 'CL_FILE_PATH', key: 'err.invalidData' },
  { match: 'CL_SCALE_VALUE', key: 'cl.e.scaleValue' },
  { match: 'CL_SCALE', key: 'cl.e.scale' },
  { match: 'CL_INTAKE_TEXT', key: 'cl.e.intakeText' },
  { match: 'CL_INTAKE_QUESTION', key: 'cl.e.intakeQuestion' },
  { match: 'CL_SIGNER', key: 'cl.e.signer' },
  { match: 'CL_SIGNATURE', key: 'cl.e.signature' },
  { match: 'CL_WAITLIST_DATE', key: 'cl.e.waitlistDate' },
  { match: 'CL_WAITLIST_TIME', key: 'cl.e.waitlistTime' },
  { match: 'CL_WAITLIST_NOT_FOUND', key: 'cl.e.notFound' },
  { match: 'CL_PACKAGE_AND_PLAN', key: 'cl.e.packageAndPlan' },
  { match: 'CL_PACKAGE_NAME', key: 'cl.e.packageName' },
  { match: 'CL_PACKAGE_SESSIONS', key: 'cl.e.packageSessions' },
  { match: 'CL_PACKAGE_DAYS', key: 'cl.e.packageDays' },
  { match: 'CL_PACKAGE_EXISTS', key: 'cl.e.packageExists' },
  { match: 'CL_PACKAGE_NOT_FOUND', key: 'cl.e.notFound' },
  { match: 'CL_PACKAGE_UNPAID', key: 'cl.e.packageUnpaid' },
  { match: 'CL_PACKAGE_USED', key: 'cl.e.packageUsed' },
  { match: 'CL_PACKAGE', key: 'cl.e.package' },
  { match: 'CL_PLAN_NAME', key: 'cl.e.planName' },
  { match: 'CL_PLAN_EXISTS', key: 'cl.e.planExists' },
  { match: 'CL_PLAN_NOT_FOUND', key: 'cl.e.notFound' },
  { match: 'CL_PLAN_PATIENT', key: 'cl.e.planPatient' },
  { match: 'CL_PLAN_SERVICE', key: 'cl.e.planService' },
  { match: 'CL_COVERED_PCT', key: 'cl.e.coveredPct' },
  { match: 'CL_CLAIM_SETTLED', key: 'cl.e.claimSettled' },
  { match: /Monto inválido|Precio inválido|Cantidad inválida/i, key: 'cash.invalidAmount' },
  { match: /Rango de fechas/i, key: 'cl.e.dates' },
  { match: /Cliente inexistente/i, key: 'cl.e.name' },
  { match: /turno de caja abierto/i, key: 'cl.e.shift' },
  { match: /excede la deuda/i, key: 'cl.e.exceeds' },
  { match: /Producto no disponible/i, key: 'cl.e.product' },
];
export const clError = (msg: string, t: Translate) => friendlyError(msg, t, CL_ERRORS);

/** Lo que cada parte de la pantalla recibe de la pantalla del módulo */
export type ScreenProps = {
  branch: ClBranch; onChanged: () => void; flash: (ok: boolean, text: string) => void; fmt: (n: number) => string; soloLectura: boolean;
};
/** Nombre del primero: para el saludo del mensaje de WhatsApp */
export const firstName = (name: string) => name.trim().split(/\s+/)[0] ?? name;
/** Profesionales que hacen el servicio (si el servicio no tiene una lista, cualquiera); sin "ver toda la agenda", solo uno mismo */
export function staffFor(s: Service | undefined, setup: Setup, all: boolean, me: string) {
  const list = s && s.staff.length ? setup.staff.filter((x) => s.staff.includes(x.id)) : setup.staff;
  return all ? list : list.filter((x) => x.id === me);
}
