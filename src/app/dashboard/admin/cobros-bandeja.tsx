'use client';
import { useCallback, useState } from 'react';
import { rpc } from '../../../lib/supabase';
import { useLoadOnOpen } from '../../../lib/hooks';
import { accountMoney } from '../../plan-money';
import {
  RegistrarPago, STATE_INFO, ago, fmtDate, payTargetOf, reminder, stateText, type Account, type ReminderDraft,
} from './clientes-panel';
import { FULL_ACCESS, type BillingAccess } from './cobros-permisos';

// Cobros del día: las cuentas que piden una acción hoy, calculadas en la base (admin_collections),
// una vez cada una y de la más urgente a la menos urgente. Cada fila muestra el último recordatorio enviado.

type Bucket = 'promise' | 'overdue' | 'due' | 'ending' | 'expired';
type Row = Account & { bucket: Bucket; last_reminder: string | null };

const BUCKETS: { key: Bucket; label: string }[] = [
  { key: 'promise', label: '📝 Promesa de pago vencida' },
  { key: 'overdue', label: '🔴 Atrasados' },
  { key: 'due', label: '🟡 Por vencer en 7 días o menos' },
  { key: 'ending', label: '⏳ Prueba o piloto termina en 7 días o menos' },
  { key: 'expired', label: '⌛ Prueba vencida en los últimos 30 días' },
];

const btn = 'cursor-pointer rounded-lg border border-slate-300 dark:border-slate-700 px-3 py-1.5 text-xs font-bold text-slate-700 dark:text-slate-200 hover:border-slate-500';
const btnPay = 'cursor-pointer rounded-lg border border-emerald-500/30 bg-emerald-600/20 px-3 py-1.5 text-xs font-bold text-emerald-700 dark:text-emerald-200 hover:bg-emerald-600/30';

/** Monto de la fila en la moneda de la cuenta: lo que debe si está atrasada, lo prometido o la mensualidad */
function amountOf(r: Row): string {
  const s = r.status;
  if (r.bucket === 'promise' && r.open_promise?.amount != null) return accountMoney(Number(r.open_promise.amount), s.currency);
  if (s.debt_local != null) return accountMoney(Number(s.debt_local), s.currency);
  return `${accountMoney(Number(s.price_local), s.currency)}/mes`;
}

export function CobrosBandeja({ onMail, onOpen, onChanged, reloadWith, access = FULL_ACCESS }: {
  onMail: (m: ReminderDraft) => void; onOpen: (orgId: string) => void; onChanged: () => void; reloadWith?: unknown; access?: BillingAccess;
}) {
  const [rows, setRows] = useState<Row[]>([]);
  const [loaded, setLoaded] = useState(false);
  const [msg, setMsg] = useState('');
  const [payOrg, setPayOrg] = useState<string | null>(null);

  const load = useCallback(async () => {
    try { setRows((await rpc<Row[]>('admin_collections')) ?? []); setMsg(''); }
    catch { setMsg('⚠️ No se pudo cargar la bandeja.'); }
    finally { setLoaded(true); }
  }, []);
  useLoadOnOpen(load, true, reloadWith);

  return (
    <section className="bg-white dark:bg-slate-900/70 border border-slate-200 dark:border-slate-800 rounded-2xl p-4 sm:p-5 space-y-3">
      <div>
        <h2 className="text-sm font-bold">📥 Cobros de hoy {loaded && <span className="text-slate-500 font-normal">· {rows.length}</span>}</h2>
        <p className="text-[11px] text-slate-500">Cuentas que piden una acción hoy, de la más urgente a la menos urgente. Cada cuenta sale una sola vez.</p>
      </div>
      {msg && <p className="text-xs font-semibold text-blue-900 dark:text-slate-200">{msg}</p>}
      {loaded && rows.length === 0 && !msg && <p className="text-xs text-slate-500">Nada pendiente hoy.</p>}

      {BUCKETS.map((b) => {
        const list = rows.filter((r) => r.bucket === b.key);
        if (list.length === 0) return null;
        return (
          <div key={b.key} className="space-y-2">
            <h3 className="text-xs font-bold text-slate-600 dark:text-slate-300">{b.label} <span className="font-normal text-slate-500">· {list.length}</span></h3>
            {list.map((r) => (
              <div key={r.org_id} className="rounded-xl border border-slate-200 dark:border-slate-800 bg-slate-50 dark:bg-slate-950/70 px-4 py-3 text-xs space-y-2">
                <div className="flex flex-wrap items-start gap-3">
                  <div className="min-w-0 flex-1 space-y-0.5">
                    <p className="font-bold text-sm truncate">
                      {r.name} <span className="text-slate-500 font-normal">· {r.plan}</span>
                      <span className={`ms-2 text-[11px] px-2 py-0.5 rounded-full font-bold border ${STATE_INFO[r.status.state].badge}`}>{STATE_INFO[r.status.state].label}</span>
                    </p>
                    {r.bucket === 'promise' && r.open_promise && (
                      <p className="font-semibold text-amber-600 dark:text-amber-300">
                        Prometió pagar{r.open_promise.amount != null ? ` ${accountMoney(Number(r.open_promise.amount), r.status.currency)}` : ''} el {fmtDate(r.open_promise.date)}
                      </p>
                    )}
                    <p className="text-slate-500 dark:text-slate-400">{stateText(r.status)}</p>
                    <p className="text-slate-500 dark:text-slate-400">
                      {r.owner ? `Dueño ${r.owner.name ?? 'sin nombre'}` : 'Sin dueño'}
                      {r.email ? ` · ${r.email}` : ''}
                      {' · '}{r.last_reminder ? `Recordatorio ${ago(r.last_reminder)}` : 'Sin recordatorio'}
                      {r.pending_proofs > 0 ? ` · ${r.pending_proofs} comprobante${r.pending_proofs === 1 ? '' : 's'} por revisar` : ''}
                    </p>
                  </div>
                  <p className="font-bold text-sm text-emerald-600 dark:text-emerald-400">{amountOf(r)}</p>
                </div>
                <div className="flex flex-wrap gap-2">
                  {access.pay && <button type="button" onClick={() => setPayOrg(payOrg === r.org_id ? null : r.org_id)} className={btnPay}>💵 Registrar pago</button>}
                  {access.remind && r.owner && <button type="button" onClick={() => onMail(reminder(r))} className={btn}>🔔 Enviar recordatorio</button>}
                  <button type="button" onClick={() => onOpen(r.org_id)} className={btn}>Abrir ficha</button>
                </div>
                {payOrg === r.org_id && (
                  <RegistrarPago orgId={r.org_id} target={payTargetOf(r)} onCancel={() => setPayOrg(null)}
                    onDone={(until) => { setPayOrg(null); setMsg(`✅ Pago de ${r.name} registrado. Pagado hasta ${fmtDate(until)}.`); load(); onChanged(); }} />
                )}
              </div>
            ))}
          </div>
        );
      })}
    </section>
  );
}
