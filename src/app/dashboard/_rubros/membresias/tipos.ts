// Gimnasio y academia: tipos de la pantalla, palabras de cada rubro y errores de la base traducidos.
import { friendlyError, type ErrorRule, type Translate } from '../../_nucleo/datos/errores';
import type { DictKey } from '../../../i18n/es';

export type Perms = Record<string, boolean>;
export type Kind = 'gym' | 'education';
export type MbBranch = {
  id: string; name: string; company: string; today: string; currency: string; kind: Kind;
  me: string; staff_only: boolean; perms: Perms;
};
export type Plan = {
  id: string; name: string; kind: 'period' | 'sessions'; period_days: number; sessions: number | null; price: number;
  enrollment_fee: number; periods: number | null; requires_group: boolean; active: number;
  trial: boolean; personal: boolean; commission_pct: number; seats: number;
};
export type Group = {
  id: string; name: string; plan_id: string | null; staff_id: string | null; staff: string | null; capacity: number;
  weekdays: number[]; start_time: string; end_time: string; starts_on: string; ends_on: string | null; enrolled: number | null;
  cancel_hours: number | null; penalty_days: number; pay_per_class: number;
};
export type Agreement = { id: string; name: string; discount_pct: number };
export type Staff = { id: string; name: string; role: string };
export type Setup = {
  plans: Plan[]; groups: Group[]; staff: Staff[]; agreements: Agreement[];
  settings: { consent_text: string | null; consent_required: boolean } | null; perms: Perms;
};
export type State = 'active' | 'cancelled' | 'frozen' | 'pending' | 'expired' | 'no_sessions';
export type MemberRow = {
  id: string; name: string; phone: string | null; doc: string | null; plan: string; plan_kind: Plan['kind']; group: string | null;
  state: State; starts_on: string; ends_on: string; sessions_left: number | null; debt: number;
  personal: boolean; trial: boolean; trainer: string | null; titular: string | null;
};
export type Detail = {
  membership: {
    id: string; branch_id: string; customer_id: string; plan_id: string; group_id: string | null; status: 'active' | 'cancelled';
    starts_on: string; ends_on: string; sessions_left: number | null; price: number; periods_issued: number;
    frozen_from: string | null; frozen_until: string | null; freeze_note: string | null; cancel_reason: string | null;
    final_score: number | null; certificate_no: number | null; certified_at: string | null;
  };
  state: State; debt: number;
  customer: { id: string; name: string; phone: string | null; doc: string | null };
  plan: { id: string; name: string; kind: Plan['kind']; period_days: number; sessions: number | null; periods: number | null; price: number; trial: boolean; personal: boolean };
  trainer: { id: string; name: string; mine: boolean } | null;
  training: { id: string; date: string; trainer: string; note: string | null; today: boolean }[];
  waitlist: { id: string; date: string; group: string; start_time: string; position: number }[];
  /** Ficha de progreso: null si el rol no tiene el permiso */
  progress: Progress[] | null;
  seats: number;
  titular: { id: string; name: string } | null;
  family: { id: string; name: string; doc: string | null }[];
  agreement: { name: string; discount_pct: number } | null;
  penalties: { id: string; kind: 'late_cancel' | 'no_show'; date: string; group: string; block_until: string | null; session_taken: boolean; waived: boolean; active: boolean }[];
  /** health_flag: null si el rol no tiene el permiso del consentimiento */
  consent: { signed_at: string; signer: string; health_flag: boolean | null } | null;
  consent_required: boolean;
  birth_date: string | null;
  /** Código del carnet: null si no tiene o si el rol no tiene el permiso */
  card: string | null;
  plan_changes: { at: string; from: string; to: string; charge: number; days_added: number }[];
  group: { id: string; name: string; staff: string | null; mine: boolean } | null;
  dues: { id: string; number: number; period_from: string; period_to: string; total: number; balance: number; status: string; receipt_no: number | null; order_id: string }[];
  checkins: string[];
  bookings: { id: string; date: string; group: string; start_time: string }[];
  grades: { id: string; label: string; score: number; max_score: number; at: string }[];
  attendance: { present: number; total: number };
  perms: Perms;
};
export type ScheduleItem = {
  date: string; group_id: string; name: string; course: boolean; start_time: string; end_time: string;
  staff: string | null; capacity: number; taken: number; waiting: number | null; marked: boolean; mine: boolean;
};
/** En una clase abierta, los de la lista de espera vienen al final con waitlist_id y su posición */
export type RosterRow = {
  membership_id: string; name: string; phone: string | null; state: State; booking_id?: string | null; present?: boolean | null;
  waitlist_id?: string; position?: number;
};
export type Progress = {
  id: string; date: string; weight_kg: number | null; body_fat_pct: number | null; muscle_kg: number | null; waist_cm: number | null;
  goal: string | null; note: string | null;
};
export type AlertKind = 'booked' | 'expiring' | 'expired' | 'inactive' | 'dropping' | 'trial' | 'birthday' | 'milestone';
export type Alert = {
  kind: AlertKind; membership_id: string; name: string; phone: string | null; plan: string; date: string | null;
  sessions_left?: number | null; group?: string; start_time?: string; visits?: number; before?: number;
};
/** Las 7 preguntas del cuestionario de salud (sí/no) */
export const HEALTH_QUESTIONS = ['q1', 'q2', 'q3', 'q4', 'q5', 'q6', 'q7'] as const;
export type Consent = {
  id: string; signer: string; text: string; health: Record<string, boolean>; health_flag: boolean; health_note: string | null;
  signature: string; signed_at: string; customer: string; doc: string | null; company: string;
};
export type Commissions = {
  trainers: { trainer_id: string; name: string; sessions: number; value: number; commission: number }[];
  classes: { staff_id: string; name: string; classes: number; pay: number }[];
  sessions: { id: string; date: string; client: string; plan: string; trainer: string; value: number; commission: number }[];
};
export type Certificate = {
  certificate_no: number; final_score: number; certified_at: string; student: string; course: string; group: string | null;
  teacher: string | null; starts_on: string; ends_on: string; company: string; attendance: { present: number; total: number };
};

/** Palabra del rubro: el gimnasio habla de socios y clases; la academia, de alumnos y grupos */
export const word = (t: Translate, kind: Kind, k: 'title' | 'member' | 'members' | 'group' | 'groups' | 'sell' | 'staff' | 'plan' | 'plans') =>
  t(`mb.w.${kind === 'education' ? 'edu' : 'gym'}.${k}` as DictKey);

/** Suma días a una fecha AAAA-MM-DD sin pasar por la zona horaria del equipo */
export function plusDays(d: string, n: number): string {
  const [y, m, day] = d.split('-').map(Number);
  return new Date(Date.UTC(y, m - 1, day + n)).toISOString().slice(0, 10);
}
/** Día de la semana ISO (1 = lunes … 7 = domingo) de una fecha AAAA-MM-DD */
export function isoDow(d: string): number {
  const [y, m, day] = d.split('-').map(Number);
  return ((new Date(Date.UTC(y, m - 1, day)).getUTCDay() + 6) % 7) + 1;
}
export const WEEKDAYS = [1, 2, 3, 4, 5, 6, 7];
/** Quienes pueden ser entrenador de un paquete personal (la base lo vuelve a revisar) */
export const TRAINER_ROLES = ['instructor', 'supervisor', 'manager', 'owner'];

export const stateTone: Record<State, string> = {
  active: 'bg-emerald-500/10 text-emerald-700 dark:text-emerald-300',
  pending: 'bg-blue-500/10 text-blue-700 dark:text-blue-300',
  frozen: 'bg-sky-500/10 text-sky-700 dark:text-sky-300',
  expired: 'bg-amber-500/10 text-amber-700 dark:text-amber-300',
  no_sessions: 'bg-amber-500/10 text-amber-700 dark:text-amber-300',
  cancelled: 'bg-slate-500/10 text-slate-600 dark:text-slate-300',
};

const MB_ERRORS: ErrorRule[] = [
  { match: 'MEMBERS_OFF', key: 'mb.e.off' },
  { match: 'MB_PLAN_NAME', key: 'mb.e.planName' },
  { match: 'MB_PLAN_KIND', key: 'err.invalidData' },
  { match: 'MB_PLAN_DAYS', key: 'mb.e.planDays' },
  { match: 'MB_PLAN_SESSIONS', key: 'mb.e.planSessions' },
  { match: 'MB_PLAN_PERIODS', key: 'mb.e.planPeriods' },
  { match: 'MB_PLAN_EXISTS', key: 'mb.e.planExists' },
  { match: 'MB_PLAN_IN_USE', key: 'mb.e.planInUse' },
  { match: 'MB_PLAN_HAS_GROUPS', key: 'mb.e.planHasGroups' },
  { match: 'MB_PLAN_NOT_FOUND', key: 'mb.e.planNotFound' },
  { match: 'MB_GROUP_NAME', key: 'mb.e.groupName' },
  { match: 'MB_GROUP_EXISTS', key: 'mb.e.groupExists' },
  { match: 'MB_GROUP_CAPACITY', key: 'mb.e.capacity' },
  { match: 'MB_GROUP_DAYS', key: 'mb.e.days' },
  { match: 'MB_GROUP_TIME', key: 'mb.e.time' },
  { match: 'MB_GROUP_DATES', key: 'mb.e.groupDates' },
  { match: 'MB_GROUP_IN_USE', key: 'mb.e.groupInUse' },
  { match: 'MB_GROUP_NOT_FOUND', key: 'mb.e.groupNotFound' },
  { match: 'MB_GROUP_PLAN', key: 'mb.e.groupPlan' },
  { match: 'MB_GROUP_REQUIRED', key: 'mb.e.groupRequired' },
  { match: 'MB_GROUP_COURSE', key: 'mb.e.groupCourse' },
  { match: 'MB_GROUP_NOT_YOURS', key: 'mb.e.notYours' },
  { match: 'MB_STAFF', key: 'mb.e.staff' },
  { match: 'MB_START', key: 'mb.e.start' },
  { match: 'MB_NAME', key: 'mb.e.name' },
  { match: 'MB_DOC_MISMATCH', key: 'mb.e.docMismatch' },
  { match: 'MB_DOC_TAKEN', key: 'mb.e.docTaken' },
  { match: 'MB_DOC', key: 'mb.e.doc' },
  { match: 'MB_DUPLICATE', key: 'mb.e.duplicate' },
  { match: 'MB_NOT_FULL', key: 'mb.e.notFull' },
  { match: 'MB_FULL', key: 'mb.e.full' },
  { match: 'MB_ALREADY_WAITING', key: 'mb.e.alreadyWaiting' },
  { match: 'MB_WAITLIST_NOT_FOUND', key: 'mb.e.notFound' },
  { match: 'MB_TRIAL_USED', key: 'mb.e.trialUsed' },
  { match: 'MB_TRIAL_RENEW', key: 'mb.e.trialRenew' },
  { match: 'MB_PLAN_PERSONAL', key: 'mb.e.planPersonal' },
  { match: 'MB_PLAN_FLAGS', key: 'mb.e.planFlags' },
  { match: 'MB_PLAN_COMMISSION', key: 'mb.e.planCommission' },
  { match: 'MB_TRAINING_NOT_FOUND', key: 'mb.e.notFound' },
  { match: 'MB_TRAINING_LOCKED', key: 'mb.e.trainingLocked' },
  { match: 'MB_TRAINER', key: 'mb.e.trainer' },
  { match: 'MB_NOT_PERSONAL', key: 'mb.e.notPersonal' },
  { match: 'MB_NOT_YOUR_CLIENT', key: 'mb.e.notYourClient' },
  { match: 'MB_PROGRESS_VALUE', key: 'mb.e.progressValue' },
  { match: 'MB_PROGRESS_EMPTY', key: 'mb.e.progressEmpty' },
  { match: 'MB_PROGRESS_NOT_FOUND', key: 'mb.e.notFound' },
  { match: 'MB_PENALTY_NOT_FOUND', key: 'mb.e.notFound' },
  { match: 'MB_PENALTY', key: 'mb.e.penalty' },
  { match: 'MB_GROUP_PENALTY', key: 'mb.e.groupPenalty' },
  { match: 'MB_PLAN_SEATS', key: 'mb.e.planSeats' },
  { match: 'MB_NOT_FAMILY', key: 'mb.e.notFamily' },
  { match: 'MB_FAMILY_FULL', key: 'mb.e.familyFull' },
  { match: 'MB_FAMILY_MEMBER', key: 'mb.e.familyMember' },
  { match: 'MB_AGREEMENT_NAME', key: 'mb.e.agreementName' },
  { match: 'MB_AGREEMENT_DISCOUNT', key: 'mb.e.agreementDiscount' },
  { match: 'MB_AGREEMENT_EXISTS', key: 'mb.e.agreementExists' },
  { match: 'MB_AGREEMENT', key: 'mb.e.agreement' },
  { match: 'MB_CONSENT_TEXT', key: 'mb.e.consentText' },
  { match: 'MB_CONSENT', key: 'mb.e.consent' },
  { match: 'MB_SIGNER', key: 'mb.e.signer' },
  { match: 'MB_SIGNATURE', key: 'mb.e.signature' },
  { match: 'MB_CHANGE_PLAN', key: 'mb.e.changePlan' },
  { match: 'MB_BIRTH', key: 'mb.e.birth' },
  { match: 'MB_CANCELLED', key: 'mb.e.cancelled' },
  { match: 'MB_NOT_FROZEN', key: 'mb.e.notFrozen' },
  { match: 'MB_FROZEN', key: 'mb.e.frozen' },
  { match: 'MB_NOT_STARTED', key: 'mb.e.notStarted' },
  { match: 'MB_EXPIRED', key: 'mb.e.expired' },
  { match: 'MB_NO_SESSIONS', key: 'mb.e.noSessions' },
  { match: 'MB_DEBT', key: 'mb.e.debt' },
  { match: 'MB_ALREADY_IN', key: 'mb.e.alreadyIn' },
  { match: 'MB_ALREADY_BOOKED', key: 'mb.e.alreadyBooked' },
  { match: 'MB_BOOKING_NOT_FOUND', key: 'mb.e.bookingNotFound' },
  { match: 'MB_NO_CLASS', key: 'mb.e.noClass' },
  { match: 'MB_NOT_IN_CLASS', key: 'mb.e.notInClass' },
  { match: 'MB_NO_GROUP', key: 'mb.e.noGroup' },
  { match: 'MB_CERTIFIED', key: 'mb.e.certified' },
  { match: 'MB_NOT_CERTIFIED', key: 'mb.e.notCertified' },
  { match: 'MB_GRADE_LABEL', key: 'mb.e.gradeLabel' },
  { match: 'MB_GRADE_SCORE', key: 'mb.e.gradeScore' },
  { match: 'MB_GRADE_NOT_FOUND', key: 'mb.e.notFound' },
  { match: 'MB_COURSE_DONE', key: 'mb.e.courseDone' },
  { match: 'MB_FREEZE_DATES', key: 'mb.e.freezeDates' },
  { match: 'MB_DUES_DATE', key: 'mb.e.duesDate' },
  { match: 'MB_KIOSK_UNKNOWN', key: 'mb.e.kioskUnknown' },
  { match: 'MB_KIOSK_NO_PLAN', key: 'mb.e.kioskNoPlan' },
  { match: 'MB_INVALID', key: 'err.invalidData' },
  { match: 'MB_NOT_FOUND', key: 'mb.e.notFound' },
  { match: /Monto inválido|Precio inválido/i, key: 'cash.invalidAmount' },
  { match: /Rango de fechas/i, key: 'mb.e.dates' },
  { match: /Cliente inexistente/i, key: 'mb.e.name' },
];
export const mbError = (msg: string, t: Translate) => friendlyError(msg, t, MB_ERRORS);
