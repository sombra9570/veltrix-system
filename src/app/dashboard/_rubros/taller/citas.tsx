'use client';
// Taller: agenda de citas por día. Al llegar el cliente, la cita se recibe y abre la orden con sus datos.
// Arriba, las citas que los clientes pidieron en línea (enlace/QR de la sucursal): se confirman o rechazan
// (permiso workshop.booking) y el aviso al cliente sale por WhatsApp. La agenda pide workshop.appointments.
import { useCallback, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { useLoadOnOpen } from '../../_nucleo/datos/sync';
import { isoDay } from '../../_nucleo/interfaz/sheet';
import { openWa, woError, type Appointment } from './tipos';

const day = (iso: string, n: number) => { const d = new Date(`${iso}T12:00`); d.setDate(d.getDate() + n); return isoDay(d); };

type Requested = { id: string; customer: string; phone: string | null; vehicle: string | null; reason: string | null; at: string; requested_at: string };

export function WorkshopAppointments({ branchId, canAgenda, canBooking, canReceive, onReceive, flash }: {
  branchId: string; canAgenda: boolean; canBooking: boolean; canReceive: boolean; onReceive: (a: Appointment) => void; flash: (ok: boolean, text: string) => void;
}) {
  const { t, lang } = useT();
  const [requested, setRequested] = useState<Requested[]>([]);
  const [date, setDate] = useState(() => isoDay(new Date()));
  const [list, setList] = useState<Appointment[] | null>(null);
  const [form, setForm] = useState<{ id: string | null; name: string; phone: string; vehicle: string; time: string; reason: string } | null>(null);
  const [busy, setBusy] = useState(false);

  const load = useCallback(async () => {
    try {
      const [day, req] = await Promise.all([
        canAgenda ? rpc<Appointment[]>('wo_appointments', { p_branch: branchId, p_from: date, p_to: date }) : Promise.resolve([]),
        canBooking ? rpc<Requested[]>('wo_booking_pending', { p_branch: branchId }) : Promise.resolve([]),
      ]);
      setList(day); setRequested(req);
    } catch (e) { flash(false, woError((e as Error).message, t)); }
  }, [branchId, date, canAgenda, canBooking, flash, t]);
  // Cita pedida en línea: el WhatsApp se abre en el toque y después se registra la respuesta
  const decide = async (r: Requested, accept: boolean) => {
    const when = new Date(r.at).toLocaleString(lang, { dateStyle: 'full', timeStyle: 'short' });
    openWa(r.phone, [t('shop.waHelloName', { name: r.customer }), t(accept ? 'bk.waOk' : 'bk.waNo', { date: when })].join('\n'));
    try { await rpc('wo_booking_decide', { p_id: r.id, p_accept: accept }); flash(true, t(accept ? 'bk.confirmed' : 'bk.rejected')); await load(); }
    catch (e) { flash(false, woError((e as Error).message, t)); }
  };
  useLoadOnOpen(load);

  const save = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!form) return;
    setBusy(true);
    try {
      await rpc('wo_appointment_save', {
        p_id: form.id, p_branch: branchId, p_customer: null, p_asset: null, p_name: form.name, p_phone: form.phone,
        p_vehicle: form.vehicle, p_at: new Date(`${date}T${form.time}`).toISOString(), p_reason: form.reason,
      });
      setForm(null); flash(true, t('shop.ap.saved')); await load();
    } catch (err) { flash(false, woError((err as Error).message, t)); } finally { setBusy(false); }
  };
  const setStatus = async (id: string, status: 'cancelled' | 'no_show') => {
    try { await rpc('wo_appointment_set', { p_id: id, p_status: status }); await load(); }
    catch (e) { flash(false, woError((e as Error).message, t)); }
  };
  const hour = (iso: string) => new Date(iso).toLocaleTimeString(lang, { hour: '2-digit', minute: '2-digit' });
  // Recordatorio de la cita por WhatsApp
  const remind = (a: Appointment) => openWa(a.phone, [t('shop.waHelloName', { name: a.customer }),
    t('shop.ap.waText', { date: new Date(a.at).toLocaleString(lang, { dateStyle: 'full', timeStyle: 'short' }) }),
    a.reason ? `📝 ${a.reason}` : ''].filter(Boolean).join('\n'));

  return (
    <div className="space-y-4">
      {canBooking && requested.length > 0 && (
        <Card className="space-y-2 !border-amber-300 dark:!border-amber-500/40">
          <h3 className="font-bold">🌐 {t('bk.pending', { n: requested.length })}</h3>
          <ul className="space-y-2">
            {requested.map((r) => (
              <li key={r.id} className="space-y-1.5 rounded-xl bg-amber-50 p-3 dark:bg-amber-500/10">
                <p className="font-bold">{new Date(r.at).toLocaleString(lang, { weekday: 'short', day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' })} · {r.customer}</p>
                <p className={`text-xs ${ui.muted}`}>{[r.vehicle, r.phone].filter(Boolean).join(' · ')}</p>
                {r.reason && <p className="text-sm">{r.reason}</p>}
                <div className="flex flex-wrap gap-2">
                  <button type="button" onClick={() => void decide(r, true)} className={`${ui.btnPrimary} !py-1.5 text-xs`}>✅ {t('bk.confirm')}</button>
                  <button type="button" onClick={() => void decide(r, false)} className="px-2 text-xs font-semibold text-red-600 cursor-pointer dark:text-red-400">{t('bk.reject')}</button>
                </div>
              </li>
            ))}
          </ul>
        </Card>
      )}
      {canAgenda && <>
      <Card className="space-y-3">
        <div className="grid grid-cols-[auto_1fr_auto] items-center gap-2">
          <button type="button" onClick={() => setDate(day(date, -1))} aria-label={t('shop.ap.prev')} className={`${ui.btnGhost} !px-3`}>‹</button>
          <input type="date" value={date} onChange={(e) => e.target.value && setDate(e.target.value)} className={`${ui.input} text-center`} />
          <button type="button" onClick={() => setDate(day(date, 1))} aria-label={t('shop.ap.next')} className={`${ui.btnGhost} !px-3`}>›</button>
        </div>
        {!form && <button type="button" onClick={() => setForm({ id: null, name: '', phone: '', vehicle: '', time: '09:00', reason: '' })} className={`${ui.btnPrimary} w-full`}>+ {t('shop.ap.new')}</button>}
        {form && (
          <form onSubmit={save} className="grid gap-2 sm:grid-cols-2">
            <input required value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} placeholder={t('cust.name')} className={ui.input} />
            <input type="tel" value={form.phone} onChange={(e) => setForm({ ...form, phone: e.target.value })} placeholder={t('cust.phone')} className={ui.input} />
            <input value={form.vehicle} onChange={(e) => setForm({ ...form, vehicle: e.target.value })} placeholder={t('shop.ap.vehicle')} className={ui.input} />
            <input required type="time" value={form.time} onChange={(e) => setForm({ ...form, time: e.target.value })} aria-label={t('shop.ap.time')} className={ui.input} />
            <input value={form.reason} onChange={(e) => setForm({ ...form, reason: e.target.value })} placeholder={t('shop.ap.reason')} className={`${ui.input} sm:col-span-2`} />
            <div className="grid grid-cols-2 gap-2 sm:col-span-2">
              <button type="button" onClick={() => setForm(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
              <button type="submit" disabled={busy} className={ui.btnPrimary}>{busy ? t('common.wait') : t('prod.save')}</button>
            </div>
          </form>
        )}
      </Card>

      {list === null ? null : list.length === 0 ? <Card><p className={`text-sm ${ui.muted}`}>{t('shop.ap.empty')}</p></Card> : (
        <ul className="space-y-2">
          {list.map((a) => (
            <li key={a.id}>
              <Card className="space-y-2 !p-4">
                <div className="flex items-start justify-between gap-2">
                  <div className="min-w-0">
                    <p className="truncate font-bold"><span className="text-blue-700 dark:text-blue-300">{hour(a.at)}</span> · {a.customer}</p>
                    <p className={`truncate text-xs ${ui.muted}`}>{[a.vehicle, a.phone].filter(Boolean).join(' · ')}</p>
                    {a.reason && <p className="text-sm">{a.reason}</p>}
                  </div>
                  <span className="shrink-0 rounded-full bg-slate-100 px-2 py-0.5 text-[11px] font-bold dark:bg-slate-800">{t(`shop.ap.s.${a.status}` as DictKey)}</span>
                </div>
                {a.status === 'scheduled' && (
                  <div className="flex flex-wrap gap-2">
                    {canReceive && <button type="button" onClick={() => onReceive(a)} className={`${ui.btnPrimary} !py-1.5 text-xs`}>🔧 {t('shop.ap.receive')}</button>}
                    {a.phone && <button type="button" onClick={() => remind(a)} className={`${ui.btnGhost} !py-1.5 text-xs`}>💬 {t('shop.ap.remind')}</button>}
                    <button type="button" onClick={() => setForm({ id: a.id, name: a.customer, phone: a.phone ?? '', vehicle: a.vehicle ?? '', reason: a.reason ?? '',
                      time: new Date(a.at).toTimeString().slice(0, 5) })} className={`${ui.btnGhost} !py-1.5 text-xs`}>✏️ {t('prod.edit')}</button>
                    <button type="button" onClick={() => setStatus(a.id, 'no_show')} className={`${ui.btnGhost} !py-1.5 text-xs`}>{t('shop.ap.noShow')}</button>
                    <button type="button" onClick={() => setStatus(a.id, 'cancelled')} className="px-2 text-xs font-semibold text-red-600 cursor-pointer dark:text-red-400">{t('shop.ap.cancel')}</button>
                  </div>
                )}
              </Card>
            </li>
          ))}
        </ul>
      )}
      </>}
    </div>
  );
}
