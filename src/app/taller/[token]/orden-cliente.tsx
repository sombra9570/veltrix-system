'use client';
// Enlace del cliente de una orden de taller: sigue el estado, ve la proforma y la aprueba en línea.
// La misma página es la orden impresa (o guardada en PDF desde el navegador) con logo, vehículo, lo recibido y la firma.
// No necesita cuenta. Con ?imprimir=1 abre directo el diálogo de impresión.
import { useCallback, useEffect, useState } from 'react';
import { useSearchParams } from 'next/navigation';
import { supabase } from '../../../lib/supabase';
import { useT } from '../../i18n';
import type { DictKey } from '../../i18n/es';
import { ui } from '../../site-header';
import { money } from '../../dashboard/_nucleo/datos/format';
import { orgLogoUrl } from '../../dashboard/_nucleo/organizacion/branding';
import { ChecklistSummary } from '../../dashboard/_rubros/taller/checklist';
import type { Checklist, Status } from '../../dashboard/_rubros/taller/tipos';
import { Spinner } from '../../spinner';
import { useLoadOnOpen } from '../../../lib/hooks';

type Orden = {
  no: string; status: Status; problem: string; diagnosis: string | null; received_at: string; promised_at: string | null; delivered_at: string | null;
  odometer: number | null; odometer_out: number | null; warranty_days: number; approved_at: string | null;
  checklist: Checklist; accessories: string | null; warranty: boolean;
  next_service_date: string | null; next_service_km: number | null; next_service_note: string | null;
  currency: string; invoiced: boolean; total: number; advance: number; due: number | null; can_approve: boolean; signed: boolean;
  business: { name: string; logo: string | null; address: string | null };
  customer: string;
  asset: { kind: string; brand: string | null; model: string | null; identifier: string | null; year: number | null; color: string | null } | null;
  lines: { kind: string; description: string; qty: number; price: number; total: number }[];
};

/** Pasos que ve el cliente (los estados internos se agrupan) */
const STEPS: { key: DictKey; at: Status[] }[] = [
  { key: 'shop.s.received', at: ['received', 'diagnosing'] },
  { key: 'shop.s.waiting_approval', at: ['waiting_approval'] },
  { key: 'shop.s.in_progress', at: ['waiting_parts', 'in_progress'] },
  { key: 'shop.s.done', at: ['done'] },
  { key: 'shop.s.delivered', at: ['delivered'] },
];

export function OrdenCliente({ token }: { token: string }) {
  const { t, lang } = useT();
  const imprimir = useSearchParams().get('imprimir') === '1';
  const [o, setO] = useState<Orden | null | undefined>(undefined);
  const [firma, setFirma] = useState<string | null>(null);
  const [ask, setAsk] = useState(false);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');

  const load = useCallback(async () => {
    const { data } = await supabase.rpc('wo_public', { p_token: token });
    setO((data as Orden | null) ?? null);
  }, [token]);
  useLoadOnOpen(load);

  // La firma está guardada en privado: el servidor la entrega firmada por unos minutos
  useEffect(() => {
    if (!o?.signed || firma) return;
    fetch(`/api/taller/firma?token=${encodeURIComponent(token)}`).then((r) => (r.ok ? r.json() : null))
      .then((j) => { if (j?.url) setFirma(j.url); }).catch(() => { /* */ });
  }, [o?.signed, firma, token]);

  // Impresión: cuando ya están los datos (y la firma, si la hay)
  const listo = !!o && (!o.signed || !!firma);
  useEffect(() => { if (imprimir && listo) { const id = setTimeout(() => window.print(), 300); return () => clearTimeout(id); } }, [imprimir, listo]);

  const approve = async () => {
    setBusy(true); setErr('');
    const { error } = await supabase.rpc('wo_public_approve', { p_token: token });
    setBusy(false); setAsk(false);
    if (error) setErr(t('shop.e.badStep')); else await load();
  };

  if (o === undefined) return <div className="grid min-h-dvh place-items-center bg-slate-50 dark:bg-slate-950"><Spinner /></div>;
  if (o === null) return <div className="grid min-h-dvh place-items-center bg-slate-50 p-6 text-center dark:bg-slate-950"><p className={ui.muted}>{t('shop.pub.notFound')}</p></div>;

  const fmt = (n: number) => money(Number(n), o.currency, lang);
  const dt = (s: string) => new Date(s).toLocaleString(lang, { dateStyle: 'medium', timeStyle: 'short' });
  const a = o.asset;
  const step = o.status === 'cancelled' ? -1 : STEPS.findIndex((s) => s.at.includes(o.status));
  const logo = orgLogoUrl(o.business.logo);

  return (
    <main className="min-h-dvh bg-slate-50 px-4 py-6 text-slate-900 dark:bg-slate-950 dark:text-slate-100 print:bg-white print:p-0 print:text-black">
      <div className="mx-auto max-w-2xl space-y-4 print:max-w-none print:space-y-3">
        {/* Negocio y número de orden */}
        <header className="flex items-center gap-3">
          {/* eslint-disable-next-line @next/next/no-img-element */}
          {logo && <img src={logo} alt={o.business.name} className="h-14 w-14 shrink-0 rounded-lg object-contain" />}
          <div className="min-w-0 flex-1">
            <h1 className="truncate text-lg font-extrabold">{o.business.name}</h1>
            {o.business.address && <p className={`truncate text-xs ${ui.muted} print:text-black`}>{o.business.address}</p>}
          </div>
          <div className="text-right">
            <p className={`text-xs ${ui.muted} print:text-black`}>{t('shop.pub.order')}</p>
            <p className="font-mono font-bold">{o.no}</p>
          </div>
        </header>

        {/* Estado */}
        <section className={`rounded-2xl p-4 print:hidden ${ui.card}`}>
          {o.status === 'cancelled' ? <p className="font-bold text-red-600 dark:text-red-400">{t('shop.s.cancelled')}</p> : (
            <ol className="grid grid-cols-5 gap-1 text-center text-[11px] font-semibold">
              {STEPS.map((s, i) => (
                <li key={s.key} className="space-y-1">
                  <span className={`mx-auto block h-2 rounded-full ${i <= step ? 'bg-blue-600' : 'bg-slate-200 dark:bg-slate-800'}`} />
                  <span className={i === step ? 'text-blue-700 dark:text-blue-300' : ui.muted}>{t(s.key)}</span>
                </li>
              ))}
            </ol>
          )}
          {o.status === 'done' && <p className="mt-3 text-center font-bold text-emerald-600 dark:text-emerald-400">✅ {t('shop.waReady')}</p>}
          {o.promised_at && !['done', 'delivered', 'cancelled'].includes(o.status) && <p className={`mt-3 text-center text-sm ${ui.muted}`}>📅 {t('shop.promisedAt', { date: dt(o.promised_at) })}</p>}
        </section>

        {/* Cliente, vehículo y lo recibido */}
        <section className={`grid gap-3 rounded-2xl p-4 text-sm sm:grid-cols-2 print:grid-cols-2 print:border print:border-slate-300 ${ui.card}`}>
          <div>
            <p className={`text-xs ${ui.muted} print:text-black`}>{t('shop.pub.customer')}</p>
            <p className="font-bold">{o.customer}</p>
            <p className={`mt-2 text-xs ${ui.muted} print:text-black`}>{t('shop.receivedAt', { date: dt(o.received_at) })}</p>
            {o.warranty && <p className="mt-1 text-xs font-bold text-amber-700 dark:text-amber-300">🛡️ {t('shop.pub.warranty')}</p>}
          </div>
          {a && (
            <div>
              <p className={`text-xs ${ui.muted} print:text-black`}>{t(`shop.k.${a.kind}` as DictKey)}</p>
              <p className="font-bold">{[a.brand, a.model, a.year].filter(Boolean).join(' ')}</p>
              {a.identifier && <p className="font-mono font-bold">{a.identifier}</p>}
              {a.color && <p className={ui.muted}>{a.color}</p>}
              {o.odometer != null && <p>{t('shop.kmIn')}: {o.odometer.toLocaleString(lang)}</p>}
              {o.odometer_out != null && <p>{t('shop.kmOut')}: {o.odometer_out.toLocaleString(lang)}</p>}
            </div>
          )}
          <div className="sm:col-span-2 print:col-span-2">
            <p><b>{t('shop.problem')}:</b> {o.problem}</p>
            {o.diagnosis && <p><b>{t('shop.diagnosis')}:</b> {o.diagnosis}</p>}
          </div>
          <div className="sm:col-span-2 print:col-span-2">
            <ChecklistSummary kind={a?.kind ?? 'other'} checklist={o.checklist} accessories={o.accessories} />
          </div>
        </section>

        {/* Proforma o detalle */}
        {o.lines.length > 0 && (
          <section className={`space-y-2 rounded-2xl p-4 print:border print:border-slate-300 ${ui.card}`}>
            <h2 className="font-bold">{o.invoiced ? t('shop.lines') : t('shop.quote')}</h2>
            <ul className="divide-y divide-slate-100 text-sm dark:divide-slate-800 print:divide-slate-300">
              {o.lines.map((l, i) => (
                <li key={i} className="flex justify-between gap-2 py-1.5">
                  <span className="min-w-0">{Number(l.qty)} × {l.description}</span>
                  <span className="shrink-0 font-semibold">{fmt(l.total)}</span>
                </li>
              ))}
            </ul>
            <div className="space-y-1 border-t border-slate-200 pt-2 text-sm dark:border-slate-800 print:border-slate-300">
              <p className="flex justify-between text-base font-extrabold"><span>{t('pos.total')}</span><span>{fmt(o.total)}</span></p>
              {o.advance > 0 && <p className="flex justify-between"><span>{t('shop.advance')}</span><span>− {fmt(o.advance)}</span></p>}
              {o.due != null && o.due > 0 && <p className="flex justify-between font-bold"><span>{t('shop.pub.due')}</span><span>{fmt(o.due)}</span></p>}
            </div>

            {/* Aprobación en línea */}
            {o.can_approve && (
              <div className="space-y-2 pt-2 print:hidden">
                {!ask
                  ? <button type="button" onClick={() => setAsk(true)} className={`${ui.btnPrimary} w-full py-3`}>✅ {t('shop.pub.approve')}</button>
                  : <>
                    <p className="text-sm font-semibold">{t('shop.pub.approveAsk', { total: fmt(o.total) })}</p>
                    <div className="grid grid-cols-2 gap-2">
                      <button type="button" onClick={() => setAsk(false)} className={ui.btnGhost}>{t('prod.cancel')}</button>
                      <button type="button" disabled={busy} onClick={approve} className={ui.btnPrimary}>{busy ? t('common.wait') : t('shop.pub.approveYes')}</button>
                    </div>
                  </>}
                <p className={`text-xs ${ui.muted}`}>{t('shop.pub.approveHint')}</p>
              </div>
            )}
            {o.approved_at && <p className="text-xs font-semibold text-emerald-600 dark:text-emerald-400 print:text-black">✅ {t('shop.pub.approvedAt', { date: dt(o.approved_at) })}</p>}
            {err && <p className="text-sm font-semibold text-red-600">{err}</p>}
          </section>
        )}

        {/* Garantía y próximo servicio */}
        {(o.delivered_at || o.next_service_date) && (
          <section className={`space-y-1 rounded-2xl p-4 text-sm print:border print:border-slate-300 ${ui.card}`}>
            {o.delivered_at && <p>🚗 {t('shop.s.delivered')}: {dt(o.delivered_at)}</p>}
            {o.delivered_at && o.warranty_days > 0 && <p>🛡️ {t('shop.warrantyUntil', { date: new Date(new Date(o.delivered_at).getTime() + o.warranty_days * 864e5).toLocaleDateString(lang) })}</p>}
            {(o.next_service_date || o.next_service_km) && (
              <p>🔔 {t('shop.nextService')}: {[o.next_service_date && new Date(`${o.next_service_date}T12:00`).toLocaleDateString(lang),
                o.next_service_km != null && `${o.next_service_km.toLocaleString(lang)} km`, o.next_service_note].filter(Boolean).join(' · ')}</p>
            )}
          </section>
        )}

        {/* Firma del cliente (en papel queda el espacio para firmar si no firmó en pantalla) */}
        <section className="grid grid-cols-2 gap-6 pt-6 text-center text-xs">
          <div>
            {/* eslint-disable-next-line @next/next/no-img-element */}
            {firma ? <img src={firma} alt={t('wof.signature')} className="mx-auto h-16 object-contain" /> : <div className="h-16" />}
            <p className="border-t border-slate-400 pt-1">{t('wof.signature')}</p>
          </div>
          <div>
            <div className="h-16" />
            <p className="border-t border-slate-400 pt-1">{o.business.name}</p>
          </div>
        </section>
        <p className={`text-center text-[11px] ${ui.muted} print:text-black`}>{t('shop.pub.terms')}</p>

        <button type="button" onClick={() => window.print()} className={`${ui.btnGhost} w-full print:hidden`}>🖨️ {t('shop.print')}</button>
      </div>
    </main>
  );
}
