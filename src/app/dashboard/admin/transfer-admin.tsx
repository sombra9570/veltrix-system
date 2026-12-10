'use client';
import { useCallback, useState } from 'react';
import { supabase, rpc } from '../../../lib/supabase';
import { compressImage } from '../_nucleo/datos/image';
import { grossUp } from '../../../lib/tax';
import { useLoadOnOpen } from '../_nucleo/datos/sync';
import { IconCheck, EN_LINEA } from '../../icons';

type Info = { holder?: string; bank?: string; account?: string; currency?: string; note?: string; qr_path?: string };
type Other = { id: string; name: string; enabled: boolean; holder?: string; bank?: string; account?: string; currency?: string; note?: string; qr_path?: string };
type Methods = { card: boolean; transfer: boolean; others: Other[] };
type Proof = { method?: string; id: string; at: string; org: string; email: string | null; plan: string | null; plan_usd: number | null; months: number; amount: number; currency: string; reference: string | null; path: string };

const box = 'bg-white dark:bg-slate-900/70 border border-emerald-300 dark:border-emerald-900/50 rounded-2xl p-4 sm:p-5 space-y-3';
const inp = 'w-full rounded-lg border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-3 py-2 text-sm text-blue-900 dark:text-white';
const btn = 'font-bold px-3 py-1.5 rounded-lg cursor-pointer text-sm';

/** Consola: datos para recibir transferencias/QR y aprobación de comprobantes de pago de suscripciones. */
export function TransferAdmin() {
  const [info, setInfo] = useState<Info>({});
  const [proofs, setProofs] = useState<Proof[]>([]);
  const [usd, setUsd] = useState<Record<string, string>>({});
  const [msg, setMsg] = useState('');
  const [busy, setBusy] = useState(false);
  const [methods, setMethods] = useState<Methods>({ card: true, transfer: true, others: [] });
  const [cardOk, setCardOk] = useState<boolean | null>(null);

  const load = useCallback(async () => {
    try {
      setInfo(await rpc<Info>('billing_transfer_info') ?? {});
      const m = await rpc<Methods>('admin_payment_methods').catch(() => null);
      if (m) setMethods({ card: m.card !== false, transfer: m.transfer !== false, others: m.others ?? [] });
      fetch('/api/billing/status').then((x) => x.json()).then((j) => setCardOk(!!j.card_configured)).catch(() => setCardOk(null));
      const p = await rpc<Proof[]>('admin_payment_proofs', { p_status: 'pending' }) ?? [];
      setProofs(p);
      setUsd(Object.fromEntries(p.map((x) => [x.id, String(Math.round((x.currency === 'BOB' ? grossUp(Number(x.plan_usd ?? 0), 'BO') : Number(x.plan_usd ?? 0)) * x.months * 100) / 100)])));
    } catch (e) { setMsg(e instanceof Error ? e.message : 'No se pudo cargar'); }
  }, []);
  useLoadOnOpen(load);

  const saveInfo = async (qrFile?: File) => {
    setBusy(true); setMsg('');
    try {
      let next = info;
      if (qrFile) {
        const blob = await compressImage(qrFile, 1000, 0.9);
        const path = `platform/qr-${Date.now()}.${blob.type === 'image/webp' ? 'webp' : 'jpg'}`;
        const up = await supabase.storage.from('billing-proofs').upload(path, blob, { contentType: blob.type });
        if (up.error) throw up.error;
        next = { ...info, qr_path: path };
      }
      await rpc('admin_set_transfer_info', { p_value: next });
      setInfo(next); setMsg('Datos de cobro guardados');
    } catch (e) { setMsg(e instanceof Error ? e.message : 'No se pudo guardar'); }
    finally { setBusy(false); }
  };

  // Métodos de pago: el superadmin decide cuáles ven los clientes en «Mi plan»
  const saveMethods = async (next: Methods, okText = 'Métodos de pago guardados') => {
    setBusy(true); setMsg('');
    try { await rpc('admin_set_payment_methods', { p_value: next }); setMethods(next); setMsg(okText); }
    catch (e) { setMsg(e instanceof Error ? e.message : 'No se pudo guardar'); }
    finally { setBusy(false); }
  };
  const setOther = (id: string, patch: Partial<Other>) => setMethods({ ...methods, others: methods.others.map((o) => (o.id === id ? { ...o, ...patch } : o)) });
  const otherQr = async (id: string, file: File) => {
    setBusy(true); setMsg('');
    try {
      const blob = await compressImage(file, 1000, 0.9);
      const path = `platform/qr-${id}-${Date.now()}.${blob.type === 'image/webp' ? 'webp' : 'jpg'}`;
      const up = await supabase.storage.from('billing-proofs').upload(path, blob, { contentType: blob.type });
      if (up.error) throw up.error;
      const next = { ...methods, others: methods.others.map((o) => (o.id === id ? { ...o, qr_path: path } : o)) };
      await rpc('admin_set_payment_methods', { p_value: next }); setMethods(next); setMsg('QR guardado');
    } catch (e) { setMsg(e instanceof Error ? e.message : 'No se pudo subir el QR'); }
    finally { setBusy(false); }
  };
  const methodName = (id?: string) => (!id || id === 'transfer' ? 'Transferencia/QR' : methods.others.find((o) => o.id === id)?.name ?? id);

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
    } catch (e) { setMsg(e instanceof Error ? e.message : 'No se pudo resolver'); }
    finally { setBusy(false); }
  };

  const f = (k: keyof Info, label: string) => (
    <label className="block text-xs text-slate-400">{label}
      <input className={inp} value={info[k] ?? ''} onChange={(e) => setInfo({ ...info, [k]: e.target.value })} />
    </label>
  );

  return (
    <section className={box}>
      <div>
        <h2 className="text-sm font-bold">🏦 Pagos por transferencia o QR ({proofs.length} por revisar)</h2>
        <p className="text-[11px] text-slate-500">Los clientes ven estos datos en &quot;Mi plan&quot;, pagan desde su banco y suben la foto del comprobante. Al aprobar, la suscripción se extiende sola por los meses pagados.</p>
      </div>
      {msg && <p className="text-xs font-semibold text-blue-900 dark:text-slate-200">{msg}</p>}

      {proofs.length > 0 && (
        <ul className="space-y-2">
          {proofs.map((p) => (
            <li key={p.id} className="rounded-xl border border-slate-200 dark:border-slate-800 p-3 text-sm">
              <p className="font-bold">{p.org} <span className="font-normal text-slate-400">· {p.plan ?? '—'} · {methodName(p.method)} · {new Date(p.at).toLocaleString('es')}</span></p>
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
      )}

      <details className="rounded-xl border border-slate-200 dark:border-slate-800 p-3" open>
        <summary className="cursor-pointer text-xs font-bold text-slate-700 dark:text-slate-300">💳 Métodos de pago que ven los clientes</summary>
        <div className="mt-3 space-y-2 text-sm">
          <label className="flex items-center justify-between gap-3">
            <span>Tarjeta (Paddle) <span className="text-[11px] text-slate-500">· {cardOk === null ? '…' : cardOk ? <>configurado <IconCheck className={EN_LINEA} /></> : 'sin configurar: faltan las claves de Paddle en Vercel'}</span></span>
            <input type="checkbox" checked={methods.card} disabled={busy} onChange={(e) => saveMethods({ ...methods, card: e.target.checked })} />
          </label>
          <label className="flex items-center justify-between gap-3">
            <span>Transferencia o QR <span className="text-[11px] text-slate-500">· {info.account || info.qr_path ? <>datos cargados <IconCheck className={EN_LINEA} /></> : 'cargue los datos abajo'}</span></span>
            <input type="checkbox" checked={methods.transfer} disabled={busy} onChange={(e) => saveMethods({ ...methods, transfer: e.target.checked })} />
          </label>
          {methods.others.map((o) => (
            <div key={o.id} className="space-y-2 rounded-lg border border-slate-200 p-2 dark:border-slate-800">
              <div className="flex items-center justify-between gap-2">
                <input className={inp} value={o.name} placeholder="Nombre (ej. Tigo Money, Binance Pay)" onChange={(e) => setOther(o.id, { name: e.target.value })} />
                <label className="flex shrink-0 items-center gap-1 text-xs">Activo <input type="checkbox" checked={o.enabled} onChange={(e) => setOther(o.id, { enabled: e.target.checked })} /></label>
              </div>
              <div className="grid gap-2 sm:grid-cols-2">
                <input className={inp} value={o.holder ?? ''} placeholder="Titular" onChange={(e) => setOther(o.id, { holder: e.target.value })} />
                <input className={inp} value={o.account ?? ''} placeholder="Cuenta, número o enlace" onChange={(e) => setOther(o.id, { account: e.target.value })} />
                <input className={inp} value={o.currency ?? ''} placeholder="Moneda (ej. BOB, USD, USDT)" onChange={(e) => setOther(o.id, { currency: e.target.value })} />
                <input className={inp} value={o.note ?? ''} placeholder="Instrucciones para el cliente" onChange={(e) => setOther(o.id, { note: e.target.value })} />
                <label className="block text-xs text-slate-400">QR (imagen)
                  <input type="file" accept="image/*" className={inp} onChange={(e) => { const q = e.target.files?.[0]; if (q) otherQr(o.id, q); }} />
                </label>
                <p className="self-end text-[11px] text-slate-500">{o.qr_path ? <>QR cargado <IconCheck className={EN_LINEA} /></> : 'Sin QR'}</p>
              </div>
              <button type="button" disabled={busy} onClick={() => saveMethods({ ...methods, others: methods.others.filter((x) => x.id !== o.id) }, 'Método quitado')} className={`${btn} bg-red-600/20 text-red-300 border border-red-500/30`}>Quitar</button>
            </div>
          ))}
          <div className="flex flex-wrap gap-2">
            <button type="button" disabled={busy || methods.others.length >= 12} onClick={() => setMethods({ ...methods, others: [...methods.others, { id: `m${Date.now().toString(36)}`, name: '', enabled: false }] })} className={`${btn} bg-slate-100 dark:bg-slate-800 text-blue-900 dark:text-slate-200`}>+ Otro método</button>
            <button type="button" disabled={busy} onClick={() => saveMethods({ ...methods, others: methods.others.filter((o) => o.name.trim()) })} className={`${btn} bg-emerald-600 text-white`}>Guardar métodos</button>
          </div>
          <p className="text-[11px] text-slate-500">Los otros métodos funcionan como la transferencia: el cliente paga, sube el comprobante y usted lo aprueba aquí.</p>
        </div>
      </details>

      <details className="rounded-xl border border-slate-200 dark:border-slate-800 p-3">
        <summary className="cursor-pointer text-xs font-bold text-slate-700 dark:text-slate-300">Datos de tu cuenta para recibir pagos</summary>
        <div className="mt-3 grid gap-2 sm:grid-cols-2">
          {f('holder', 'Titular')}
          {f('bank', 'Banco')}
          {f('account', 'Número de cuenta')}
          {f('currency', 'Moneda (ej. BOB)')}
          <div className="sm:col-span-2">{f('note', 'Nota para el cliente (opcional)')}</div>
          <label className="block text-xs text-slate-400">QR de cobro (imagen)
            <input type="file" accept="image/*" className={inp} onChange={(e) => { const q = e.target.files?.[0]; if (q) saveInfo(q); }} />
          </label>
          <p className="self-end text-[11px] text-slate-500">{info.qr_path ? <>QR cargado <IconCheck className={EN_LINEA} /></> : 'Sin QR'}</p>
        </div>
        <button type="button" disabled={busy} onClick={() => saveInfo()} className={`${btn} mt-3 bg-emerald-600 text-white`}>Guardar datos</button>
      </details>
    </section>
  );
}
