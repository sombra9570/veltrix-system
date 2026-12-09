'use client';
import { useEffect, useMemo, useState, useEffectEvent } from 'react';
import { rpc } from '../../../lib/supabase';
import { ui } from '../../site-header';
import { useT } from '../../i18n';
import type { DictKey } from '../../i18n/es';
import { parseAmount } from '../_nucleo/datos/format';
import { isNetworkError } from '../_nucleo/datos/offline-sales';
import type { LoanOp } from './credit-ops';
import { useAlCambiar } from '../../../lib/hooks';

/* ------------------------------------------------------------------
 * Préstamo en calle: el cobrador elige (o registra) al cliente, el monto, las cuotas y la frecuencia.
 * El interés es un % fijo sobre el capital que fija el administrador; solo quien tiene permiso lo cambia.
 * Si algo pasa las reglas, el préstamo queda pendiente de aprobación y el dinero no se entrega aún.
 * ------------------------------------------------------------------ */
export type LoanPolicy = {
  interest_default: number; interest_min: number; interest_max: number; max_installments: number;
  late_daily: number; late_weekly: number; late_biweekly: number; late_monthly: number;
};
export type RouteCustomer = { id: string; name: string; phone: string | null; address: string | null; balance: number; rating: string };
const FREQS: [number, string][] = [[1, 'daily'], [7, 'weekly'], [15, 'biweekly'], [30, 'monthly']];

export const RATING_DOT: Record<string, string> = {
  green: 'bg-emerald-500', yellow: 'bg-yellow-400', orange: 'bg-orange-500', red: 'bg-red-600', new: 'bg-slate-400',
};

/** Misma fecha del mes siguiente (si no existe ese día, el último del mes) */
const addMonth = (iso: string) => { const [y, m, d] = iso.split('-').map(Number); const last = new Date(Date.UTC(y, m + 1, 0)).getUTCDate(); return new Date(Date.UTC(y, m, Math.min(d, last), 12)).toISOString().slice(0, 10); };
const addDays = (iso: string, n: number) => { const d = new Date(iso + 'T12:00:00Z'); d.setUTCDate(d.getUTCDate() + n); return d.toISOString().slice(0, 10); };

/** Primer vencimiento sugerido: mensual de una sola cuota → al mes; si no, `every` días después del préstamo */
const firstDue = (every: number, loanDate: string, count: string) =>
  (every === 30 && parseInt(count, 10) === 1 ? addMonth(loanDate) : addDays(loanDate, every));

export function LoanForm({ routeId, today, policy, canInterest, canCustomers, fmt, onDone, online, localCustomers, fund, maxLoan, onQueue, fixedCustomer, createFn = 'create_street_loan_v2', canBackdate = false }: {
  routeId: string; today: string; policy: LoanPolicy; canInterest: boolean; canCustomers: boolean;
  fmt: (n: number) => string; onDone: (text: string, ok: boolean, customerId?: string) => void;
  online: boolean; localCustomers: RouteCustomer[]; fund: number | null; maxLoan: number; onQueue: (op: LoanOp) => void;
  fixedCustomer?: { id: string; name: string }; createFn?: string;
  /** Permiso de la ruta: poner la fecha del préstamo distinta a hoy (rutas que ya existían en cuaderno u otro sistema) */
  canBackdate?: boolean;
}) {
  const { t, lang } = useT();
  const [customers, setCustomers] = useState<RouteCustomer[]>(localCustomers);
  const [q, setQ] = useState('');
  const [cid, setCid] = useState(fixedCustomer?.id ?? '');
  const [newC, setNewC] = useState<{ name: string; phone: string; address: string; doc: string } | null>(null);
  const [amount, setAmount] = useState('');
  const [interest, setInterest] = useState(String(policy.interest_default));
  const COUNT_BY_EVERY: Record<number, string> = { 1: '24', 7: '4', 15: '2', 30: '1' };
  const [count, setCount] = useState('24');
  const [every, setEvery] = useState(1);
  const [loanDate, setLoanDate] = useState(today);
  const [first, setFirst] = useState(() => firstDue(every, loanDate, count));
  const [notes, setNotes] = useState('');
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');

  // Clientes de la ruta: con señal, los del servidor (de nuevo al volver la señal); si falla, los guardados en el teléfono
  const saved = useEffectEvent(() => localCustomers);
  useEffect(() => {
    if (!navigator.onLine) return;
    rpc<RouteCustomer[]>('route_customers', { p_route: routeId }).then((x) => setCustomers(x ?? [])).catch(() => setCustomers(saved()));
  }, [routeId, online]);
  // Primer vencimiento sugerido: al cambiar frecuencia, fecha o cuotas vuelve a la sugerencia (se puede elegir otro día)
  useAlCambiar([every, loanDate, count], () => setFirst(firstDue(every, loanDate, count)));

  const p = parseAmount(amount);
  const i = canInterest ? parseAmount(interest) : Number(policy.interest_default);
  const n = parseInt(count, 10);
  const valid = !Number.isNaN(p) && p > 0 && !Number.isNaN(i) && i >= 0 && n >= 1 && n <= 120 && first >= loanDate && loanDate <= today
    && (cid || (newC && newC.name.trim()));
  const total = valid ? Math.round(p * (1 + i / 100) * 100) / 100 : 0;
  const each = valid ? Math.trunc((total / n) * 100) / 100 : 0;
  const last = valid ? addDays(first, every * (n - 1)) : '';
  const warn: string[] = [];
  if (valid && (i < Number(policy.interest_min) || i > Number(policy.interest_max))) warn.push(t('loan.r.interest'));
  if (valid && n > Number(policy.max_installments)) warn.push(t('loan.r.installments'));

  const list = useMemo(() => {
    const s = q.trim().toLowerCase();
    return (s ? customers.filter((c) => c.name.toLowerCase().includes(s) || (c.phone ?? '').includes(s)) : customers).slice(0, 30);
  }, [customers, q]);

  // Sin señal: se guarda en el teléfono y se envía al volver. Se valida antes con lo último que se vio de la ruta.
  const queueIt = (opId: string) => {
    if (maxLoan > 0 && p > maxLoan) { setErr(t('loan.e.maxAmount')); return; }
    if (fund !== null && p > fund + 0.004) { setErr(t('loan.e.fundLocal')); return; }
    onQueue({ kind: 'loan', id: opId, at: new Date().toISOString(), route: routeId, customer: cid, principal: p, interest: canInterest ? i : null,
      count: n, every, first, loanDate: loanDate === today ? null : loanDate, notes: notes || null, total });
    onDone(t('loan.queued', { amount: fmt(p) }), true);
  };

  const submit = async () => {
    setBusy(true); setErr('');
    const opId = crypto.randomUUID();
    if ((!online || !navigator.onLine) && cid && !newC) { queueIt(opId); setBusy(false); return; }
    try {
      let customer = cid;
      if (!customer && newC) {
        customer = await rpc<string>('collector_save_customer', {
          p_route: routeId, p_name: newC.name, p_phone: newC.phone || null, p_address: newC.address || null, p_tax_id: newC.doc || null,
        });
      }
      const r = await rpc<{ approval: string; reasons: string[] }>(createFn, {
        p_route: routeId, p_customer: customer, p_principal: p, p_interest: canInterest ? i : null,
        p_count: n, p_every_days: every, p_first_due: first, p_notes: notes || null, p_offline_uuid: opId,
        // Fecha distinta de hoy: solo el cobrador con el permiso de cargar rutas existentes (el supervisor presta con fecha de hoy)
        ...(loanDate !== today && { p_loan_date: loanDate }),
      });
      onDone(r.approval === 'pending_supervisor'
        ? t('loan.pending', { reasons: r.reasons.map((x) => t(`loan.r.${x}` as DictKey)).join(', ') })
        : t('loan.created', { amount: fmt(p) }), true, customer ?? undefined);
    } catch (e) {
      const m = (e as Error).message;
      // Se cortó la señal justo al enviar: se guarda con el mismo identificador (si ya había llegado, el servidor no lo repite)
      if (cid && !newC && isNetworkError(m)) { queueIt(opId); return; }
      setErr(m.includes('REPORT_ALREADY_SENT') ? t('rep.sent') : m.includes('LOAN_BACKDATE_LOCKED') ? t('loan.e.backdate') : m.includes('LOAN_INTEREST_LOCKED') ? t('loan.e.interest') : m.includes('LOAN_NO_PERMISSION') ? t('loan.e.perm')
        : m.includes('LOAN_MAX_CUSTOMERS') ? t('loan.e.maxCustomers') : m.includes('LOAN_OTHER_ROUTE') ? t('loan.e.otherRoute')
        : m.includes('LOAN_CUSTOMER_CAP') ? t('loan.e.customerCap') : m.includes('LOAN_ROUTE_MAX_AMOUNT') ? t('loan.e.maxAmount') : m.includes('LOAN_ROUTE_MAX_CARDS') ? t('loan.e.maxCards')
        : m.includes('ROUTE_LOCKED') ? t('sp.locked') : m.includes('LOAN_NEEDS_PHOTO') ? t('loan.e.photo') : m.includes('LOAN_NEEDS_ID') ? t('loan.e.id')
        : /fetch|network|Failed/i.test(m) ? t('loan.e.offline') : m);
    } finally { setBusy(false); }
  };

  return (
    <div className="space-y-4">
      <h2 className="text-lg font-bold">💸 {t('loan.title')}</h2>

      {/* Cliente */}
      {fixedCustomer ? (
        <div className="space-y-1 rounded-xl border border-blue-200 bg-blue-50 p-3 dark:border-blue-500/30 dark:bg-blue-500/10">
          <p className={`text-xs ${ui.muted}`}>{t('loan.customer')}</p>
          <p className="font-bold">{fixedCustomer.name}</p>
        </div>
      ) : !newC ? (
        <div className="space-y-2">
          <label className={ui.label}>{t('loan.customer')}</label>
          <input value={q} onChange={(e) => setQ(e.target.value)} placeholder={t('loan.search')} className={ui.input} />
          <ul className="max-h-48 space-y-1 overflow-y-auto">
            {list.map((c) => (
              <li key={c.id}>
                <button type="button" onClick={() => setCid(c.id)}
                  className={`flex w-full items-center gap-2 rounded-xl border px-3 py-2 text-left text-sm cursor-pointer ${cid === c.id ? 'border-blue-500 bg-blue-50 dark:bg-blue-500/10' : 'border-slate-200 dark:border-slate-800'}`}>
                  <span className={`h-2.5 w-2.5 shrink-0 rounded-full ${RATING_DOT[c.rating] ?? RATING_DOT.new}`} title={t(`rating.${c.rating}` as DictKey)} />
                  <span className="min-w-0 flex-1 truncate font-semibold">{c.name}</span>
                  {Number(c.balance) > 0 && <span className={`text-xs ${ui.muted}`}>{fmt(c.balance)}</span>}
                </button>
              </li>
            ))}
            {list.length === 0 && <li className={`text-xs ${ui.muted}`}>{t('loan.noCustomers')}</li>}
          </ul>
          {canCustomers && online && <button type="button" onClick={() => { setCid(''); setNewC({ name: '', phone: '', address: '', doc: '' }); }} className={`${ui.btnGhost} w-full text-sm`}>➕ {t('loan.newCustomer')}</button>}
        </div>
      ) : (
        <div className="space-y-2 rounded-xl border border-blue-200 p-3 dark:border-blue-500/30">
          <div className="flex items-center justify-between"><p className="text-sm font-bold">➕ {t('loan.newCustomer')}</p>
            <button type="button" onClick={() => setNewC(null)} className="text-xs font-bold text-blue-600 cursor-pointer">{t('card.cancel')}</button></div>
          <input value={newC.name} onChange={(e) => setNewC({ ...newC, name: e.target.value })} placeholder={t('loan.cName')} className={ui.input} />
          <div className="grid grid-cols-2 gap-2">
            <input value={newC.phone} onChange={(e) => setNewC({ ...newC, phone: e.target.value })} placeholder={t('loan.cPhone')} inputMode="tel" className={ui.input} />
            <input value={newC.doc} onChange={(e) => setNewC({ ...newC, doc: e.target.value })} placeholder={t('loan.cDoc')} className={ui.input} />
          </div>
          <input value={newC.address} onChange={(e) => setNewC({ ...newC, address: e.target.value })} placeholder={t('loan.cAddress')} className={ui.input} />
        </div>
      )}

      {/* Condiciones */}
      <div className="grid grid-cols-2 gap-2">
        <div>
          <label className={ui.label}>{t('loan.amount')}</label>
          <input inputMode="decimal" value={amount} onChange={(e) => setAmount(e.target.value)} className={`${ui.input} text-lg font-bold`} />
        </div>
        <div>
          <label className={ui.label}>{t('loan.interest')}</label>
          <input inputMode="decimal" value={canInterest ? interest : String(policy.interest_default)} disabled={!canInterest}
            onChange={(e) => setInterest(e.target.value)} className={`${ui.input} text-lg font-bold disabled:opacity-70`} />
          {!canInterest && <p className={`mt-0.5 text-[11px] ${ui.muted}`}>🔒 {t('loan.interestFixed')}</p>}
        </div>
        <div>
          <label className={ui.label}>{t('loan.count')}</label>
          <input inputMode="numeric" value={count} onChange={(e) => setCount(e.target.value.replace(/\D/g, ''))} className={ui.input} />
        </div>
        <div>
          <label className={ui.label}>{t('loan.every')}</label>
          <select value={every} onChange={(e) => { const v = Number(e.target.value); setEvery(v); setCount(COUNT_BY_EVERY[v] ?? '24'); }} className={ui.input}>
            {FREQS.map(([d, k]) => <option key={d} value={d}>{t(`card.f.${k}` as DictKey)}</option>)}
          </select>
        </div>
        {every === 30 && n === 1 && (
          <div className="col-span-2">
            <label className={ui.label}>{t('loan.payDate')}</label>
            <input type="date" min={loanDate} value={first} onChange={(e) => setFirst(e.target.value)} className={ui.input} />
          </div>
        )}
        <div className="col-span-2">
          <label className={ui.label}>{t('loan.creditDate')}</label>
          <input type="date" value={loanDate} max={today} readOnly={!canBackdate} onChange={(e) => e.target.value && setLoanDate(e.target.value)} className={ui.input} />
        </div>
        <div className="col-span-2">
          <label className={ui.label}>{t('cust.notes')}</label>
          <input value={notes} onChange={(e) => setNotes(e.target.value)} maxLength={300} className={ui.input} />
        </div>
      </div>

      {valid && (
        <div className="space-y-1 rounded-xl bg-slate-50 p-3 text-sm dark:bg-slate-800/50">
          <p className="flex justify-between"><span>{t('loan.total')}</span><b>{fmt(total)}</b></p>
          <p className="flex justify-between"><span>{t('loan.each', { n })}</span><b>{fmt(each)}</b></p>
          <p className={`flex justify-between text-xs ${ui.muted}`}><span>{t('loan.ends')}</span><span>{new Date(last + 'T12:00:00').toLocaleDateString(lang)}</span></p>
          <p className={`text-xs ${ui.muted}`}>{t('loan.fromCash')}</p>
        </div>
      )}
      {warn.length > 0 && <p className="rounded-xl border border-amber-300 bg-amber-50 p-2 text-xs font-semibold text-amber-800 dark:border-amber-500/30 dark:bg-amber-500/10 dark:text-amber-300">⏳ {t('loan.willPend', { reasons: warn.join(', ') })}</p>}
      {err && <p className="text-sm font-semibold text-red-600 dark:text-red-400">{err}</p>}
      <button type="button" disabled={!valid || busy} onClick={submit} className={`${ui.btnPrimary} w-full py-3`}>
        {busy ? t('common.wait') : t('loan.submit')}
      </button>
    </div>
  );
}
