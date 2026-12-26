'use client';
import { useCallback, useMemo, useState, type ReactNode } from 'react';
import { rpc, supabase } from '../../../lib/supabase';
import { useLoadOnOpen } from '../../../lib/hooks';
import { useLanguage } from '../../language-selector';
import { BUSINESS_CATEGORIES } from '../../business-catalog';
import { parseAmount } from '../_nucleo/datos/format';
import { PurgeOrg } from './purge-org';
import { accountMoney } from '../../plan-money';
import { FULL_ACCESS, type BillingAccess } from './cobros-permisos';
import { SubscriptionReceiptButtons } from '../_nucleo/ventas/receipt-buttons';
import { MotivoBajaFicha } from './motivos-baja';

// Clientes del superadmin: estado de pago de cada cuenta (calculado en la base por org_account_state),
// lista con filtros y la ficha de la cuenta con sus pagos, comprobantes, plan, equipo, notas, historial y acciones.
// La cuenta paga su suscripción en su moneda (cobranza de Bolivia en bolivianos); los ingresos se suman en USD al cambio del día.

export type AccountState = 'demo' | 'expired_trial' | 'overdue' | 'grace' | 'pilot' | 'trial' | 'due_soon' | 'prepaid' | 'current';
type Health = 'red' | 'yellow' | 'green' | 'none';
type Status = {
  state: AccountState; until: string | null; days: number | null; months_ahead: number | null; debt_usd: number | null;
  pilot_pct?: number | null; next_charge?: string | null;
  currency: string; price_local: number; debt_local: number | null; price_now: number; ever_paid: boolean; read_only_since: string | null; purge_on: string | null; purge_days: number;
  purge_auto: boolean; last_change: string | null; last_login: string | null; last_active: string | null; health: Health;
};
type Usage = { users: number; max_users: number | null; branches: number; max_branches: number | null; companies: number;
  max_companies: number | null; storage_mb: number; max_storage_mb: number | null };
export type Account = {
  org_id: string; name: string; email: string | null; created_at: string; country: string | null; city: string | null;
  plan_code: string; plan: string; list_price: number; currency: string; is_pilot: boolean; trial_ends_at: string | null; next_billing_date: string | null;
  founder_discount_pct: number; founder_until: string | null; referral_credit_pct: number; cats: string[]; status: Status;
  last_payment: { at: string; amount_usd: number; method: string; currency: string | null; amount_paid: number | null; months: number | null } | null;
  usage: Usage; pending_proofs: number; open_promise: { date: string; amount: number | null } | null;
  routes: { contracted: number; used: number } | null; owner: { user_id: string; name: string | null; email: string | null } | null;
};
type Payment = {
  id: string; at: string; status: string; gateway: string; ref: string | null; method: string | null; currency: string | null;
  amount_paid: number | null; amount_usd: number; months: number | null; routes: number | null; kind: 'period' | 'extra_routes';
  period_start: string | null; period_end: string | null;
  note: string | null; recorded_by: string | null; can_void: boolean; void: { reason: string; at: string; by: string | null } | null;
};
type Proof = { id: string; at: string; months: number; amount: number; currency: string; method: string; reference: string | null;
  path: string; status: 'pending' | 'approved' | 'rejected'; note: string | null; decided_at: string | null; decided_by: string | null };
type Note = { id: string; at: string; body: string; promise_date: string | null; promise_amount: number | null; done_at: string | null; by: string | null };
type Activity = { at: string; table: string; action: string; by: string | null; data: Record<string, unknown> | null };
type Detail = {
  account: Account; payments: Payment[]; proofs: Proof[]; notes: Note[]; activity: Activity[];
  price: { list: number; currency: string; addons: number; founder_pct: number; referral_pct: number; now: number; now_usd: number; rate: number; route_price: number | null };
  owner_accounts: { org_id: string; name: string; state: AccountState }[];
  plans: { code: string; name: string; price_usd: number; max_users: number; max_branches: number; max_companies: number }[];
  modules: string[];
  companies: { name: string; type: string; cats: string[]; branches: number }[];
  team: { name: string; role: string; active: boolean; last_login: string | null }[];
};
/** Recordatorio de Veltrix al dueño de una cuenta: le llega a la campana de Veltrix y como notificación. */
export type ReminderDraft = { org_id: string; name: string; title: string; body: string };

const CAT_LABEL: Record<string, string> = Object.fromEntries(BUSINESS_CATEGORIES.map((c) => [c.id, `${c.icon} ${c.label.split(' / ')[0]}`]));
const MOD_LABEL: Record<string, string> = {
  retail: 'Ventas', inventory: 'Inventario', purchasing: 'Compras', finance: 'Finanzas', restaurant: 'Restaurante',
  workshop: 'Taller', field_collection: 'Cobranza en calle', distribution: 'Distribución', transport: 'Transporte', membership: 'Membresías', salon: 'Agenda del salón', clinic: 'Consultorio', hr: 'Personal',
};
const ROLE_LABEL: Record<string, string> = {
  owner: 'Dueño', supervisor: 'Supervisor', cashier: 'Cajero', vendor: 'Vendedor', collector: 'Cobrador', waiter: 'Mesero',
  kitchen: 'Cocina', technician: 'Técnico', storekeeper: 'Almacén', accountant: 'Contador', director: 'Director',
  secretary: 'Secretariado', reception: 'Recepción', delivery: 'Delivery', housekeeping: 'Camarera de pisos', instructor: 'Instructor', teacher: 'Docente', professional: 'Profesional', manager: 'Gerente',
};
export const METHOD_LABEL: Record<string, string> = {
  cash: 'Efectivo', qr: 'QR', transfer: 'Transferencia', card: 'Tarjeta', other: 'Otro', manual: 'Manual', paddle: 'Tarjeta (Paddle)', lemonsqueezy: 'Tarjeta',
};
export const STATE_INFO: Record<AccountState, { label: string; badge: string }> = {
  overdue:       { label: 'Atrasado',       badge: 'bg-red-500/10 text-red-500 dark:text-red-300 border-red-500/30' },
  grace:         { label: 'Atrasado',       badge: 'bg-red-500/10 text-red-500 dark:text-red-300 border-red-500/30' },
  expired_trial: { label: 'Prueba vencida', badge: 'bg-red-500/10 text-red-500 dark:text-red-300 border-red-500/30' },
  due_soon:      { label: 'Por vencer',     badge: 'bg-amber-500/10 text-amber-600 dark:text-amber-300 border-amber-500/30' },
  trial:         { label: 'En prueba',      badge: 'bg-sky-500/10 text-sky-600 dark:text-sky-300 border-sky-500/30' },
  pilot:         { label: 'Piloto',         badge: 'bg-sky-500/10 text-sky-600 dark:text-sky-300 border-sky-500/30' },
  current:       { label: 'Al día',         badge: 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-300 border-emerald-500/30' },
  prepaid:       { label: 'Adelantado',     badge: 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-300 border-emerald-500/30' },
  demo:          { label: 'Demo',           badge: 'bg-slate-500/10 text-slate-600 dark:text-slate-300 border-slate-500/30' },
};
const HEALTH_DOT: Record<Health, string> = { red: 'bg-red-500', yellow: 'bg-amber-400', green: 'bg-emerald-500', none: 'bg-slate-400' };

export const fmtDate = (d: string | null | undefined) => (d ? new Date(d.length === 10 ? `${d}T12:00:00` : d).toLocaleDateString('es-BO') : '—');
export const ago = (d: string | null) => {
  if (!d) return 'sin actividad';
  const days = Math.floor((Date.now() - new Date(d).getTime()) / 86400000);
  return days <= 0 ? 'hoy' : days === 1 ? 'ayer' : `hace ${days} días`;
};
const isReadOnly = (s: Status) => !!s.read_only_since && new Date(s.read_only_since).getTime() <= Date.now();

// Grupos de la lista. Resumen abre Clientes con el grupo de la etapa que se tocó.
export type ClientFilter = 'all' | 'debt' | 'due' | 'trial' | 'expired' | 'pilot' | 'paid' | 'prepaid' | 'readonly' | 'demo';
const FILTERS: { key: ClientFilter; label: string; test: (s: Status) => boolean }[] = [
  { key: 'all', label: 'Todas', test: () => true },
  { key: 'debt', label: '🔴 Atrasados', test: (s) => s.state === 'overdue' || s.state === 'grace' },
  { key: 'due', label: '🟡 Por vencer', test: (s) => s.state === 'due_soon' || ((s.state === 'trial' || s.state === 'pilot') && (s.days ?? 99) <= 7) },
  { key: 'trial', label: '🧪 En prueba', test: (s) => s.state === 'trial' },
  { key: 'expired', label: '⌛ Prueba vencida', test: (s) => s.state === 'expired_trial' },
  { key: 'pilot', label: '🤝 Piloto', test: (s) => s.state === 'pilot' },
  { key: 'paid', label: '🟢 Pagando', test: (s) => s.state === 'current' || s.state === 'prepaid' || s.state === 'due_soon' },
  { key: 'prepaid', label: '⏩ Adelantados', test: (s) => s.state === 'prepaid' },
  { key: 'readonly', label: '🔒 Solo lectura', test: isReadOnly },
  { key: 'demo', label: '🎭 Demo', test: (s) => s.state === 'demo' },
];
type Sort = 'due' | 'debt' | 'name' | 'created' | 'active';

const inp = 'w-full rounded-lg border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-2.5 py-2 text-sm';
const box = 'rounded-xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900/70 p-4';
const btn = 'cursor-pointer rounded-lg border border-slate-300 dark:border-slate-700 px-3 py-1.5 text-xs font-bold text-slate-700 dark:text-slate-200 hover:border-slate-500 disabled:opacity-40';
const btnMain = 'cursor-pointer rounded-lg bg-blue-600 px-3 py-1.5 text-xs font-bold text-white hover:bg-blue-500 disabled:opacity-40';

function errText(e: unknown): string {
  const m = e instanceof Error ? e.message : String(e ?? '');
  if (m.startsWith('PLAN_TOO_SMALL')) {
    const [, what, used, max] = m.split(':');
    const name = what === 'users' ? 'usuarios' : what === 'branches' ? 'sucursales' : 'empresas';
    return `⚠️ El plan es chico para esta cuenta: tiene ${used} ${name} y el plan permite ${max}.`;
  }
  const map: Record<string, string> = {
    PAYMENT_AMOUNT_INVALID: '⚠️ Revisa el monto.', PAYMENT_MONTHS_INVALID: '⚠️ Los meses van de 1 a 24.',
    PAYMENT_CURRENCY_INVALID: '⚠️ La moneda va en 3 letras (USD, BOB…).', PAYMENT_METHOD_INVALID: '⚠️ Revisa el método de pago.',
    VOID_ONLY_LAST: '⚠️ Solo se puede anular el último pago válido.', VOID_REASON_REQUIRED: '⚠️ Escribe el motivo de la anulación.',
    VOID_NOT_ALLOWED: '⚠️ Este pago ya está anulado o no se puede anular.', VOID_GATEWAY: '⚠️ Los pagos con tarjeta se devuelven desde la pasarela.',
    TRIAL_DAYS_INVALID: '⚠️ Los días van de 1 a 60.', TRIAL_ALREADY_PAID: '⚠️ Esta cuenta ya pagó: no tiene prueba que extender.',
    TRIAL_DEMO: '⚠️ Las cuentas demo no tienen prueba.', NOTE_EMPTY: '⚠️ Escribe la nota.',
    PAYMENT_RATE_MISSING: '⚠️ No hay tipo de cambio para esa moneda: escribe el monto en USD.',
    VOID_ROUTES_IN_USE: '⚠️ No se puede anular: la cuenta usa más rutas de las que le quedarían. Primero desactiva las rutas que sobran.',
    PILOT_UNTIL_INVALID: '⚠️ Fin del piloto: desde mañana y hasta 2 años.', PILOT_DISCOUNT_INVALID: '⚠️ Descuento: 0 a 100 %.',
  };
  const key = Object.keys(map).find((k) => m.includes(k));
  return key ? map[key] : `⚠️ ${m || 'No se pudo guardar.'}`;
}

/** Frase del estado de la cuenta, igual en la lista y en la ficha */
export function stateText(s: Status): string {
  const d = s.days ?? 0;
  const ro = s.read_only_since ? ` · solo lectura desde ${fmtDate(s.read_only_since)}` : '';
  const purge = s.purge_on ? ` · se borra el ${fmtDate(s.purge_on)}${s.purge_auto ? '' : ' (borrado automático apagado)'}` : '';
  switch (s.state) {
    case 'current': return `Al día hasta ${fmtDate(s.until)}`;
    case 'prepaid': return `Adelantado hasta ${fmtDate(s.until)} (${s.months_ahead ?? 0} meses)`;
    case 'due_soon': return d <= 0 ? `Por vencer: vence hoy` : `Por vencer: vence en ${d} ${d === 1 ? 'día' : 'días'} (${fmtDate(s.until)})`;
    case 'overdue':
    case 'grace': return `Atrasado ${d} ${d === 1 ? 'día' : 'días'} · debe ${s.debt_local != null ? accountMoney(s.debt_local, s.currency) : accountMoney(Number(s.debt_usd ?? 0), 'USD')}${ro}${s.state === 'overdue' ? purge : ''}`;
    case 'expired_trial': return `Prueba vencida hace ${d} ${d === 1 ? 'día' : 'días'}${ro}${purge}`;
    case 'trial': return `En prueba hasta ${fmtDate(s.until)} (${d <= 0 ? 'vence hoy' : `${d} ${d === 1 ? 'día' : 'días'}`})`;
    case 'pilot': return `${pilotLabel(s.pilot_pct)} hasta ${fmtDate(s.until)} (${d <= 0 ? 'termina hoy' : `${d} ${d === 1 ? 'día' : 'días'}`})`
      + (s.next_charge ? ` · próximo cobro ${fmtDate(s.next_charge)}` : '');
    case 'demo': return 'Cuenta demo (no cuenta en ingresos)';
  }
}

function healthWhy(s: Status): string {
  if (s.health === 'none') return 'Demo';
  if (['overdue', 'grace', 'expired_trial'].includes(s.state)) return 'Rojo: tiene un pago vencido';
  if (s.health === 'red') return 'Rojo: 7 días o más sin actividad';
  if (s.health === 'yellow') return 'Amarillo: vence en 7 días o menos';
  return 'Verde: al día y con actividad';
}

const usageLine = (u: Usage) => [
  ['👥', u.users, u.max_users], ['📍', u.branches, u.max_branches], ['🏢', u.companies, u.max_companies], ['💾', Math.round(u.storage_mb), u.max_storage_mb],
] as const;

/** Piloto al 100 % es gratis; con menos, paga el precio original con su descuento */
const pilotLabel = (pct: number | null | undefined) => Number(pct ?? 100) >= 100 ? 'Piloto gratis' : `Piloto −${Number(pct)} %`;

function csvCell(v: unknown) {
  const s = v === null || v === undefined ? '' : String(v);
  return /[",;\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
}

/** Datos de la cuenta que se muestran antes de registrar un pago o activar un piloto, para no hacerlo en la cuenta equivocada */
export type PayTarget = {
  name: string; owner: Account['owner']; email: string | null; routes: number | null; currency: string; price_local: number; price_usd: number;
  /** Precio original de la cuenta en su moneda, sin descuentos */
  list_local: number;
};
export const payTargetOf = (a: Account): PayTarget => ({
  name: a.name, owner: a.owner, email: a.email, routes: a.routes?.contracted ?? null,
  currency: a.status.currency, price_local: Number(a.status.price_local), price_usd: Number(a.status.price_now), list_local: Number(a.list_price),
});
export async function loadPayTarget(orgId: string): Promise<PayTarget> {
  return payTargetOf((await rpc<Detail>('admin_account', { p_org: orgId })).account);
}
/** Cuenta, dueño, correo y rutas en una línea, para las confirmaciones */
export const targetLine = (t: PayTarget) => [
  t.name,
  t.owner ? `dueño ${t.owner.name ?? 'sin nombre'}${t.owner.email ? ` (${t.owner.email})` : ''}` : null,
  t.email && t.email !== t.owner?.email ? `correo de cobro ${t.email}` : null,
  t.routes != null ? `${t.routes} ${t.routes === 1 ? 'ruta' : 'rutas'}` : null,
].filter(Boolean).join(' · ');

/** Registrar un pago a mano en la moneda de la cuenta: meses, monto que pagó, método, referencia y nota.
 *  El monto en USD (lo que cuenta en ingresos) es opcional: si no se escribe, la base lo calcula al cambio del día.
 *  Antes de guardar muestra la cuenta, el dueño, las rutas y el monto esperado, y avisa si el monto no coincide. */
export function RegistrarPago({ orgId, target, onDone, onCancel }: {
  orgId: string; target?: PayTarget; onDone: (until: string) => void; onCancel: () => void;
}) {
  const [t, setT] = useState<PayTarget | null>(target ?? null);
  const [f, setF] = useState({ months: '1', method: 'qr', currency: target?.currency ?? 'BOB', paid: target ? String(target.price_local || '') : '', usd: '', ref: '', note: '' });
  const [paidEdited, setPaidEdited] = useState(false);
  const [step, setStep] = useState<'form' | 'confirm'>('form');
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState('');
  const load = useCallback(async () => {
    try {
      const x = await loadPayTarget(orgId);
      setT(x);
      setF((v) => ({ ...v, currency: x.currency, paid: String(x.price_local || '') }));
    } catch (e) { setMsg(errText(e)); }
  }, [orgId]);
  useLoadOnOpen(load, !target);

  const cur = f.currency.trim().toUpperCase() || 'USD';
  const months = parseInt(f.months || '1', 10) || 1;
  const expected = t ? Math.round(t.price_local * months * 100) / 100 : null;
  const paid = f.paid.trim() ? parseAmount(f.paid) : null;
  const usd = f.usd.trim() ? parseAmount(f.usd) : null;
  const mismatch = t != null && (cur !== t.currency || paid == null || Math.abs(paid - (expected ?? 0)) > 0.01);

  const setMonths = (v: string) => {
    const m = parseInt(v || '1', 10) || 1;
    setF((x) => ({ ...x, months: v, paid: !paidEdited && t && cur === t.currency ? String(Math.round(t.price_local * m * 100) / 100) : x.paid }));
  };
  const review = () => {
    setMsg('');
    if (!(months >= 1 && months <= 24)) { setMsg(errText('PAYMENT_MONTHS_INVALID')); return; }
    if (!(paid != null && paid > 0) && !(usd != null && usd > 0)) { setMsg(errText('PAYMENT_AMOUNT_INVALID')); return; }
    setStep('confirm');
  };
  const save = async () => {
    setBusy(true); setMsg('');
    try {
      const until = await rpc<string>('admin_record_payment', {
        p_org: orgId, p_amount: usd, p_months: months, p_ref: f.ref.trim() || null,
        p_method: f.method, p_currency: cur, p_amount_paid: paid, p_note: f.note.trim() || null,
      });
      onDone(until);
    } catch (e) { setMsg(errText(e)); setStep('form'); } finally { setBusy(false); }
  };
  const field = (k: keyof typeof f, label: string, mode: 'text' | 'decimal' | 'numeric' = 'text', onChange?: (v: string) => void, placeholder?: string) => (
    <label className="block text-[11px] font-semibold text-slate-500">{label}
      <input value={f[k]} inputMode={mode} placeholder={placeholder} onChange={(e) => (onChange ? onChange(e.target.value) : setF({ ...f, [k]: e.target.value }))} className={`${inp} mt-1`} />
    </label>
  );
  const row = (l: string, v: ReactNode) => <li className="flex justify-between gap-3"><span className="text-slate-500">{l}</span><b className="text-right">{v}</b></li>;

  if (step === 'confirm' && t) {
    return (
      <div className="space-y-2 rounded-lg border border-emerald-500/30 bg-emerald-500/5 p-3">
        <p className="text-xs font-bold">💵 Confirma el pago</p>
        <ul className="space-y-1 text-xs">
          {row('Cuenta', t.name)}
          {row('Dueño', t.owner ? `${t.owner.name ?? 'sin nombre'}${t.owner.email ? ` · ${t.owner.email}` : ''}` : '—')}
          {t.email && t.email !== t.owner?.email && row('Correo de cobro', t.email)}
          {t.routes != null && row('Rutas que cubre', t.routes)}
          {row('Meses', months)}
          {row('Monto pagado', paid != null ? accountMoney(paid, cur) : '—')}
          {row('En USD', usd != null ? accountMoney(usd, 'USD') : 'al cambio del día')}
          {row('Esperado', expected != null ? `${accountMoney(expected, t.currency)} (${months} × ${accountMoney(t.price_local, t.currency)})` : '—')}
          {row('Método', `${METHOD_LABEL[f.method] ?? f.method}${f.ref.trim() ? ` · Ref. ${f.ref.trim()}` : ''}`)}
        </ul>
        {mismatch && <p className="text-xs font-semibold text-amber-600 dark:text-amber-300">⚠️ El monto no coincide con lo esperado para esta cuenta. Revísalo antes de confirmar.</p>}
        {msg && <p className="text-xs font-semibold text-amber-600 dark:text-amber-300">{msg}</p>}
        <div className="flex gap-2">
          <button type="button" onClick={() => setStep('form')} className={btn}>Volver</button>
          <button type="button" disabled={busy} onClick={save} className={btnMain}>{busy ? 'Guardando…' : 'Confirmar pago'}</button>
        </div>
      </div>
    );
  }
  return (
    <div className="space-y-2 rounded-lg border border-emerald-500/30 bg-emerald-500/5 p-3">
      <p className="text-xs font-bold">💵 Registrar pago{t ? ` · ${targetLine(t)}` : ''}</p>
      {t && <p className="text-[11px] text-slate-500">Mensualidad de hoy: {accountMoney(t.price_local, t.currency)}{t.currency !== 'USD' ? ` (${accountMoney(t.price_usd, 'USD')})` : ''}</p>}
      <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
        {field('months', 'Meses que paga', 'numeric', setMonths)}
        {field('currency', 'Moneda en que pagó')}
        {field('paid', `Monto pagado en ${cur}`, 'decimal', (v) => { setPaidEdited(true); setF({ ...f, paid: v }); })}
        {field('usd', 'Monto en USD (opcional)', 'decimal', undefined, cur === 'USD' ? 'igual al monto' : 'al cambio del día')}
        <label className="block text-[11px] font-semibold text-slate-500">Método
          <select value={f.method} onChange={(e) => setF({ ...f, method: e.target.value })} className={`${inp} mt-1`}>
            {['qr', 'transfer', 'cash', 'card', 'other'].map((m) => <option key={m} value={m}>{METHOD_LABEL[m]}</option>)}
          </select>
        </label>
        {field('ref', 'Referencia (n.º de QR o transferencia)')}
        <div className="col-span-2">{field('note', 'Nota')}</div>
      </div>
      {msg && <p className="text-xs font-semibold text-amber-600 dark:text-amber-300">{msg}</p>}
      <div className="flex gap-2">
        <button type="button" onClick={onCancel} className={btn}>Cancelar</button>
        <button type="button" disabled={!t || (!f.paid.trim() && !f.usd.trim())} onClick={review} className={btnMain}>Revisar pago</button>
      </div>
    </div>
  );
}

/** Activar o cambiar el piloto de una cuenta: hasta qué fecha dura y su descuento de 0 a 100 % sobre el precio original.
 *  Al 100 % no paga hasta esa fecha; con menos paga cada mes el precio con descuento. Al terminar paga el precio original. */
function ActivarPiloto({ orgId, target, onDone, onCancel }: {
  orgId: string; target?: PayTarget; onDone: (m: string) => void; onCancel: () => void;
}) {
  const [t, setT] = useState<PayTarget | null>(target ?? null);
  const [until, setUntil] = useState(() => new Date(Date.now() + 60 * 86_400_000).toISOString().slice(0, 10));
  const [pct, setPct] = useState('100');
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState('');
  const load = useCallback(async () => {
    try { setT(await loadPayTarget(orgId)); } catch (e) { setMsg(errText(e)); }
  }, [orgId]);
  useLoadOnOpen(load, !target);
  const n = Math.min(100, Math.max(0, parseInt(pct || '0', 10) || 0));
  const during = t ? Math.round(t.list_local * (100 - n)) / 100 : 0;
  const save = async () => {
    if (!t) return;
    const what = n >= 100 ? 'gratis' : `con −${n} % (${accountMoney(during, t.currency)}/mes)`;
    if (!window.confirm(`¿Activar piloto ${what} hasta ${fmtDate(until)} en ${targetLine(t)}? Después paga ${accountMoney(t.list_local, t.currency)}/mes.`)) return;
    setBusy(true); setMsg('');
    try {
      const r = await rpc<{ next_charge: string | null }>('admin_set_pilot', { p_org: orgId, p_until: until, p_discount_pct: n });
      onDone(`✅ Piloto activado hasta ${fmtDate(until)}.${r?.next_charge ? ` Próximo cobro ${fmtDate(r.next_charge)}.` : ''}`);
    } catch (e) { setMsg(errText(e)); }
    setBusy(false);
  };
  return (
    <div className="space-y-2 rounded-lg border border-slate-200 dark:border-slate-800 p-3">
      <div className="flex flex-wrap items-end gap-2">
        <label className="block text-[11px] font-semibold text-slate-500">Piloto hasta
          <input type="date" value={until} onChange={(e) => setUntil(e.target.value)} className={`${inp} mt-1 w-40`} />
        </label>
        <label className="block text-[11px] font-semibold text-slate-500">Descuento % (0 a 100)
          <input value={pct} inputMode="numeric" onChange={(e) => setPct(e.target.value)} className={`${inp} mt-1 w-28`} />
        </label>
      </div>
      {t && <p className="text-xs text-slate-500">
        Precio original {accountMoney(t.list_local, t.currency)}/mes · durante el piloto {n >= 100 ? 'no paga' : `${accountMoney(during, t.currency)}/mes`} · después {accountMoney(t.list_local, t.currency)}/mes
      </p>}
      {msg && <p className="text-xs font-semibold text-amber-600 dark:text-amber-300">{msg}</p>}
      <div className="flex gap-2">
        <button type="button" onClick={onCancel} className={btn}>Cancelar</button>
        <button type="button" disabled={busy || !t || !until} onClick={save} className={btnMain}>Activar</button>
      </div>
    </div>
  );
}

/** Terminar el piloto antes de su fecha: desde hoy paga el precio original, salvo lo ya pagado */
async function terminarPiloto(orgId: string): Promise<boolean> {
  if (!window.confirm('¿Terminar el piloto de esta cuenta? Desde hoy paga el precio original, salvo lo que ya tenga pagado.')) return false;
  await rpc('admin_clear_pilot', { p_org: orgId });
  return true;
}

export function ClientesPanel({ initialFilter = 'all', initialOpen = null, onMail, onChanged }: {
  initialFilter?: ClientFilter; initialOpen?: string | null; onMail: (m: ReminderDraft) => void; onChanged: () => void;
}) {
  const { formatMoney } = useLanguage();
  const money = useCallback((n: number) => formatMoney(n), [formatMoney]);
  const [list, setList] = useState<Account[]>([]);
  const [loading, setLoading] = useState(false);
  const [msg, setMsg] = useState('');
  const [filter, setFilter] = useState<ClientFilter>(initialFilter);
  const [q, setQ] = useState('');
  const [plan, setPlan] = useState('');
  const [cat, setCat] = useState('');
  const [country, setCountry] = useState('');
  const [sort, setSort] = useState<Sort>('due');
  const [openId, setOpenId] = useState<string | null>(initialOpen);

  const load = useCallback(async () => {
    setLoading(true);
    try { setList((await rpc<Account[]>('admin_accounts')) ?? []); setMsg(''); }
    catch (e) { setMsg(errText(e)); } finally { setLoading(false); }
  }, []);
  useLoadOnOpen(load);

  const plans = useMemo(() => Array.from(new Map(list.map((a) => [a.plan_code, a.plan])).entries()), [list]);
  const cats = useMemo(() => Array.from(new Set(list.flatMap((a) => a.cats))).sort(), [list]);
  const countries = useMemo(() => Array.from(new Set(list.map((a) => a.country).filter((c): c is string => !!c))).sort(), [list]);

  const rows = useMemo(() => {
    const t = FILTERS.find((x) => x.key === filter)?.test ?? (() => true);
    const s = q.trim().toLowerCase();
    const r = list.filter((a) => t(a.status)
      && (!plan || a.plan_code === plan) && (!cat || a.cats.includes(cat)) && (!country || a.country === country)
      && (!s || a.name.toLowerCase().includes(s) || (a.email ?? '').toLowerCase().includes(s)));
    const dueKey = (a: Account) => (a.status.state === 'demo' ? '9999-12-31' : a.status.until ?? '9999-12-30');
    const by: Record<Sort, (x: Account, y: Account) => number> = {
      due: (x, y) => dueKey(x).localeCompare(dueKey(y)),
      debt: (x, y) => Number(y.status.debt_usd ?? 0) - Number(x.status.debt_usd ?? 0) || dueKey(x).localeCompare(dueKey(y)),
      name: (x, y) => x.name.localeCompare(y.name),
      created: (x, y) => y.created_at.localeCompare(x.created_at),
      active: (x, y) => (y.status.last_active ?? '').localeCompare(x.status.last_active ?? ''),
    };
    return [...r].sort(by[sort]);
  }, [list, filter, q, plan, cat, country, sort]);

  const exportCsv = () => {
    const head = ['Cuenta', 'Correo', 'País', 'Rubros', 'Plan', 'Estado', 'Detalle', 'Hasta', 'Días', 'Deuda USD', 'Mensualidad USD',
      'Último pago', 'Último pago USD', 'Método', 'Última actividad', 'Usuarios', 'Sucursales', 'Empresas', 'Almacenamiento MB'];
    const lines = rows.map((a) => [a.name, a.email, a.country, a.cats.map((c) => CAT_LABEL[c]?.replace(/^\S+\s/, '') ?? c).join(' / '), a.plan,
      STATE_INFO[a.status.state].label, stateText(a.status), a.status.until, a.status.days, a.status.debt_usd ?? '', a.status.price_now,
      a.last_payment?.at?.slice(0, 10) ?? '', a.last_payment?.amount_usd ?? '', a.last_payment ? METHOD_LABEL[a.last_payment.method] ?? a.last_payment.method : '',
      a.status.last_active?.slice(0, 10) ?? '', a.usage.users, a.usage.branches, a.usage.companies, a.usage.storage_mb].map(csvCell).join(','));
    const blob = new Blob([`﻿${[head.join(','), ...lines].join('\n')}`], { type: 'text/csv;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url; link.download = `clientes-veltrix-${new Date().toISOString().slice(0, 10)}.csv`; link.click();
    URL.revokeObjectURL(url);
  };

  if (openId) {
    return <Ficha orgId={openId} money={money} onMail={onMail}
      onBack={() => { setOpenId(null); load(); }}
      onChanged={() => { load(); onChanged(); }}
      onPurged={(m) => { setOpenId(null); setMsg(m); load(); onChanged(); }} />;
  }

  return (
    <section className="space-y-3">
      <div className="flex flex-wrap gap-2">
        {FILTERS.map((x) => {
          const n = list.filter((a) => x.test(a.status)).length;
          if (x.key !== 'all' && n === 0) return null;
          return (
            <button key={x.key} type="button" onClick={() => setFilter(x.key)}
              className={`cursor-pointer rounded-full border px-3 py-1.5 text-xs font-bold ${filter === x.key ? 'border-blue-500 bg-blue-500/10 text-blue-700 dark:text-blue-200' : 'border-slate-300 dark:border-slate-700 text-slate-600 dark:text-slate-300'}`}>
              {x.label} <span className="opacity-70">{n}</span>
            </button>
          );
        })}
      </div>
      <div className="grid grid-cols-2 gap-2 md:grid-cols-6">
        <input value={q} onChange={(e) => setQ(e.target.value)} placeholder="Buscar nombre o correo" className={`${inp} col-span-2`} />
        <select value={plan} onChange={(e) => setPlan(e.target.value)} className={inp}>
          <option value="">Todos los planes</option>
          {plans.map(([code, name]) => <option key={code} value={code}>{name}</option>)}
        </select>
        <select value={cat} onChange={(e) => setCat(e.target.value)} className={inp}>
          <option value="">Todos los rubros</option>
          {cats.map((c) => <option key={c} value={c}>{CAT_LABEL[c] ?? c}</option>)}
        </select>
        <select value={country} onChange={(e) => setCountry(e.target.value)} className={inp}>
          <option value="">Todos los países</option>
          {countries.map((c) => <option key={c} value={c}>{c}</option>)}
        </select>
        <select value={sort} onChange={(e) => setSort(e.target.value as Sort)} className={inp}>
          <option value="due">Ordenar: vencimiento</option>
          <option value="debt">Ordenar: deuda</option>
          <option value="active">Ordenar: última actividad</option>
          <option value="created">Ordenar: más nuevas</option>
          <option value="name">Ordenar: nombre</option>
        </select>
      </div>
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h2 className="text-sm font-bold">🏢 Cuentas ({rows.length})</h2>
        <div className="flex gap-2">
          <button type="button" onClick={load} className={btn}>{loading ? 'Cargando…' : 'Actualizar'}</button>
          <button type="button" onClick={exportCsv} disabled={rows.length === 0} className={btn}>Exportar CSV</button>
        </div>
      </div>
      {msg && <p className="text-xs font-semibold text-amber-600 dark:text-amber-300">{msg}</p>}
      {rows.length === 0 && <p className={`${box} text-xs text-slate-500`}>{loading ? 'Cargando…' : 'No hay cuentas con estos filtros.'}</p>}
      {rows.map((a) => (
        <button key={a.org_id} type="button" onClick={() => setOpenId(a.org_id)} className={`${box} block w-full cursor-pointer space-y-2 text-left hover:border-slate-400 dark:hover:border-slate-600`}>
          <div className="flex flex-col justify-between gap-2 md:flex-row">
            <div className="min-w-0 space-y-1">
              <div className="flex flex-wrap items-center gap-2">
                <span title={healthWhy(a.status)} className={`h-2.5 w-2.5 shrink-0 rounded-full ${HEALTH_DOT[a.status.health]}`} />
                <h3 className="font-bold">{a.name}</h3>
                <span className={`rounded-full border px-2.5 py-0.5 text-[11px] font-bold ${STATE_INFO[a.status.state].badge}`}>{STATE_INFO[a.status.state].label}</span>
                <span className="rounded-full border border-slate-300 dark:border-slate-700 px-2.5 py-0.5 text-[11px] font-bold text-slate-700 dark:text-slate-300">Plan {a.plan}</span>
                {a.pending_proofs > 0 && <span className="rounded-full border border-amber-500/30 bg-amber-500/10 px-2.5 py-0.5 text-[11px] font-bold text-amber-600 dark:text-amber-300">🧾 {a.pending_proofs} comprobante(s) por revisar</span>}
              </div>
              <p className="text-xs font-semibold text-slate-700 dark:text-slate-200">{stateText(a.status)}</p>
              <p className="truncate text-[11px] text-slate-500">
                {a.owner?.name ? `${a.owner.name} · ` : ''}{a.email ?? 'Sin correo'}{a.country ? ` · 📍 ${[a.city, a.country].filter(Boolean).join(', ')}` : ''}
                {a.cats.length > 0 ? ` · ${a.cats.map((c) => CAT_LABEL[c] ?? c).join(' · ')}` : ''}
              </p>
              <p className="text-[11px] text-slate-500">
                Último pago: {a.last_payment ? `${fmtDate(a.last_payment.at)} · ${money(Number(a.last_payment.amount_usd))}${a.last_payment.months ? ` · ${a.last_payment.months} mes(es)` : ''} · ${METHOD_LABEL[a.last_payment.method] ?? a.last_payment.method}` : 'nunca'}
                {' · '}Actividad: {ago(a.status.last_active)}
                {a.open_promise ? ` · Promesa de pago: ${fmtDate(a.open_promise.date)}${a.open_promise.amount ? ` (${money(Number(a.open_promise.amount))})` : ''}` : ''}
              </p>
            </div>
            <div className="shrink-0 space-y-1 text-right">
              <p className="text-[11px] text-slate-400">Mensualidad</p>
              <p className="text-lg font-bold text-emerald-500">{accountMoney(Number(a.status.price_local), a.status.currency)}</p>
              <p className="text-[11px] text-slate-500">
                {a.routes ? `🛣️ ${a.routes.used}/${a.routes.contracted}  ` : ''}{usageLine(a.usage).map(([i, n, max]) => `${i} ${n}${max != null ? `/${max}` : ''}`).join('  ')}
              </p>
            </div>
          </div>
        </button>
      ))}
    </section>
  );
}

const ACT_FIELD: Record<string, string> = {
  plan_id: 'Plan', subscription_status: 'Estado', next_billing_date: 'Pagado hasta', trial_ends_at: 'Prueba hasta', grace_ends_at: 'Solo lectura desde',
  is_pilot: 'Piloto', founder_discount_pct: 'Descuento de piloto %', founder_until: 'Piloto hasta', referral_credit_pct: 'Descuento por invitar %',
  billing_email: 'Correo de cobro', street_collectors: 'Rutas contratadas', status: 'Estado', done_at: 'Cumplida',
};
const SUB_STATUS: Record<string, string> = { active: 'Activa', past_due_grace: 'En gracia', suspended: 'Solo lectura', pending: 'Pendiente', approved: 'Aprobado', rejected: 'Rechazado' };
const actVal = (k: string, v: unknown) => {
  if (v === null || v === undefined || v === '') return '—';
  if (typeof v === 'boolean') return v ? 'sí' : 'no';
  if (k === 'plan_id') return 'otro plan';
  if (typeof v === 'string' && SUB_STATUS[v]) return SUB_STATUS[v];
  if (typeof v === 'string' && /^\d{4}-\d{2}-\d{2}/.test(v)) return fmtDate(v.length > 10 ? v : v.slice(0, 10));
  return String(v);
};
function activityText(a: Activity, money: (n: number) => string): string {
  const d = a.data ?? {};
  if (a.table === 'subscription_events' && a.action === 'INSERT') {
    const m = d.months ? ` · ${d.months} mes(es)` : '';
    const how = d.method ? ` · ${METHOD_LABEL[String(d.method)] ?? d.method}` : d.gateway ? ` · ${METHOD_LABEL[String(d.gateway)] ?? d.gateway}` : '';
    if (d.kind === 'extra_routes') return `🛣️ Cobro de ${String(d.routes ?? '')} ruta(s) extra: ${money(Number(d.amount_usd ?? 0))}${how}`;
    return `💵 Pago registrado: ${money(Number(d.amount_usd ?? 0))}${m}${how}`;
  }
  if (a.table === 'subscription_voids') return `↩️ Pago anulado: ${String(d.reason ?? '')}`;
  if (a.table === 'payment_proofs') return a.action === 'INSERT' ? '🧾 El cliente envió un comprobante' : `🧾 Comprobante ${actVal('status', (d.status as unknown[] | undefined)?.[1])?.toLowerCase()}`;
  if (a.table === 'platform_account_notes') return a.action === 'INSERT' ? `📝 Nota: ${String(d.body ?? '')}` : '✅ Promesa de pago marcada como cumplida';
  if (a.action === 'INSERT') return '🆕 Cuenta creada';
  if (a.action === 'reminder_sent') return `🔔 Recordatorio ${d.auto ? 'automático ' : ''}enviado: ${String(d.subject ?? '')}`;
  if (a.action === 'trial_plan_change') return `🏷️ El dueño cambió el plan a ${String(d.plan ?? '')}`;
  if (a.action === 'UPDATE') {
    return '⚙️ ' + Object.entries(d).map(([k, v]) => {
      const [o, n] = Array.isArray(v) ? v : [null, v];
      return k === 'plan_id' ? 'Plan cambiado' : `${ACT_FIELD[k] ?? k}: ${actVal(k, o)} → ${actVal(k, n)}`;
    }).join(' · ');
  }
  return `${a.table} · ${a.action}`;
}

/** Texto del recordatorio según el estado de la cuenta; el superadmin lo puede editar antes de enviarlo. */
export function reminder(a: Account): ReminderDraft {
  const s = a.status;
  const base = { name: a.name, org_id: a.org_id };
  const price = accountMoney(Number(s.price_local), s.currency);
  if (s.state === 'overdue' || s.state === 'grace') {
    return { ...base, title: `Tu suscripción de Veltrix está vencida`, body: `La suscripción de ${a.name} venció el ${fmtDate(s.until)}${s.read_only_since ? ` y la cuenta quedó en solo lectura desde el ${fmtDate(s.read_only_since)}` : ''}. La mensualidad es de ${price}.\n\nPuedes renovarla desde Mi plan. Si ya pagaste, sube el comprobante en Mi plan.` };
  }
  if (s.state === 'expired_trial') {
    return { ...base, title: `Tu prueba de Veltrix terminó`, body: `La prueba de ${a.name} terminó el ${fmtDate(s.until)} y la cuenta quedó en solo lectura. Tus datos siguen guardados.\n\nPara seguir usando Veltrix puedes elegir un plan desde Mi plan. La mensualidad de tu plan es de ${price}.` };
  }
  if (s.state === 'pilot') {
    const after = accountMoney(Number(a.list_price), a.currency);
    return { ...base, title: `Tu período piloto de Veltrix termina el ${fmtDate(s.until)}`, body: `El período piloto de ${a.name} termina el ${fmtDate(s.until)}. Desde esa fecha la mensualidad es de ${after}${s.next_charge ? `, y hasta entonces tu próximo pago es el ${fmtDate(s.next_charge)} por ${price}` : ''}.` };
  }
  if (s.state === 'trial') {
    return { ...base, title: `Tu prueba de Veltrix vence el ${fmtDate(s.until)}`, body: `La prueba de ${a.name} vence el ${fmtDate(s.until)}. Para seguir sin interrupciones puedes elegir tu plan desde Mi plan. La mensualidad de tu plan es de ${price}.` };
  }
  return { ...base, title: `Tu suscripción de Veltrix vence el ${fmtDate(s.until)}`, body: `La suscripción de ${a.name} está pagada hasta el ${fmtDate(s.until)}. La mensualidad es de ${price} y puedes renovarla desde Mi plan.` };
}

/** Ficha de una cuenta. El equipo de la plataforma ve solo las acciones de cobro que le dan sus permisos (access);
 *  piloto, prueba, plan y borrado quedan para el superadmin. */
export function Ficha({ orgId, money, onBack, onChanged, onPurged, onMail, access = FULL_ACCESS, backLabel = '← Clientes' }: {
  orgId: string; money: (n: number) => string; onBack: () => void; onChanged: () => void; onPurged: (m: string) => void; onMail: (m: ReminderDraft) => void;
  access?: BillingAccess; backLabel?: string;
}) {
  const [d, setD] = useState<Detail | null>(null);
  const [msg, setMsg] = useState('');
  const [busy, setBusy] = useState(false);
  const [form, setForm] = useState<'pay' | 'pilot' | 'trial' | 'plan' | null>(null);
  const [trialDays, setTrialDays] = useState('7');
  const [newPlan, setNewPlan] = useState('');
  const [note, setNote] = useState({ body: '', date: '', amount: '' });
  const [usd, setUsd] = useState<Record<string, string>>({});

  const load = useCallback(async () => {
    try { setD(await rpc<Detail>('admin_account', { p_org: orgId })); } catch (e) { setMsg(errText(e)); }
  }, [orgId]);
  useLoadOnOpen(load, true, orgId);

  const run = async (fn: () => Promise<string>) => {
    setBusy(true); setMsg('');
    try { const ok = await fn(); setMsg(ok); setForm(null); await load(); onChanged(); }
    catch (e) { setMsg(errText(e)); } finally { setBusy(false); }
  };

  if (!d) return <section className="space-y-3"><button type="button" onClick={onBack} className={btn}>{backLabel}</button><p className={`${box} text-xs text-slate-500`}>{msg || 'Cargando…'}</p></section>;
  const a = d.account;
  const s = a.status;

  const voidPay = (p: Payment) => {
    const reason = window.prompt(`Motivo para anular el pago de ${money(Number(p.amount_usd))} del ${fmtDate(p.at)}. La cuenta vuelve a como estaba antes de ese pago. No revierte el premio por invitar.`);
    if (!reason?.trim()) return;
    run(async () => {
      const r = await rpc<{ next_billing_date: string }>('admin_void_payment', { p_event: p.id, p_reason: reason });
      return `✅ Pago anulado. Pagado hasta: ${fmtDate(r.next_billing_date)}.`;
    });
  };
  const decide = (p: Proof, approve: boolean) => {
    const typed = (usd[p.id] ?? '').trim();
    const amount = typed ? parseAmount(typed) : null;
    if (approve && amount != null && !(amount > 0)) { setMsg('⚠️ Revisa el monto en USD.'); return; }
    if (approve && !window.confirm(`¿Aprobar el comprobante de ${accountMoney(Number(p.amount), p.currency)} (${p.months} mes(es)) en ${targetLine(payTargetOf(a))}?`)) return;
    const reason = approve ? '' : window.prompt('Motivo del rechazo (lo verá el cliente)');
    if (!approve && reason === null) return;
    run(async () => {
      const r = await rpc<{ until: string | null }>('admin_decide_payment_proof', { p_id: p.id, p_approve: approve, p_amount_usd: approve ? amount : null, p_note: reason ?? '' });
      return approve ? `✅ Comprobante aprobado. Pagado hasta ${fmtDate(r.until)}.` : '✅ Comprobante rechazado.';
    });
  };
  const viewProof = async (path: string) => {
    const { data } = await supabase.storage.from('billing-proofs').createSignedUrl(path, 300);
    if (data?.signedUrl) window.open(data.signedUrl, '_blank', 'noopener');
  };

  const canTrial = access.admin && !s.ever_paid && s.state !== 'demo';
  const h3 = 'mb-2 text-sm font-bold';
  const cell = 'py-1.5 pr-3 align-top';

  return (
    <section className="space-y-3">
      <button type="button" onClick={onBack} className={btn}>{backLabel}</button>

      <div className={`${box} space-y-2`}>
        <div className="flex flex-wrap items-center gap-2">
          <span title={healthWhy(s)} className={`h-3 w-3 rounded-full ${HEALTH_DOT[s.health]}`} />
          <h2 className="text-lg font-bold">{a.name}</h2>
          <span className={`rounded-full border px-2.5 py-0.5 text-[11px] font-bold ${STATE_INFO[s.state].badge}`}>{STATE_INFO[s.state].label}</span>
          <span className="rounded-full border border-slate-300 dark:border-slate-700 px-2.5 py-0.5 text-[11px] font-bold text-slate-700 dark:text-slate-300">Plan {a.plan}</span>
        </div>
        <p className="text-sm font-semibold">{stateText(s)}</p>
        <p className="text-xs text-slate-500">
          {a.email ?? 'Sin correo'}{a.country ? ` · 📍 ${[a.city, a.country].filter(Boolean).join(', ')}` : ''} · Registrada {fmtDate(a.created_at)}
          {' · '}Última actividad: {ago(s.last_active)}{s.last_login ? ` (último ingreso ${fmtDate(s.last_login)})` : ''}
        </p>
        <p className="text-xs text-slate-500">{healthWhy(s)}</p>
        {a.owner && <p className="text-xs">Dueño: <b>{a.owner.name ?? 'sin nombre'}</b>{a.owner.email ? ` · ${a.owner.email}` : ''}</p>}
        {a.routes && (
          <p className="text-xs">🛣️ {['current', 'prepaid', 'due_soon', 'pilot'].includes(s.state) && s.until
            ? `Cubre ${a.routes.contracted} ${a.routes.contracted === 1 ? 'ruta' : 'rutas'} hasta ${fmtDate(s.until)}`
            : `${a.routes.contracted} ${a.routes.contracted === 1 ? 'ruta contratada' : 'rutas contratadas'}`} · {a.routes.used} en uso</p>
        )}
        {d.owner_accounts.length > 0 && (
          <p className="text-xs text-amber-600 dark:text-amber-300">Mismo dueño: {d.owner_accounts.map((x) => `${x.name} (${STATE_INFO[x.state]?.label ?? x.state})`).join(' · ')}</p>
        )}

        <div className="flex flex-wrap gap-2 border-t border-slate-200 dark:border-slate-800 pt-3">
          {access.pay && <button type="button" onClick={() => setForm(form === 'pay' ? null : 'pay')} className={btn}>💵 Registrar pago</button>}
          {canTrial && <button type="button" onClick={() => setForm(form === 'trial' ? null : 'trial')} className={btn}>⏳ Extender prueba</button>}
          {access.admin && s.state !== 'demo' && <button type="button" onClick={() => setForm(form === 'pilot' ? null : 'pilot')} className={btn}>🤝 Activar piloto</button>}
          {access.admin && a.is_pilot && <button type="button" disabled={busy} className={btn}
            onClick={() => run(async () => (await terminarPiloto(a.org_id)) ? '✅ Piloto terminado.' : '')}>Terminar piloto</button>}
          {access.admin && <button type="button" onClick={() => { setNewPlan(a.plan_code); setForm(form === 'plan' ? null : 'plan'); }} className={btn}>🏷️ Cambiar plan</button>}
          {access.remind && a.owner && <button type="button" onClick={() => onMail(reminder(a))} className={btn}>🔔 Enviar recordatorio</button>}
        </div>

        {form === 'pay' && <RegistrarPago orgId={a.org_id} target={payTargetOf(a)} onCancel={() => setForm(null)}
          onDone={(until) => { setForm(null); setMsg(`✅ Pago registrado. Pagado hasta ${fmtDate(until)}.`); load(); onChanged(); }} />}
        {form === 'trial' && (
          <div className="flex flex-wrap items-end gap-2 rounded-lg border border-slate-200 dark:border-slate-800 p-3">
            <label className="block text-[11px] font-semibold text-slate-500">Días más de prueba (1 a 60)
              <input value={trialDays} inputMode="numeric" onChange={(e) => setTrialDays(e.target.value)} className={`${inp} mt-1 w-28`} />
            </label>
            <button type="button" disabled={busy} className={btnMain}
              onClick={() => run(async () => { const until = await rpc<string>('admin_extend_trial', { p_org: a.org_id, p_days: parseInt(trialDays, 10) }); return `✅ Prueba extendida hasta ${fmtDate(until)}.`; })}>Extender</button>
          </div>
        )}
        {form === 'pilot' && <ActivarPiloto orgId={a.org_id} target={payTargetOf(a)} onCancel={() => setForm(null)}
          onDone={(m) => { setForm(null); setMsg(m); load(); onChanged(); }} />}
        {form === 'plan' && (
          <div className="flex flex-wrap items-end gap-2 rounded-lg border border-slate-200 dark:border-slate-800 p-3">
            <label className="block text-[11px] font-semibold text-slate-500">Plan nuevo
              <select value={newPlan} onChange={(e) => setNewPlan(e.target.value)} className={`${inp} mt-1`}>
                {d.plans.map((p) => <option key={p.code} value={p.code}>{p.name} · {money(Number(p.price_usd))} · {p.max_users} usuarios · {p.max_branches} sucursales · {p.max_companies} empresas</option>)}
              </select>
            </label>
            <button type="button" disabled={busy || newPlan === a.plan_code} className={btnMain}
              onClick={() => run(async () => { const price = await rpc<number>('admin_change_plan', { p_org: a.org_id, p_plan: newPlan }); return `✅ Plan cambiado. Mensualidad: ${money(Number(price))}.`; })}>Cambiar</button>
          </div>
        )}
        {msg && <p className="text-xs font-semibold text-blue-900 dark:text-slate-200">{msg}</p>}
      </div>

      <div className="grid gap-3 desk:grid-cols-2">
        <div className={box}>
          <h3 className={h3}>💵 Pagos ({d.payments.length})</h3>
          {d.payments.length === 0 ? <p className="text-xs text-slate-500">Todavía no hay pagos.</p> : (
            <div className="overflow-x-auto">
              <table className="w-full text-xs">
                <thead><tr className="text-left text-[11px] text-slate-400"><th className={cell}>Fecha</th><th className={cell}>Monto</th><th className={cell}>Cubre</th><th className={cell}>Método</th><th className={cell}>Registró</th><th className={cell} /></tr></thead>
                <tbody>
                  {d.payments.map((p) => (
                    <tr key={p.id} className={`border-t border-slate-200 dark:border-slate-800 ${p.void ? 'opacity-60' : ''}`}>
                      <td className={cell}>{fmtDate(p.at)}</td>
                      <td className={cell}>
                        <span className={p.void ? 'line-through' : 'font-bold'}>{money(Number(p.amount_usd))}</span>
                        {p.amount_paid != null && p.currency && p.currency !== 'USD' && <span className="block text-slate-500">{Number(p.amount_paid).toLocaleString('es-BO')} {p.currency}</span>}
                        {p.status !== 'paid' && <span className="block text-amber-500">{p.status}</span>}
                      </td>
                      <td className={cell}>{p.kind === 'extra_routes' ? `${p.routes ?? ''} ruta(s) extra` : [p.months ? `${p.months} mes(es)` : '', p.routes ? `${p.routes} ruta(s)` : ''].filter(Boolean).join(' · ')}<span className="block text-slate-500">{fmtDate(p.period_start)} a {fmtDate(p.period_end)}</span></td>
                      <td className={cell}>{METHOD_LABEL[p.method ?? p.gateway] ?? p.method ?? p.gateway}{p.ref && !/^[0-9a-f-]{36}$/.test(p.ref) && <span className="block text-slate-500">Ref. {p.ref.replace(/^transfer:.*/, 'comprobante')}</span>}</td>
                      <td className={cell}>{p.recorded_by ?? '—'}{p.note && <span className="block text-slate-500">{p.note}</span>}</td>
                      <td className={cell}>
                        {p.status === 'paid' && <SubscriptionReceiptButtons eventId={p.id} />}
                        {p.void ? <span className="block text-red-500">Anulado {fmtDate(p.void.at)}{p.void.by ? ` por ${p.void.by}` : ''}: {p.void.reason}</span>
                           : access.void && p.can_void && <button type="button" disabled={busy} onClick={() => voidPay(p)} className="block cursor-pointer text-xs font-semibold text-red-500 hover:underline">Anular</button>}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </div>

        <div className={box}>
          <h3 className={h3}>🧾 Comprobantes ({d.proofs.length})</h3>
          {d.proofs.length === 0 ? <p className="text-xs text-slate-500">El cliente no envió comprobantes.</p> : (
            <ul className="space-y-2 text-xs">
              {d.proofs.map((p) => (
                <li key={p.id} className="space-y-1 rounded-lg border border-slate-200 dark:border-slate-800 p-2">
                  <div className="flex flex-wrap items-center justify-between gap-2">
                    <span><b>{Number(p.amount).toLocaleString('es-BO')} {p.currency}</b> · {p.months} mes(es) · {METHOD_LABEL[p.method] ?? p.method} · {fmtDate(p.at)}</span>
                    <span className="font-bold">{SUB_STATUS[p.status]}</span>
                  </div>
                  {p.reference && <p className="text-slate-500">Ref. {p.reference}</p>}
                  {p.status !== 'pending' && <p className="text-slate-500">{p.decided_by ? `${p.decided_by} · ` : ''}{fmtDate(p.decided_at)}{p.note ? ` · ${p.note}` : ''}</p>}
                  <div className="flex flex-wrap items-center gap-2">
                    <button type="button" onClick={() => viewProof(p.path)} className="cursor-pointer font-semibold text-sky-600 dark:text-sky-300 hover:underline">Ver archivo</button>
                    {access.proofs && p.status === 'pending' && (
                      <>
                        <input value={usd[p.id] ?? ''} inputMode="decimal" placeholder="USD (opcional)" title="Si lo dejas vacío, se calcula al cambio del día" onChange={(e) => setUsd({ ...usd, [p.id]: e.target.value })} className={`${inp} w-28 py-1`} />
                        <button type="button" disabled={busy} onClick={() => decide(p, true)} className={btnMain}>Aprobar</button>
                        <button type="button" disabled={busy} onClick={() => decide(p, false)} className={btn}>Rechazar</button>
                      </>
                    )}
                  </div>
                </li>
              ))}
            </ul>
          )}
        </div>

        <div className={box}>
          <h3 className={h3}>🏷️ Plan y límites</h3>
          <ul className="space-y-1 text-xs">
            <li className="flex justify-between"><span>Precio del plan {a.plan}{a.routes ? ` (${a.routes.contracted} ${a.routes.contracted === 1 ? 'ruta' : 'rutas'})` : ''}</span><b>{accountMoney(Number(d.price.list), d.price.currency)}</b></li>
            {d.price.route_price != null && <li className="flex justify-between text-slate-500"><span>Cada ruta adicional</span><span>{accountMoney(Number(d.price.route_price), d.price.currency)}</span></li>}
            {Number(d.price.addons) > 0 && <li className="flex justify-between"><span>Adicionales</span><b>{accountMoney(Number(d.price.addons), d.price.currency)}</b></li>}
            {Number(d.price.founder_pct) > 0 && <li className="flex justify-between"><span>Descuento de piloto hasta {fmtDate(a.founder_until)}</span><b>−{d.price.founder_pct}%</b></li>}
            {Number(d.price.referral_pct) > 0 && <li className="flex justify-between"><span>Descuento por invitar (próximo pago)</span><b>−{d.price.referral_pct}%</b></li>}
            <li className="flex justify-between border-t border-slate-200 dark:border-slate-800 pt-1"><span>Mensualidad hoy</span><b className="text-emerald-500">{accountMoney(Number(d.price.now), d.price.currency)}</b></li>
            {d.price.currency !== 'USD' && <li className="flex justify-between text-slate-500"><span>En USD al cambio de {Number(d.price.rate)}</span><span>{accountMoney(Number(d.price.now_usd), 'USD')}</span></li>}
          </ul>
          <div className="mt-3 grid grid-cols-2 gap-2 text-center sm:grid-cols-4">
            {([['👥 Usuarios', a.usage.users, a.usage.max_users], ['📍 Sucursales', a.usage.branches, a.usage.max_branches],
              ['🏢 Empresas', a.usage.companies, a.usage.max_companies], ['💾 MB', Math.round(a.usage.storage_mb), a.usage.max_storage_mb]] as const).map(([l, n, max]) => (
              <div key={l} className="rounded-lg border border-slate-200 dark:border-slate-800 px-2 py-2">
                <p className="text-[10px] font-semibold text-slate-400">{l}</p>
                <p className={`text-base font-extrabold ${max != null && n >= max ? 'text-amber-500' : ''}`}>{n}<span className="text-xs font-semibold text-slate-500">{max != null ? ` / ${max}` : ''}</span></p>
              </div>
            ))}
          </div>
        </div>

        {access.admin && <div className={box}>
          <h3 className={h3}>🏢 Empresas y equipo</h3>
          <ul className="space-y-1 text-xs">
            {d.companies.map((c) => (
              <li key={c.name} className="flex justify-between gap-2"><span><b>{c.name}</b> <span className="text-slate-500">{c.cats.map((x) => CAT_LABEL[x] ?? x).join(' · ')}</span></span><span className="text-slate-500">{c.branches} suc.</span></li>
            ))}
          </ul>
          {d.modules.length > 0 && (
            <p className="mt-2 text-xs text-slate-500">Módulos: {d.modules.map((m) => MOD_LABEL[m] ?? m).join(' · ')}</p>
          )}
          <ul className="mt-3 space-y-1 border-t border-slate-200 dark:border-slate-800 pt-2 text-xs">
            {d.team.map((t, i) => (
              <li key={`${t.name}-${i}`} className={`flex justify-between gap-2 ${t.active ? '' : 'opacity-50'}`}>
                <span>{t.name} <span className="text-slate-500">· {t.role.split(', ').map((r) => ROLE_LABEL[r] ?? r).join(', ')}</span></span>
                <span className="text-slate-500">{t.last_login ? `ingresó ${fmtDate(t.last_login)}` : 'nunca ingresó'}</span>
              </li>
            ))}
          </ul>
        </div>}

        <MotivoBajaFicha orgId={a.org_id} canEdit={access.churn} />

        <div className={box}>
          <h3 className={h3}>📝 Notas y promesas de pago</h3>
          {access.notes && <div className="space-y-2">
            <textarea rows={2} value={note.body} maxLength={2000} onChange={(e) => setNote({ ...note, body: e.target.value })} placeholder="Nota interna (solo la ve el equipo de Veltrix)" className={inp} />
            <div className="flex flex-wrap items-end gap-2">
              <label className="block text-[11px] font-semibold text-slate-500">Promesa de pago (fecha)
                <input type="date" value={note.date} onChange={(e) => setNote({ ...note, date: e.target.value })} className={`${inp} mt-1`} />
              </label>
              <label className="block text-[11px] font-semibold text-slate-500">Monto USD
                <input value={note.amount} inputMode="decimal" onChange={(e) => setNote({ ...note, amount: e.target.value })} className={`${inp} mt-1 w-28`} />
              </label>
              <button type="button" disabled={busy || !note.body.trim()} className={btnMain}
                onClick={() => run(async () => {
                  await rpc('admin_account_note_add', { p_org: a.org_id, p_body: note.body, p_promise_date: note.date || null, p_promise_amount: note.amount.trim() ? parseAmount(note.amount) : null });
                  setNote({ body: '', date: '', amount: '' });
                  return '✅ Nota guardada.';
                })}>Guardar nota</button>
            </div>
          </div>}
          <ul className="mt-3 space-y-2 text-xs">
            {d.notes.map((n) => (
              <li key={n.id} className={`rounded-lg border border-slate-200 dark:border-slate-800 p-2 ${n.done_at ? 'opacity-60' : ''}`}>
                <p className="whitespace-pre-wrap">{n.body}</p>
                <p className="mt-1 text-slate-500">
                  {fmtDate(n.at)}{n.by ? ` · ${n.by}` : ''}
                  {n.promise_date && ` · Promete pagar el ${fmtDate(n.promise_date)}${n.promise_amount ? ` (${money(Number(n.promise_amount))})` : ''}`}
                  {n.done_at && ` · Cumplida ${fmtDate(n.done_at)}`}
                </p>
                {access.notes && !n.done_at && n.promise_date && (
                  <button type="button" disabled={busy} onClick={() => run(async () => { await rpc('admin_account_note_done', { p_id: n.id }); return '✅ Promesa marcada como cumplida.'; })}
                    className="mt-1 cursor-pointer font-semibold text-emerald-600 dark:text-emerald-300 hover:underline">Marcar cumplida</button>
                )}
              </li>
            ))}
          </ul>
        </div>

        <div className={box}>
          <h3 className={h3}>🕘 Historial de la cuenta</h3>
          {d.activity.length === 0 ? <p className="text-xs text-slate-500">Sin movimientos.</p> : (
            <ul className="max-h-96 space-y-1.5 overflow-y-auto text-xs">
              {d.activity.map((x, i) => (
                <li key={`${x.at}-${i}`} className="flex gap-2">
                  <span className="shrink-0 text-slate-500">{new Date(x.at).toLocaleString('es-BO', { dateStyle: 'short', timeStyle: 'short' })}</span>
                  <span>{activityText(x, money)}{x.by ? <span className="text-slate-500"> · {x.by}</span> : ''}</span>
                </li>
              ))}
            </ul>
          )}
        </div>
      </div>

      {access.admin && <div className="flex justify-end"><PurgeOrg orgId={a.org_id} name={a.name} onDone={onPurged} /></div>}
    </section>
  );
}
