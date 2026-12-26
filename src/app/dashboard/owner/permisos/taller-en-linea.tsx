'use client';
// Permisos (dueño): ajustes del taller y servicio técnico que ve el cliente.
//  - Citas en línea, por sucursal: se activan o no, días y horario, cada cuánto hay turno, cuántos clientes por turno
//    y con cuántos días de anticipación. Con el enlace y el QR para compartir. Recepción las confirma (permiso workshop.booking).
//  - Enlace de reseña, por empresa: si el cliente califica 4 o 5 en la encuesta, se le muestra para dejar su reseña.
// La base valida todo (set_branch_booking, set_company_review); vacío = no se ofrece.
import { useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { woError } from '../../_rubros/taller/tipos';
import { downloadQr } from '../../_nucleo/interfaz/qr-image';
import { copyText, publicUrl } from '../../../copy';
import { Toggle } from './toggle';

type Booking = {
  id: string; name: string; company: string; enabled: boolean; token: string | null; days: number[];
  open_at: string; close_at: string; slot_minutes: number; per_slot: number; days_ahead: number;
};
type Review = { id: string; name: string; review_url: string | null };
type Num = 'slot_minutes' | 'per_slot' | 'days_ahead';
const NUMS: { k: Num; label: DictKey; max: number }[] = [
  { k: 'slot_minutes', label: 'bk.slot', max: 240 }, { k: 'per_slot', label: 'bk.perSlot', max: 20 }, { k: 'days_ahead', label: 'bk.ahead', max: 60 },
];
const WEEK = [1, 2, 3, 4, 5, 6, 0];
export const bookingLink = (token: string) => publicUrl(`/taller/citas/${token}`);

export function WorkshopOnlineSettings({ orgId }: { orgId: string }) {
  const { t, lang } = useT();
  const [booking, setBooking] = useState<Booking[] | null>(null);
  const [reviews, setReviews] = useState<Review[] | null>(null);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');
  const [copied, setCopied] = useState<string | null>(null);
  useEffect(() => {
    rpc<Booking[]>('branch_booking', { p_org: orgId }).then((r) => setBooking(r ?? [])).catch(() => setBooking(null));
    rpc<Review[]>('company_review', { p_org: orgId }).then((r) => setReviews(r ?? [])).catch(() => setReviews(null));
  }, [orgId]);

  const save = async (b: Booking, patch: Partial<Booking>) => {
    const n = { ...b, ...patch };
    setBusy(true); setErr('');
    try {
      setBooking(await rpc<Booking[]>('set_branch_booking', { p_branch: b.id, p_enabled: n.enabled, p_days: n.days, p_open: n.open_at, p_close: n.close_at,
        p_slot_minutes: n.slot_minutes, p_per_slot: n.per_slot, p_days_ahead: n.days_ahead }));
    } catch (e) { setErr(woError((e as Error).message, t)); } finally { setBusy(false); }
  };
  const saveReview = async (c: Review, v: string) => {
    if (v.trim() === (c.review_url ?? '')) return;
    setBusy(true); setErr('');
    try { setReviews(await rpc<Review[]>('set_company_review', { p_company: c.id, p_url: v.trim() || null })); }
    catch (e) { setErr(woError((e as Error).message, t)); } finally { setBusy(false); }
  };
  const dayName = (d: number) => new Date(2026, 1, 1 + d).toLocaleDateString(lang, { weekday: 'short' }); // 1 feb 2026 = domingo

  return (
    <>
      {booking && booking.length > 0 && (
        <Card className="space-y-3">
          <div>
            <h2 className="font-bold">🌐 {t('bk.title')}</h2>
            <p className={`text-xs ${ui.muted}`}>{t('bk.hint')}</p>
          </div>
          <ul className="divide-y divide-slate-200 dark:divide-slate-800">
            {booking.map((b) => (
              <li key={b.id} className="space-y-2.5 py-2.5">
                <div className="flex items-center justify-between gap-3">
                  <span className="min-w-0 truncate text-sm font-semibold">{booking.length > 1 ? `${b.name} · ${b.company}` : t('bk.on')}</span>
                  <Toggle on={b.enabled} disabled={busy} label={t('bk.on')} onChange={(v) => save(b, { enabled: v })} />
                </div>
                {b.enabled && <>
                  <div className="grid grid-cols-7 gap-1" role="group" aria-label={t('bk.days')}>
                    {WEEK.map((d) => {
                      const on = b.days.includes(d);
                      return (
                        <button key={d} type="button" aria-pressed={on} disabled={busy || (on && b.days.length === 1)}
                          onClick={() => save(b, { days: on ? b.days.filter((x) => x !== d) : [...b.days, d] })}
                          className={`rounded-lg py-1.5 text-[11px] font-bold capitalize cursor-pointer disabled:cursor-default ${on ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
                          {dayName(d)}
                        </button>
                      );
                    })}
                  </div>
                  <div className="grid grid-cols-2 gap-2">
                    {(['open_at', 'close_at'] as const).map((f) => (
                      <label key={f} className="flex items-center justify-between gap-2 rounded-xl border border-slate-200 p-2.5 dark:border-slate-800">
                        <span className="text-xs font-semibold">{t(f === 'open_at' ? 'bk.open' : 'bk.close')}</span>
                        <input key={`${b.id}-${f}-${b[f]}`} type="time" defaultValue={b[f]} disabled={busy} aria-label={t(f === 'open_at' ? 'bk.open' : 'bk.close')}
                          onBlur={(e) => e.target.value && e.target.value !== b[f] && save(b, { [f]: e.target.value })} className={`${ui.input} !w-28 !py-1.5`} />
                      </label>
                    ))}
                    {NUMS.map(({ k, label, max }) => (
                      <label key={k} className="flex items-center justify-between gap-2 rounded-xl border border-slate-200 p-2.5 dark:border-slate-800">
                        <span className="text-xs font-semibold">{t(label)}</span>
                        <input key={`${b.id}-${k}-${b[k]}`} inputMode="numeric" maxLength={3} defaultValue={b[k]} disabled={busy} aria-label={t(label)}
                          onChange={(e) => { e.target.value = e.target.value.replace(/\D/g, ''); }}
                          onBlur={(e) => { const n = Number(e.target.value); if (n && n !== b[k] && n <= max) void save(b, { [k]: n }); }}
                          className={`${ui.input} !w-16 !py-1.5 text-right`} />
                      </label>
                    ))}
                  </div>
                  {b.token && (
                    <div className="flex flex-wrap gap-2">
                      <button type="button" onClick={async () => { if (await copyText(bookingLink(b.token!))) { setCopied(b.id); setTimeout(() => setCopied(null), 2000); } }}
                        className={`${ui.btnGhost} !py-1.5 text-xs`}>🔗 {copied === b.id ? t('bk.copied') : t('bk.copy')}</button>
                      <button type="button" onClick={() => void downloadQr(bookingLink(b.token!), t('bk.qrLabel'), `citas-${b.name}.png`)}
                        className={`${ui.btnGhost} !py-1.5 text-xs`}>⬇️ {t('bk.qr')}</button>
                    </div>
                  )}
                </>}
              </li>
            ))}
          </ul>
        </Card>
      )}

      {reviews && reviews.length > 0 && (
        <Card className="space-y-3">
          <div>
            <h2 className="font-bold">⭐ {t('rv.title')}</h2>
            <p className={`text-xs ${ui.muted}`}>{t('rv.hint')}</p>
          </div>
          {reviews.map((c) => (
            <label key={c.id} className="block space-y-1">
              {reviews.length > 1 && <span className="text-sm font-semibold">{c.name}</span>}
              <input key={`${c.id}-${c.review_url ?? ''}`} type="url" inputMode="url" maxLength={300} defaultValue={c.review_url ?? ''} disabled={busy}
                placeholder="https://g.page/r/…/review" aria-label={t('rv.title')} onBlur={(e) => saveReview(c, e.target.value)} className={ui.input} />
            </label>
          ))}
        </Card>
      )}
      {err && <p className="text-sm font-semibold text-red-600 dark:text-red-400" role="alert">{err}</p>}
    </>
  );
}
