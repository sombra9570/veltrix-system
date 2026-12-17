'use client';
// Motivo de baja: por qué una cuenta dejó de pagar o no pasó de la prueba. Uno por cada vencimiento.
// La base decide cuándo aplica (cuenta atrasada o prueba vencida) y quién puede registrarlo (staff_can('billing_churn')).
import { useCallback, useState } from 'react';
import { rpc } from '../../../lib/supabase';
import { useLoadOnOpen } from '../../../lib/hooks';

export const CHURN_REASONS: Record<string, string> = {
  price: 'Precio',
  low_use: 'No lo usó',
  missing_features: 'Le faltan funciones',
  competitor: 'Se fue a otro sistema',
  closed: 'Cerró el negocio',
  technical: 'Problemas técnicos',
  no_answer: 'No respondió',
  other: 'Otro',
};
const KIND_LABEL = { paid: 'Dejó de pagar', trial: 'No pasó de la prueba' } as const;

type Current = { applies: boolean; kind: 'paid' | 'trial' | null; due_date: string | null; reason: string | null; note: string | null; at: string | null; by: string | null };
type Summary = { days: number; reasons: { reason: string; paid: number; trial: number }[]; pending: { org_id: string; name: string; kind: 'paid' | 'trial'; since: string }[] };

const box = 'rounded-xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900/70 p-4';
const inp = 'w-full rounded-lg border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-2.5 py-2 text-sm';
const btnMain = 'cursor-pointer rounded-lg bg-sky-600 px-3 py-2 text-xs font-bold text-white hover:bg-sky-500 disabled:opacity-50';
const fmtDate = (d: string | null) => (d ? new Date(d.length === 10 ? `${d}T12:00:00` : d).toLocaleDateString('es-BO') : '—');
const errText = (e: unknown) => (e instanceof Error ? e.message : 'Error')
  .replace(/^.*PERM_DENIED.*$/, 'No tienes permiso para esto.')
  .replace(/^.*CHURN_NOT_APPLICABLE.*$/, 'Esta cuenta no está dada de baja.');

/** Ficha de la cuenta: motivo de su baja actual. Solo aparece si la cuenta está atrasada o con la prueba vencida. */
export function MotivoBajaFicha({ orgId, canEdit }: { orgId: string; canEdit: boolean }) {
  const [c, setC] = useState<Current | null>(null);
  const [reason, setReason] = useState('');
  const [note, setNote] = useState('');
  const [msg, setMsg] = useState('');
  const [busy, setBusy] = useState(false);
  const [edit, setEdit] = useState(false);

  const load = useCallback(async () => {
    try {
      const r = await rpc<Current>('churn_reason_get', { p_org: orgId });
      setC(r); setReason(r.reason ?? ''); setNote(r.note ?? '');
    } catch (e) { setMsg(errText(e)); }
  }, [orgId]);
  useLoadOnOpen(load, true, orgId);

  if (!c || (!c.applies && !c.reason)) return null;
  const save = async () => {
    setBusy(true); setMsg('');
    try { await rpc('churn_reason_set', { p_org: orgId, p_reason: reason, p_note: note }); setEdit(false); setMsg('✅ Motivo guardado.'); await load(); }
    catch (e) { setMsg(errText(e)); } finally { setBusy(false); }
  };
  const showForm = canEdit && c.applies && (edit || !c.reason);

  return (
    <div className={box}>
      <h3 className="mb-2 text-sm font-bold">🚪 Motivo de baja</h3>
      <p className="text-xs text-slate-500">{c.kind ? KIND_LABEL[c.kind] : ''}{c.due_date ? ` · venció el ${fmtDate(c.due_date)}` : ''}</p>
      {c.reason && !showForm && (
        <div className="mt-2 text-sm">
          <p><b>{CHURN_REASONS[c.reason] ?? c.reason}</b>{c.note ? ` · ${c.note}` : ''}</p>
          <p className="text-xs text-slate-500">Registrado {fmtDate(c.at)}{c.by ? ` · ${c.by}` : ''}</p>
          {canEdit && c.applies && <button type="button" onClick={() => setEdit(true)} className="mt-1 cursor-pointer text-xs font-semibold text-sky-500 hover:underline">Cambiar</button>}
        </div>
      )}
      {!c.reason && !canEdit && <p className="mt-2 text-xs text-amber-500">Sin motivo registrado.</p>}
      {showForm && (
        <div className="mt-2 space-y-2">
          <select value={reason} onChange={(e) => setReason(e.target.value)} className={inp} aria-label="Motivo de baja">
            <option value="">Elige el motivo…</option>
            {Object.entries(CHURN_REASONS).map(([k, l]) => <option key={k} value={k}>{l}</option>)}
          </select>
          <textarea rows={2} maxLength={1000} value={note} onChange={(e) => setNote(e.target.value)} placeholder="Detalle (opcional, solo lo ve el equipo de Veltrix)" className={inp} />
          <div className="flex gap-2">
            <button type="button" disabled={busy || !reason} onClick={save} className={btnMain}>Guardar motivo</button>
            {edit && <button type="button" onClick={() => { setEdit(false); setReason(c.reason ?? ''); setNote(c.note ?? ''); }} className="cursor-pointer text-xs font-semibold text-slate-500 hover:underline">Cancelar</button>}
          </div>
        </div>
      )}
      {msg && <p className="mt-2 text-xs font-semibold">{msg}</p>}
    </div>
  );
}

/** Resumen: por qué se van las cuentas y cuáles bajas aún no tienen motivo */
export function MotivosDeBaja({ onOpen }: { onOpen: (orgId: string) => void }) {
  const [s, setS] = useState<Summary | null>(null);
  const load = useCallback(async () => { try { setS(await rpc<Summary>('churn_reasons_summary', { p_days: 90 })); } catch { /* sin permiso o sin red */ } }, []);
  useLoadOnOpen(load);
  if (!s) return null;
  const total = s.reasons.reduce((n, r) => n + r.paid + r.trial, 0);

  return (
    <section className="space-y-3 rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900/60 p-5">
      <div>
        <h2 className="text-sm font-bold">🚪 Motivos de baja</h2>
        <p className="text-[11px] text-slate-500">Cuentas que dejaron de pagar o no pasaron de la prueba, últimos {s.days} días</p>
      </div>
      {total === 0 ? <p className="text-xs text-slate-500">Aún no hay motivos registrados.</p> : (
        <ul className="space-y-2">
          {s.reasons.map((r) => {
            const n = r.paid + r.trial;
            return (
              <li key={r.reason} className="text-xs">
                <div className="flex justify-between gap-2"><span className="font-semibold">{CHURN_REASONS[r.reason] ?? r.reason}</span>
                  <span className="text-slate-500">{n}{r.paid > 0 && r.trial > 0 ? ` (${r.paid} pagaban · ${r.trial} en prueba)` : r.paid > 0 ? ' pagaban' : ' en prueba'}</span></div>
                <div className="mt-1 h-2 rounded-full bg-slate-200 dark:bg-slate-800"><div className="h-2 rounded-full bg-red-400" style={{ width: `${Math.round((n / total) * 100)}%` }} /></div>
              </li>
            );
          })}
        </ul>
      )}
      {s.pending.length > 0 && (
        <div className="space-y-1.5 border-t border-slate-200 dark:border-slate-800 pt-3">
          <p className="text-xs font-semibold text-amber-500">Sin motivo registrado: {s.pending.length}</p>
          {s.pending.map((p) => (
            <button key={p.org_id} type="button" onClick={() => onOpen(p.org_id)}
              className="flex w-full cursor-pointer items-center justify-between gap-2 rounded-lg border border-slate-200 dark:border-slate-800 px-3 py-2 text-start text-xs hover:border-sky-500">
              <span className="font-bold">{p.name}</span>
              <span className="text-slate-500">{KIND_LABEL[p.kind]} · venció el {fmtDate(p.since)}</span>
            </button>
          ))}
        </div>
      )}
    </section>
  );
}
