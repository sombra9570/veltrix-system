'use client';
import { useCallback, useState } from 'react';
import { supabase, rpc } from '../../../lib/supabase';
import { grossUp } from '../../../lib/tax';
import { useLoadOnOpen } from '../_nucleo/datos/sync';

// Comprobantes de pago que los clientes subieron desde "Mi plan" y esperan revisión.
// Al aprobar, la suscripción se extiende sola por los meses pagados (admin_decide_payment_proof).
type Proof = { method?: string; method_name?: string | null; id: string; at: string; org: string; email: string | null; plan: string | null; plan_usd: number | null; months: number; amount: number; currency: string; reference: string | null; path: string };

const inp = 'w-full rounded-lg border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-3 py-2 text-sm text-blue-900 dark:text-white';
const btn = 'font-bold px-3 py-1.5 rounded-lg cursor-pointer text-sm';
const methodName = (p: Proof) => p.method_name ?? (!p.method || p.method === 'transfer' ? 'Transferencia/QR' : p.method);

/** boxed: con su propio recuadro, para mostrarla sola fuera de la consola */
export function ComprobantesPorRevisar({ onDecided, boxed = false }: { onDecided?: () => void; boxed?: boolean }) {
  const [proofs, setProofs] = useState<Proof[]>([]);
  const [usd, setUsd] = useState<Record<string, string>>({});
  const [msg, setMsg] = useState('');
  const [busy, setBusy] = useState(false);

  const load = useCallback(async () => {
    try {
      const p = await rpc<Proof[]>('admin_payment_proofs', { p_status: 'pending' }) ?? [];
      setProofs(p);
      setUsd(Object.fromEntries(p.map((x) => [x.id, String(Math.round((x.currency === 'BOB' ? grossUp(Number(x.plan_usd ?? 0), 'BO') : Number(x.plan_usd ?? 0)) * x.months * 100) / 100)])));
    } catch (e) { setMsg(e instanceof Error ? e.message : 'No se pudo cargar'); }
  }, []);
  useLoadOnOpen(load);

  const view = async (path: string) => {
    const { data } = await supabase.storage.from('billing-proofs').createSignedUrl(path, 300);
    if (data?.signedUrl) window.open(data.signedUrl, '_blank', 'noopener');
  };

  const decide = async (p: Proof, approve: boolean) => {
    const amount = Number((usd[p.id] ?? '0').replace(',', '.'));
    if (approve && !(amount > 0)) { setMsg('Indica el monto en USD a registrar'); return; }
    const note = approve ? '' : (window.prompt('Motivo del rechazo (lo verá el cliente)') ?? '');
    setBusy(true); setMsg('');
    try {
      const r = await rpc<{ until: string | null }>('admin_decide_payment_proof', { p_id: p.id, p_approve: approve, p_amount_usd: approve ? amount : null, p_note: note });
      setMsg(approve ? `✅ ${p.org}: suscripción pagada hasta ${r.until ?? ''}` : `Rechazado: ${p.org}`);
      load();
      onDecided?.();
    } catch (e) { setMsg(e instanceof Error ? e.message : 'No se pudo resolver'); }
    finally { setBusy(false); }
  };

  if (proofs.length === 0 && !msg) return null;
  return (
    <div className={boxed ? 'space-y-2 rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900/70 p-4 sm:p-5' : 'space-y-2'}>
      <h3 className="text-xs font-bold text-slate-700 dark:text-slate-300">🧾 Comprobantes por revisar ({proofs.length})</h3>
      {msg && <p className="text-xs font-semibold text-blue-900 dark:text-slate-200">{msg}</p>}
      <ul className="space-y-2">
        {proofs.map((p) => (
          <li key={p.id} className="rounded-xl border border-slate-200 dark:border-slate-800 p-3 text-sm">
            <p className="font-bold">{p.org} <span className="font-normal text-slate-400">· {p.plan ?? '—'} · {methodName(p)} · {new Date(p.at).toLocaleString('es')}</span></p>
            <p className="text-slate-700 dark:text-slate-300">Pagó {p.currency} {Number(p.amount).toLocaleString('es')} por {p.months} mes(es){p.reference ? ` · Ref: ${p.reference}` : ''}{p.email ? ` · ${p.email}` : ''}</p>
            <div className="mt-2 flex flex-wrap items-center gap-2">
              <button type="button" onClick={() => view(p.path)} className={`${btn} bg-slate-100 dark:bg-slate-800 text-blue-900 dark:text-slate-200`}>🧾 Ver comprobante</button>
              <label className="flex items-center gap-1 text-xs text-slate-400">USD a registrar
                <input className={`${inp} w-24`} inputMode="decimal" value={usd[p.id] ?? ''} onChange={(e) => setUsd({ ...usd, [p.id]: e.target.value })} />
              </label>
              <button type="button" disabled={busy} onClick={() => decide(p, true)} className={`${btn} bg-emerald-600 text-white`}>Aprobar</button>
              <button type="button" disabled={busy} onClick={() => decide(p, false)} className={`${btn} bg-red-600/20 text-red-300 border border-red-500/30`}>Rechazar</button>
            </div>
          </li>
        ))}
      </ul>
    </div>
  );
}
