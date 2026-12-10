'use client';
import { useEffect, useState } from 'react';
import { supabase, rpc } from '../../../lib/supabase';
import { Card } from '../_nucleo/interfaz/shell';
import { ui, RegionSelectors } from '../../site-header';
import { compressImage, extFor } from '../_nucleo/datos/image';
import { useT } from '../../i18n';
import type { DictKey } from '../../i18n/es';
import { Loading } from '../_nucleo/interfaz/fit';
import { useNotice } from '../_nucleo/datos/notice';
import { useAlCambiar, useDatoPorClave } from '../../../lib/hooks';
import { IconClose, IconCheck, IconChevronDown, IconChevronUp, EN_LINEA } from '../../icons';

type Notice = { id: string; at: string; kind: string; body: string; unread: boolean };
type Liq = { id: string; created_at: string; expected: number; counted: number; difference: number; closing: number;
  opening?: number; collected_cash?: number; collected_digital?: number; lent?: number; collector_expenses?: number; op_expenses?: number; notes?: string | null };

/** URL temporal (3 días) de la imagen del QR de pago, para verla y mandarla por WhatsApp */
export async function payQrUrl(path: string, seconds = 3 * 86400): Promise<string | null> {
  const { data } = await supabase.storage.from('sale-files').createSignedUrl(path, seconds);
  return data?.signedUrl ?? null;
}

/**
 * Ajustes del cobrador:
 *  - qué le permitió el administrador (solo lectura: los cambia el administrador),
 *  - avisos y cambios hechos por el administrador en su ruta,
 *  - QR de pago de la sucursal,
 *  - reportes de todas las liquidaciones,
 *  - preferencias del teléfono.
 */
export function SettingsScreen({ routeId, orgId, branchId, ownQr, onQrChanged, perms, payQr, payQrNote, geoOn, onGeo, fmt, online, onNoticesRead }: {
  routeId: string; orgId: string; branchId: string; ownQr: boolean; onQrChanged: () => void | Promise<void>; perms: [DictKey, boolean][]; payQr: string | null; payQrNote: string | null;
  geoOn: boolean; onGeo: (v: boolean) => void; fmt: (n: number) => string; online: boolean; onNoticesRead: () => void;
}) {
  const { t, lang } = useT();
  const [notices, setNotices] = useState<Notice[] | null>(null);
  const [liqs, setLiqs] = useState<Liq[] | null>(null);
  const [note, setNote] = useState(payQrNote ?? '');
  const [busy, setBusy] = useState(false);
  const [qrMsg, setQrMsg] = useNotice();
  useAlCambiar([payQrNote], () => setNote(payQrNote ?? '')); // llegó otro texto guardado

  // El cobrador sube su propio QR (imagen) y un texto opcional; se usa para enviarlo por WhatsApp
  const saveQr = async (file: File | null) => {
    if (busy) return;
    setBusy(true); setQrMsg(null);
    try {
      let path: string | null = ownQr ? (payQr ?? null) : null;
      if (file) {
        const blob = await compressImage(file);
        path = `${orgId}/${branchId}/qr/route-${routeId}-${Date.now()}.${extFor(blob)}`;
        const { error } = await supabase.storage.from('sale-files').upload(path, blob, { contentType: blob.type, upsert: false });
        if (error) throw new Error(error.message);
      }
      await rpc('collector_set_qr', { p_route: routeId, p_path: path ?? '', p_note: note });
      await onQrChanged();
      setQrMsg({ ok: true, text: t('cx.set.qrSaved') });
    } catch (e) {
      setQrMsg({ ok: false, text: (e as Error).message || t('err.generic') });
    } finally { setBusy(false); }
  };
  const removeQr = async () => {
    if (busy) return;
    setBusy(true); setQrMsg(null);
    try { await rpc('collector_set_qr', { p_route: routeId, p_path: '', p_note: '' }); await onQrChanged(); setQrMsg({ ok: true, text: t('cx.set.qrSaved') }); }
    catch (e) { setQrMsg({ ok: false, text: (e as Error).message || t('err.generic') }); }
    finally { setBusy(false); }
  };

  useEffect(() => {
    let dead = false;
    rpc<Notice[]>('collector_notices', { p_route: routeId })
      .then(async (n) => {
        if (dead) return;
        setNotices(n ?? []);
        if ((n ?? []).some((x) => x.unread)) { await rpc('collector_notices_read', { p_route: routeId }).catch(() => undefined); onNoticesRead(); }
      })
      .catch(() => { if (!dead) setNotices([]); });
    return () => { dead = true; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [routeId]);

  // Sin señal no se pide el enlace del QR
  const qrUrl = useDatoPorClave(online ? payQr : null, (path) => payQrUrl(path, 3600));

  const [openLiq, setOpenLiq] = useState<string | null>(null);
  const loadLiqs = async () => {
    try { setLiqs(await rpc<Liq[]>('route_liquidations_list', { p_route: routeId, p_limit: 50 })); } catch { setLiqs([]); }
  };

  return (
    <div className="space-y-4">
      <h2 className="text-lg font-bold">⚙️ {t('cx.set.title')}</h2>

      <Card className="space-y-2">
        <p className="font-bold">🔑 {t('cx.set.perms')}</p>
        <p className={`text-xs ${ui.muted}`}>{t('cx.set.permsHint')}</p>
        <ul className="divide-y divide-slate-100 text-sm dark:divide-slate-800">
          {perms.map(([k, on]) => (
            <li key={k} className="flex items-center justify-between gap-2 py-1.5">
              <span>{t(k)}</span>
              <span className={`shrink-0 text-xs font-bold ${on ? 'text-emerald-600 dark:text-emerald-400' : 'text-slate-400'}`}>{on ? <><IconCheck className={EN_LINEA} /> {t('cx.set.on')}</> : <><IconClose className="inline-block h-4 w-4 align-[-3px]" /> {t('cx.set.off')}</>}</span>
            </li>
          ))}
        </ul>
      </Card>

      <Card className="space-y-2">
        <p className="font-bold">🔔 {t('cx.set.notices')}</p>
        {notices === null ? <Loading list />
          : notices.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('cx.set.noNotices')}</p> : (
            <ul className="divide-y divide-slate-100 text-sm dark:divide-slate-800">
              {notices.map((n) => (
                <li key={n.id} className="py-1.5">
                  <p className={n.unread ? 'font-bold' : ''}>{n.body}</p>
                  <p className={`text-[11px] ${ui.muted}`}>{new Date(n.at).toLocaleString(lang, { dateStyle: 'medium', timeStyle: 'short' })}</p>
                </li>
              ))}
            </ul>
          )}
      </Card>

      <Card className="space-y-2">
        <p className="font-bold">📱 {t('cx.set.qr')}</p>
        {!payQr ? <p className={`text-sm ${ui.muted}`}>{t('cx.set.noQr')}</p>
          : qrUrl ? (
            <div className="text-center">
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src={qrUrl} alt={t('cx.set.qr')} className="mx-auto max-h-64 rounded-xl bg-white p-2" />
              {payQrNote && <p className="mt-1 text-sm font-semibold">{payQrNote}</p>}
              <p className={`mt-1 text-xs ${ui.muted}`}>{t('cx.set.qrHint')}</p>
            </div>
          ) : <p className={`text-sm ${ui.muted}`}>{online ? t('common.wait') : t('cx.set.qrOffline')}</p>}
        <input value={note} onChange={(e) => setNote(e.target.value)} placeholder={t('cx.set.qrNote')} maxLength={120} className={ui.input} />
        <label className={`${ui.btnPrimary} w-full cursor-pointer text-center ${!online || busy ? 'pointer-events-none opacity-50' : ''}`}>
          {busy ? t('common.wait') : `📷 ${t('cx.set.qrUpload')}`}
          <input type="file" accept="image/*" className="hidden" disabled={!online || busy}
            onChange={(e) => { const f = e.target.files?.[0] ?? null; e.target.value = ''; if (f) void saveQr(f); }} />
        </label>
        {ownQr && (
          <div className="grid grid-cols-2 gap-2">
            <button type="button" onClick={() => void saveQr(null)} disabled={!online || busy} className={ui.btnGhost}>{t('prod.save')}</button>
            <button type="button" onClick={removeQr} disabled={!online || busy} className={ui.btnGhost}>🗑️ {t('cx.set.qrRemove')}</button>
          </div>
        )}
        {qrMsg && <p className={`text-sm font-semibold ${qrMsg.ok ? 'text-emerald-600 dark:text-emerald-400' : 'text-red-600 dark:text-red-400'}`}>{qrMsg.text}</p>}
      </Card>

      <Card className="space-y-2">
        <p className="font-bold">🌐 {t('cx.set.lang')}</p>
        <RegionSelectors stacked />
      </Card>

      <Card className="space-y-2">
        <p className="font-bold">📋 {t('cx.set.reports')}</p>
        {liqs === null ? (
          <button type="button" onClick={loadLiqs} disabled={!online} className={ui.btnGhost}>{t('cx.set.loadReports')}</button>
        ) : liqs.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('cx.set.noReports')}</p> : (
          <ul className="divide-y divide-slate-100 text-sm dark:divide-slate-800">
            {liqs.map((l) => (
              <li key={l.id} className="py-1.5">
                {/* Al tocar una liquidación se abre su detalle */}
                <button type="button" onClick={() => setOpenLiq((x) => (x === l.id ? null : l.id))} className="w-full cursor-pointer text-start">
                  <div className="flex justify-between"><span className={ui.muted}>{new Date(l.created_at).toLocaleString(lang, { dateStyle: 'medium', timeStyle: 'short' })}</span><b>{fmt(Number(l.closing))} {openLiq === l.id ? <IconChevronUp className={EN_LINEA} /> : <IconChevronDown className={EN_LINEA} />}</b></div>
                  <p className={`text-[11px] ${Number(l.difference) < 0 ? 'text-red-600 dark:text-red-400' : ui.muted}`}>
                    {t('liq.lineSummary', { expected: fmt(Number(l.expected)), counted: fmt(Number(l.counted)), diff: fmt(Number(l.difference)) })}
                  </p>
                </button>
                {openLiq === l.id && (
                  <ul className="mt-2 divide-y divide-slate-100 rounded-xl bg-slate-50 px-3 dark:divide-slate-800 dark:bg-slate-800/50">
                    {([
                      [t('cx.sum.prev'), Number(l.opening ?? 0)],
                      [t('cx.sum.collected'), Number(l.collected_cash ?? 0) + Number(l.collected_digital ?? 0)],
                      [t('cx.sum.lent'), Number(l.lent ?? 0)],
                      [t('cx.sum.expenses'), Number(l.collector_expenses ?? 0) + Number(l.op_expenses ?? 0)],
                      [t('liq.expected'), Number(l.expected)],
                      [t('liq.counted'), Number(l.counted)],
                      [t('liq.diff'), Number(l.difference)],
                      [t('cx.sum.current'), Number(l.closing)],
                    ] as [string, number][]).map(([label, v]) => (
                      <li key={label} className="flex justify-between py-1.5">
                        <span className={ui.muted}>{label}</span>
                        <b className={label === t('liq.diff') && v < 0 ? 'text-red-600 dark:text-red-400' : 'text-blue-700 dark:text-blue-300'}>{fmt(v)}</b>
                      </li>
                    ))}
                    {l.notes && <li className={`py-1.5 text-xs ${ui.muted}`}>{l.notes}</li>}
                  </ul>
                )}
              </li>
            ))}
          </ul>
        )}
      </Card>

      <Card className="space-y-2">
        <p className="font-bold">📲 {t('cx.set.prefs')}</p>
        <label className="flex items-center justify-between gap-3 text-sm">
          <span>{t('cx.set.geo')}</span>
          <input type="checkbox" checked={geoOn} onChange={(e) => onGeo(e.target.checked)} className="h-5 w-5" />
        </label>
      </Card>
    </div>
  );
}
