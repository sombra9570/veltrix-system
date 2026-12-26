'use client';
// Página pública de citas del taller o servicio técnico (enlace/QR de la sucursal). El cliente elige día y hora entre
// los turnos libres, deja su nombre, teléfono y motivo, y la cita queda pedida hasta que recepción la confirme por WhatsApp.
// No necesita cuenta. Los turnos y los límites los decide la base (wo_booking_public, wo_booking_request).
import { useCallback, useMemo, useState } from 'react';
import { supabase } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { Spinner } from '../../../spinner';
import { useLoadOnOpen } from '../../../../lib/hooks';

type Info = { business: string; branch: string; address: string | null; tz: string; profile: 'automotive' | 'devices' | 'general'; slots: string[] };
const ERR: Record<string, DictKey> = {
  BOOKING_SLOT: 'bk.e.slot', BOOKING_PHONE: 'bk.e.phone', BOOKING_NAME: 'bk.e.name', BOOKING_LIMIT: 'bk.e.limit', BOOKING_OFF: 'bk.e.off', BOOKING_TEXT: 'bk.e.text',
};

export function PedirCita({ token }: { token: string }) {
  const { t, lang } = useT();
  const [info, setInfo] = useState<Info | null | undefined>(undefined);
  const [day, setDay] = useState<string | null>(null);
  const [slot, setSlot] = useState<string | null>(null);
  const [form, setForm] = useState({ name: '', phone: '', vehicle: '', reason: '' });
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');
  const [done, setDone] = useState<string | null>(null);

  const load = useCallback(async () => {
    const { data } = await supabase.rpc('wo_booking_public', { p_token: token });
    setInfo((data as Info | null) ?? null);
  }, [token]);
  useLoadOnOpen(load);

  // Turnos agrupados por día, en la hora de la sucursal
  const days = useMemo(() => {
    const m = new Map<string, string[]>();
    for (const s of info?.slots ?? []) {
      const k = new Date(s).toLocaleDateString('en-CA', { timeZone: info!.tz });
      m.set(k, [...(m.get(k) ?? []), s]);
    }
    return [...m.entries()];
  }, [info]);
  const current = day ?? days[0]?.[0] ?? null;
  const hour = (s: string) => new Date(s).toLocaleTimeString(lang, { hour: '2-digit', minute: '2-digit', timeZone: info?.tz });
  const dayLabel = (k: string) => new Date(`${k}T12:00`).toLocaleDateString(lang, { weekday: 'short', day: 'numeric', month: 'short' });

  const send = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!slot) return;
    setBusy(true); setErr('');
    const { error } = await supabase.rpc('wo_booking_request', { p_token: token, p_slot: slot, p_name: form.name, p_phone: form.phone,
      p_vehicle: form.vehicle || null, p_reason: form.reason || null });
    setBusy(false);
    if (error) {
      const k = Object.keys(ERR).find((x) => error.message.includes(x));
      setErr(t(k ? ERR[k] : 'err.generic'));
      if (k === 'BOOKING_SLOT') { setSlot(null); await load(); }
      return;
    }
    setDone(slot);
  };

  if (info === undefined) return <div className="grid min-h-dvh place-items-center bg-slate-50 dark:bg-slate-950"><Spinner /></div>;
  if (info === null) return <div className="grid min-h-dvh place-items-center bg-slate-50 p-6 text-center dark:bg-slate-950"><p className={ui.muted}>{t('bk.e.off')}</p></div>;
  const devices = info.profile === 'devices';

  return (
    <main className="min-h-dvh bg-slate-50 px-4 py-6 text-slate-900 dark:bg-slate-950 dark:text-slate-100">
      <div className="mx-auto max-w-md space-y-4">
        <header className="text-center">
          <h1 className="text-xl font-extrabold">{info.business}</h1>
          <p className={`text-sm ${ui.muted}`}>{[info.branch, info.address].filter(Boolean).join(' · ')}</p>
        </header>

        {done ? (
          <section className={`space-y-2 rounded-2xl p-5 text-center ${ui.card}`}>
            <p className="text-3xl">✅</p>
            <p className="font-bold">{t('bk.pub.sent')}</p>
            <p className="text-sm">{new Date(done).toLocaleString(lang, { dateStyle: 'full', timeStyle: 'short', timeZone: info.tz })}</p>
            <p className={`text-sm ${ui.muted}`}>{t('bk.pub.wait')}</p>
          </section>
        ) : days.length === 0 ? (
          <section className={`rounded-2xl p-5 text-center ${ui.card}`}><p className={ui.muted}>{t('bk.pub.none')}</p></section>
        ) : (
          <form onSubmit={send} className={`space-y-3 rounded-2xl p-4 ${ui.card}`}>
            <h2 className="font-bold">📅 {t('bk.pub.pick')}</h2>
            <div className="flex gap-1.5 overflow-x-auto pb-1">
              {days.map(([k]) => (
                <button key={k} type="button" onClick={() => { setDay(k); setSlot(null); }}
                  className={`shrink-0 rounded-xl px-3 py-2 text-xs font-bold capitalize cursor-pointer ${current === k ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
                  {dayLabel(k)}
                </button>
              ))}
            </div>
            <div className="grid grid-cols-4 gap-1.5" role="radiogroup" aria-label={t('bk.pub.pick')}>
              {(days.find(([k]) => k === current)?.[1] ?? []).map((s) => (
                <button key={s} type="button" role="radio" aria-checked={slot === s} onClick={() => setSlot(s)}
                  className={`rounded-xl py-2 text-sm font-semibold cursor-pointer ${slot === s ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
                  {hour(s)}
                </button>
              ))}
            </div>
            {slot && <>
              <input required minLength={2} maxLength={80} value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} placeholder={t('cust.name')} autoComplete="name" className={ui.input} />
              <input required type="tel" maxLength={20} value={form.phone} onChange={(e) => setForm({ ...form, phone: e.target.value })} placeholder={t('bk.pub.phone')} autoComplete="tel" className={ui.input} />
              <input maxLength={80} value={form.vehicle} onChange={(e) => setForm({ ...form, vehicle: e.target.value })} placeholder={t(devices ? 'bk.pub.device' : 'bk.pub.vehicle')} className={ui.input} />
              <textarea rows={2} maxLength={300} value={form.reason} onChange={(e) => setForm({ ...form, reason: e.target.value })} placeholder={t('shop.ap.reason')} className={ui.input} />
              {err && <p className="text-sm font-semibold text-red-600 dark:text-red-400" role="alert">{err}</p>}
              <button type="submit" disabled={busy} className={`${ui.btnPrimary} w-full`}>{busy ? t('common.wait') : t('bk.pub.send')}</button>
            </>}
          </form>
        )}
      </div>
    </main>
  );
}
