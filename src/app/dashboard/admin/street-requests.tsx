'use client';
import { useCallback, useState } from 'react';
import { rpc } from '../../../lib/supabase';
import { useLoadOnOpen } from '../_nucleo/datos/sync';
import { accountMoney as cur } from '../../plan-money';

type Charge = { charge: boolean; currency: string; days: number | null; until: string | null; amount: number | null; amount_usd: number | null; route_price: number };
type Req = { id: string; org_id: string; org: string; extra: number; contracted: number; created_at: string; charge: Charge | null };

const box = 'bg-white dark:bg-slate-900/70 border border-emerald-300 dark:border-emerald-900/50 rounded-2xl p-4 sm:p-5 space-y-3';
const btn = 'font-bold px-3 py-1.5 rounded-lg cursor-pointer text-sm';

/** Solicitudes de cobradores adicionales (plan de cobranza en calle): las aprueba el superadmin
 *  o el personal de atención al cliente con el permiso correspondiente. Sin permiso, no se muestra.
 *  Si la cuenta ya pagó su periodo, aprobar registra el cobro proporcional de las rutas nuevas (lo calcula la base). */
const day = (d: string | null) => (d ? new Date(`${d}T12:00:00`).toLocaleDateString('es-BO') : '');
const METHODS: [string, string][] = [['qr', 'QR'], ['transfer', 'Transferencia'], ['cash', 'Efectivo'], ['card', 'Tarjeta'], ['other', 'Otro']];
export function StreetRequests() {
  const [rows, setRows] = useState<Req[] | null>(null);
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState('');
  const [pay, setPay] = useState<Record<string, { method: string; ref: string }>>({});

  const load = useCallback(async () => {
    try { setRows(await rpc<Req[]>('admin_street_requests') ?? []); } catch { setRows(null); }
  }, []);
  useLoadOnOpen(load);

  const decide = async (r: Req, approve: boolean) => {
    setBusy(true); setMsg('');
    try {
      const p = pay[r.id] ?? { method: 'qr', ref: '' };
      const charged = approve && !!r.charge?.charge && r.charge.amount != null;
      await rpc('street_decide_request', { p_id: r.id, p_approve: approve, p_note: null,
        p_method: charged ? p.method : null, p_ref: charged ? p.ref.trim() || null : null });
      setMsg(!approve ? `Solicitud de ${r.org} rechazada.`
        : charged ? `✅ Aprobado: ${r.org} pasa a ${r.contracted + r.extra} cobradores. Cobro registrado: ${cur(Number(r.charge!.amount), r.charge!.currency)}.`
        : `✅ Aprobado: ${r.org} pasa a ${r.contracted + r.extra} cobradores.`);
      await load();
    } catch (e) {
      const m = e instanceof Error ? e.message : '';
      setMsg(m.includes('STREET_CHARGE_ADMIN') ? '⚠️ Esta cuenta ya pagó su periodo: el cobro de las rutas nuevas lo registra el superadmin.'
        : m.includes('PAYMENT_METHOD_INVALID') ? '⚠️ Elige el método de pago del cobro.'
        : m.includes('PAYMENT_RATE_MISSING') ? '⚠️ No hay tipo de cambio del día para pasar el cobro a dólares.'
        : '⚠️ No se pudo registrar la decisión.');
    }
    setBusy(false);
  };

  if (rows === null) return null;
  return (
    <section className={box}>
      <div>
        <h2 className="text-sm font-bold">🛵 Cobradores adicionales solicitados ({rows.length})</h2>
        <p className="text-[11px] text-slate-500">Cobranza en calle. Al aprobar, el administrador de la empresa puede crear esos cobradores y el monto mensual se actualiza. Si la cuenta ya pagó su periodo, al aprobar se registra el cobro proporcional de las rutas nuevas hasta su próximo cobro.</p>
      </div>
      {msg && <p className="text-xs font-semibold text-blue-900 dark:text-slate-200">{msg}</p>}
      {rows.length === 0 ? <p className="text-xs text-slate-500">No hay solicitudes pendientes.</p> : (
        <ul className="space-y-2">
          {rows.map((r) => (
            <li key={r.id} className="rounded-xl border border-slate-200 dark:border-slate-800 p-3 text-sm">
              <p className="font-bold">{r.org} <span className="font-normal text-slate-400">· {new Date(r.created_at).toLocaleString('es')}</span></p>
              <p className="text-slate-700 dark:text-slate-300">Tiene {r.contracted} cobrador(es) y solicita {r.extra} adicional(es).</p>
              {r.charge?.charge && r.charge.amount != null ? (
                <div className="mt-2 space-y-2 rounded-lg border border-amber-500/30 bg-amber-500/5 p-2">
                  <p className="text-xs font-semibold">Cobro proporcional: <b>{cur(Number(r.charge.amount), r.charge.currency)}</b> ({r.extra} × {cur(Number(r.charge.route_price), r.charge.currency)} al mes, {r.charge.days} días hasta {day(r.charge.until)})</p>
                  <div className="flex flex-wrap gap-2">
                    <select value={(pay[r.id] ?? { method: 'qr' }).method} onChange={(e) => setPay({ ...pay, [r.id]: { method: e.target.value, ref: pay[r.id]?.ref ?? '' } })}
                      className="rounded-lg border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-2 py-1 text-xs" aria-label="Método">
                      {METHODS.map(([k, l]) => <option key={k} value={k}>{l}</option>)}
                    </select>
                    <input value={pay[r.id]?.ref ?? ''} onChange={(e) => setPay({ ...pay, [r.id]: { method: pay[r.id]?.method ?? 'qr', ref: e.target.value } })}
                      placeholder="Referencia (n.º de QR o transferencia)" className="min-w-0 flex-1 rounded-lg border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-2 py-1 text-xs" />
                  </div>
                </div>
              ) : <p className="text-xs text-slate-500">Sin cobro ahora: su próximo pago ya incluye las rutas nuevas.</p>}
              <div className="mt-2 flex gap-2">
                <button type="button" disabled={busy} onClick={() => decide(r, true)} className={`${btn} bg-emerald-600 text-white`}>{r.charge?.charge ? 'Aprobar y registrar cobro' : 'Aprobar'}</button>
                <button type="button" disabled={busy} onClick={() => decide(r, false)} className={`${btn} bg-red-600/20 text-red-300 border border-red-500/30`}>Rechazar</button>
              </div>
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}
