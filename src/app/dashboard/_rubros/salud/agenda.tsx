'use client';
// Salud: agenda de un día por profesional. Cada cita muestra su servicio, su consultorio, las alergias y alertas del paciente
// y si su nota de historia está abierta o cerrada. Acciones, cada una con su permiso: agendar (con los horarios libres del
// servicio), mover, cancelar, marcar que llegó o que no vino, abrir la nota de la consulta y cobrar. La lista de espera del
// día va al final.
import { useDelNavegador } from '../../../../lib/hooks';
import { useCallback, useEffect, useMemo, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { Loading } from '../../_nucleo/interfaz/fit';
import { whatsappLink } from '../../_nucleo/datos/format';
import { dayIn, hourIn, instantIn, plusDays } from '../../_nucleo/datos/fechas';
import { CobroEnCaja } from '../../_nucleo/ventas/cobro-en-caja';
import { PatientPicker, type Picked } from './pacientes';
import { Cobro } from './cobro';
import { clError, staffFor, statusTone, type Appointment, type Day, type ScreenProps, type Setup, type Slot, type Waiting } from './tipos';

type BookForm = { patient: Picked; date: string; time: string; product: string; staff: string; room: string; note: string; waitlist: string | null };
type WaitForm = { patient: Picked; product: string; staff: string; from: string; to: string; note: string };

export function Agenda({ branch, setup, onOpen, onChanged, flash, fmt, soloLectura }: ScreenProps & { setup: Setup; onOpen: (id: string, appointment?: string | null) => void }) {
  const { t } = useT();
  const p = branch.perms;
  const tz = branch.timezone;
  const [date, setDate] = useState(branch.today);
  const [day, setDay] = useState<{ date: string; data: Day | null; err: string } | null>(null);
  const [sel, setSel] = useState<string | null>(null);
  const [book, setBook] = useState<BookForm | null>(null);
  const [wait, setWait] = useState<WaitForm | null>(null);
  const [busy, setBusy] = useState(false);
  const edit = !soloLectura;

  const load = useCallback(() => {
    rpc<Day>('cl_day', { p_branch: branch.id, p_date: date })
      .then((data) => setDay({ date, data, err: '' }))
      .catch((e) => setDay({ date, data: null, err: clError((e as Error).message, t) }));
  }, [branch.id, date, t]);
  useEffect(() => { load(); }, [load]);

  const run = async (fn: () => Promise<unknown>, ok: string, after?: () => void) => {
    setBusy(true);
    try { await fn(); flash(true, ok); after?.(); load(); onChanged(); }
    catch (e) { flash(false, clError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  const d = day?.date === date ? day.data : undefined;
  const staffName = useMemo(() => new Map(setup.staff.map((s) => [s.id, s.name])), [setup.staff]);
  // Una columna por profesional: los que atienden ese día o tienen citas (el profesional sin "ver toda la agenda", solo él)
  const columns = useMemo(() => {
    if (!d) return [];
    const ids = new Set<string>();
    d.hours.forEach((h) => ids.add(h.user_id));
    d.appointments.forEach((a) => ids.add(a.staff_id));
    return [...ids].filter((id) => branch.all || id === branch.me)
      .map((id) => ({ id, name: staffName.get(id) ?? d.appointments.find((a) => a.staff_id === id)?.staff ?? '' }))
      .sort((a, b) => a.name.localeCompare(b.name));
  }, [d, branch.all, branch.me, staffName]);
  const appt = d?.appointments.find((a) => a.id === sel) ?? null;

  const newBook = (w?: Waiting): BookForm => ({
    patient: w ? { id: w.customer_id, name: w.customer, phone: w.phone ?? '' } : { id: null, name: '', phone: '' },
    date, time: w?.from ?? '', note: w?.note ?? '', waitlist: w?.id ?? null, product: w?.product_id ?? '', staff: w?.staff_id ?? (branch.all ? '' : branch.me), room: '',
  });

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center gap-2">
        <button type="button" onClick={() => { setDate(plusDays(date, -1)); setSel(null); }} className={`${ui.btnGhost} !px-3`} aria-label={t('cl.prevDay')}>‹</button>
        <input type="date" value={date} onChange={(e) => { if (e.target.value) { setDate(e.target.value); setSel(null); } }} aria-label={t('cl.date')} className={`${ui.input} !w-auto`} />
        <button type="button" onClick={() => { setDate(plusDays(date, 1)); setSel(null); }} className={`${ui.btnGhost} !px-3`} aria-label={t('cl.nextDay')}>›</button>
        {date !== branch.today && <button type="button" onClick={() => { setDate(branch.today); setSel(null); }} className={`${ui.btnGhost} text-sm`}>{t('cl.today')}</button>}
        {p['clinic.book'] && edit && !book && (
          <button type="button" disabled={setup.services.length === 0} onClick={() => setBook(newBook())} className={`${ui.btnPrimary} ml-auto`}>➕ {t('cl.newAppointment')}</button>
        )}
      </div>
      {p['clinic.book'] && setup.services.length === 0 && <p className={`text-sm ${ui.muted}`}>{t('cl.servicesFirst')}</p>}

      {book && <BookFormView form={book} setForm={setBook} branch={branch} setup={setup} busy={busy} flash={flash}
        onSave={(f) => void run(() => rpc('cl_book', {
          p_branch: branch.id, p_customer: f.patient.id, p_name: f.patient.id ? null : f.patient.name.trim(), p_phone: f.patient.id ? null : f.patient.phone.trim() || null,
          p_product: f.product, p_staff: f.staff, p_room: f.room || null, p_starts: instantIn(f.date, f.time, tz), p_note: f.note.trim() || null, p_waitlist: f.waitlist,
        }), t('cl.booked'), () => { setBook(null); if (f.date !== date) setDate(f.date); })} />}

      {appt && (
        <AppointmentPanel a={appt} branch={branch} setup={setup} busy={busy} run={run} flash={flash} fmt={fmt} edit={edit}
          onOpen={onOpen} onClose={() => setSel(null)} reload={() => { load(); onChanged(); }} />
      )}

      {d === undefined ? <Loading list /> : d === null ? (
        <Card><p className="text-sm text-red-600 dark:text-red-400">{day?.err}</p></Card>
      ) : columns.length === 0 ? (
        <Card><p className={`text-sm ${ui.muted}`}>{t('cl.noOneWorks')}</p></Card>
      ) : (
        <div className="grid gap-3 md:grid-cols-2 xl:grid-cols-3">
          {columns.map((c) => {
            const hours = d.hours.filter((h) => h.user_id === c.id);
            const off = d.time_off.filter((x) => x.user_id === c.id);
            const list = d.appointments.filter((a) => a.staff_id === c.id).sort((x, y) => x.starts_at.localeCompare(y.starts_at));
            return (
              <Card key={c.id} className="space-y-2 !p-3">
                <div>
                  <p className="font-bold">{c.name}</p>
                  <p className={`text-xs ${ui.muted}`}>{hours.length ? hours.map((h) => `${h.start}–${h.end}`).join(' · ') : t('cl.notWorking')}</p>
                  {off.map((x, k) => <p key={k} className="text-xs text-amber-700 dark:text-amber-300">⛔ {hourIn(x.from, tz)}–{dayIn(x.to, tz) === date ? hourIn(x.to, tz) : '…'}{x.note ? ` · ${x.note}` : ''}</p>)}
                </div>
                {list.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('cl.free')}</p> : list.map((a) => (
                  <button key={a.id} type="button" onClick={() => setSel(a.id)}
                    className={`block w-full rounded-xl border px-3 py-2 text-left text-sm ${sel === a.id ? 'border-blue-500' : 'border-slate-200 dark:border-slate-800'} ${a.status === 'cancelled' ? 'opacity-60' : ''}`}>
                    <span className="flex items-center justify-between gap-2">
                      <b>{hourIn(a.starts_at, tz)}–{hourIn(a.ends_at, tz)}</b>
                      <span className={`rounded-full px-2 py-0.5 text-xs font-bold ${statusTone[a.status]}`}>{t(`cl.st.${a.status}` as DictKey)}</span>
                    </span>
                    <span className="block truncate">{a.customer} · {a.service}</span>
                    <span className={`block text-xs ${ui.muted}`}>
                      {[a.room, a.allergies ? `⚠️ ${t('cl.allergies')}` : '', a.alerts ? `❗ ${t('cl.alerts')}` : '',
                        a.note_status ? `📋 ${t(a.note_status === 'closed' ? 'cl.noteClosed' : 'cl.noteDraft')}` : ''].filter(Boolean).join(' · ')}
                    </span>
                  </button>
                ))}
              </Card>
            );
          })}
        </div>
      )}

      {d?.waitlist && (
        <Card className="space-y-2">
          <div className="flex items-center justify-between gap-2">
            <h3 className="font-bold">⏳ {t('cl.waitlist')}</h3>
            {edit && !wait && <button type="button" onClick={() => setWait({ patient: { id: null, name: '', phone: '' }, product: '', staff: '', from: '08:00', to: '18:00', note: '' })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('cl.waitAdd')}</button>}
          </div>
          {wait && (
            <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
              <PatientPicker branchId={branch.id} value={wait.patient} onChange={(patient) => setWait({ ...wait, patient })} />
              <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
                <div className="col-span-2"><label className={ui.label}>{t('cl.service')}</label>
                  <select value={wait.product} onChange={(e) => setWait({ ...wait, product: e.target.value })} className={ui.input}>
                    <option value="">{t('cl.anyService')}</option>
                    {setup.services.map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}
                  </select></div>
                <div className="col-span-2"><label className={ui.label}>{t('cl.professional')}</label>
                  <select value={wait.staff} onChange={(e) => setWait({ ...wait, staff: e.target.value })} className={ui.input}>
                    <option value="">{t('cl.anyone')}</option>
                    {setup.staff.map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}
                  </select></div>
                <div><label className={ui.label}>{t('cl.from')}</label><input type="time" value={wait.from} onChange={(e) => setWait({ ...wait, from: e.target.value })} className={ui.input} /></div>
                <div><label className={ui.label}>{t('cl.to')}</label><input type="time" value={wait.to} onChange={(e) => setWait({ ...wait, to: e.target.value })} className={ui.input} /></div>
                <div className="col-span-2"><label className={ui.label}>{t('cl.note')}</label><input value={wait.note} maxLength={200} onChange={(e) => setWait({ ...wait, note: e.target.value })} className={ui.input} /></div>
              </div>
              <div className="flex gap-2">
                <button type="button" disabled={busy || (!wait.patient.id && wait.patient.name.trim().length < 2)} className={`${ui.btnPrimary} flex-1`}
                  onClick={() => void run(() => rpc('cl_waitlist_add', {
                    p_branch: branch.id, p_customer: wait.patient.id, p_name: wait.patient.id ? null : wait.patient.name.trim(), p_phone: wait.patient.id ? null : wait.patient.phone.trim() || null,
                    p_product: wait.product || null, p_staff: wait.staff || null, p_date: date, p_from: wait.from, p_to: wait.to, p_note: wait.note.trim() || null,
                  }), t('cl.waitAdded'), () => setWait(null))}>{busy ? t('common.wait') : t('prod.save')}</button>
                <button type="button" onClick={() => setWait(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
              </div>
            </div>
          )}
          {d.waitlist.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('cl.waitEmpty')}</p> : d.waitlist.map((w) => (
            <div key={w.id} className="flex flex-wrap items-center justify-between gap-2 text-sm">
              <span className="min-w-0"><b>{w.customer}</b> · {w.service ?? t('cl.anyService')} · {w.from}–{w.to}{w.staff_id ? ` · ${staffName.get(w.staff_id) ?? ''}` : ''}{w.note ? ` · ${w.note}` : ''}</span>
              <span className="flex items-center gap-2">
                {w.phone && <a href={whatsappLink(w.phone)} target="_blank" rel="noreferrer" aria-label={t('cl.whatsapp')} className="text-lg">💬</a>}
                {edit && p['clinic.book'] && <button type="button" onClick={() => setBook(newBook(w))} className={`${ui.btnGhost} !py-1 text-xs`}>{t('cl.bookNow')}</button>}
                {edit && <button type="button" disabled={busy} onClick={() => void run(() => rpc('cl_waitlist_remove', { p_id: w.id }), t('cl.removed'))} className={`${ui.btnGhost} !py-1 text-xs`}>{t('pos.removeItem')}</button>}
              </span>
            </div>
          ))}
        </Card>
      )}
    </div>
  );
}

function BookFormView({ form, setForm, branch, setup, busy, flash, onSave }: {
  form: BookForm; setForm: (f: BookForm | null) => void; branch: ScreenProps['branch']; setup: Setup; busy: boolean;
  flash: (ok: boolean, text: string) => void; onSave: (f: BookForm) => void;
}) {
  const { t } = useT();
  const [slots, setSlots] = useState<Slot[] | null>(null);
  const s = setup.services.find((x) => x.id === form.product);
  const staff = staffFor(s, setup, branch.all, branch.me);
  const rooms = setup.rooms.filter((x) => !s?.room_kind || x.kind === s.room_kind);
  const findSlots = () => {
    if (!form.product) return flash(false, t('cl.pickService'));
    setSlots(null);
    rpc<Slot[]>('cl_slots', { p_branch: branch.id, p_product: form.product, p_staff: form.staff || null, p_date: form.date })
      .then((x) => setSlots(x ?? []))
      .catch((e) => { setSlots([]); flash(false, clError((e as Error).message, t)); });
  };
  const ok = (form.patient.id || form.patient.name.trim().length >= 2) && /^\d{2}:\d{2}$/.test(form.time) && form.product && form.staff;
  return (
    <Card className="space-y-3">
      <h3 className="font-bold">➕ {t('cl.newAppointment')}</h3>
      <PatientPicker branchId={branch.id} value={form.patient} onChange={(patient) => setForm({ ...form, patient })} />
      <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
        <div className="col-span-2"><label className={ui.label}>{t('cl.service')}</label>
          <select value={form.product} onChange={(e) => { const ns = setup.services.find((x) => x.id === e.target.value); const st = staffFor(ns, setup, branch.all, branch.me); setForm({ ...form, product: e.target.value, staff: st.some((x) => x.id === form.staff) ? form.staff : st.length === 1 ? st[0].id : '', room: '' }); setSlots(null); }} className={ui.input}>
            <option value="">—</option>
            {setup.services.map((x) => <option key={x.id} value={x.id}>{x.name} · {x.duration} min</option>)}
          </select></div>
        <div><label className={ui.label}>{t('cl.professional')}</label>
          <select value={form.staff} onChange={(e) => { setForm({ ...form, staff: e.target.value }); setSlots(null); }} className={ui.input}>
            <option value="">—</option>
            {staff.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
          </select></div>
        <div><label className={ui.label}>{t('cl.room')}</label>
          <select value={form.room} onChange={(e) => setForm({ ...form, room: e.target.value })} className={ui.input}>
            <option value="">{t('cl.roomAuto')}</option>
            {rooms.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
          </select></div>
        <div><label className={ui.label}>{t('cl.date')}</label><input type="date" value={form.date} min={branch.today} onChange={(e) => { if (e.target.value) { setForm({ ...form, date: e.target.value }); setSlots(null); } }} className={ui.input} /></div>
        <div><label className={ui.label}>{t('cl.time')}</label><input type="time" value={form.time} onChange={(e) => setForm({ ...form, time: e.target.value })} className={ui.input} /></div>
        <div className="col-span-2 flex items-end"><button type="button" onClick={findSlots} className={`${ui.btnGhost} w-full text-sm`}>🕒 {t('cl.findSlots')}</button></div>
      </div>
      {slots && (slots.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('cl.noSlots')}</p> : (
        <div className="flex flex-wrap gap-1">
          {slots.map((x) => (
            <button key={`${x.starts_at}|${x.staff_id}`} type="button" onClick={() => setForm({ ...form, time: x.time, staff: x.staff_id })}
              className={`rounded-lg border px-2 py-1 text-xs ${form.time === x.time && form.staff === x.staff_id ? 'border-blue-500 bg-blue-500/10' : 'border-slate-300 dark:border-slate-700'}`}>
              {x.time}{form.staff ? '' : ` · ${setup.staff.find((y) => y.id === x.staff_id)?.name ?? ''}`}
            </button>
          ))}
        </div>
      ))}
      <div><label className={ui.label}>{t('cl.reasonForVisit')}</label><input value={form.note} maxLength={300} onChange={(e) => setForm({ ...form, note: e.target.value })} className={ui.input} /></div>
      <div className="flex gap-2">
        <button type="button" disabled={busy || !ok} onClick={() => onSave(form)} className={`${ui.btnPrimary} flex-1`}>{busy ? t('common.wait') : t('cl.book')}</button>
        <button type="button" onClick={() => setForm(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
      </div>
    </Card>
  );
}

function AppointmentPanel({ a, branch, setup, busy, run, flash, fmt, edit, onOpen, onClose, reload }: {
  a: Appointment; branch: ScreenProps['branch']; setup: Setup; busy: boolean;
  run: (fn: () => Promise<unknown>, ok: string, after?: () => void) => Promise<void>;
  flash: (ok: boolean, text: string) => void; fmt: (n: number) => string; edit: boolean;
  onOpen: (id: string, appointment?: string | null) => void; onClose: () => void; reload: () => void;
}) {
  const { t } = useT();
  const p = branch.perms;
  const tz = branch.timezone;
  const [mode, setMode] = useState<'move' | 'cancel' | 'checkout' | null>(null);
  const [moveTo, setMoveTo] = useState({ date: dayIn(a.starts_at, tz), time: hourIn(a.starts_at, tz) });
  const [reason, setReason] = useState('');
  const open = a.status === 'booked' || a.status === 'arrived';
  // Ya empezó (se lee en el navegador: la hora no se toma al dibujar)
  const started = useDelNavegador(() => new Date(a.starts_at).getTime() <= Date.now(), false);
  const canNote = (p['clinic.records'] && (a.staff_id === branch.me || p['clinic.records_all'])) && a.status !== 'cancelled' && a.status !== 'no_show';

  if (mode === 'checkout') {
    return <Cobro a={a} branch={branch} setup={setup} flash={flash} fmt={fmt} onCancel={() => setMode(null)} onDone={() => { setMode(null); reload(); }} />;
  }
  return (
    <Card className="space-y-3">
      <div className="flex items-start justify-between gap-2">
        <div className="min-w-0">
          <p className="font-bold">{a.customer} <span className={`ml-1 rounded-full px-2 py-0.5 text-xs ${statusTone[a.status]}`}>{t(`cl.st.${a.status}` as DictKey)}</span></p>
          <p className={`text-sm ${ui.muted}`}>{dayIn(a.starts_at, tz)} · {hourIn(a.starts_at, tz)}–{hourIn(a.ends_at, tz)}{a.phone ? ` · ${a.phone}` : ''}</p>
        </div>
        <button type="button" onClick={onClose} aria-label={t('common.back')} className={`${ui.btnGhost} !px-2 !py-1`}>✕</button>
      </div>
      {a.allergies && <p className="rounded-lg bg-amber-500/10 px-3 py-2 text-sm text-amber-800 dark:text-amber-200">⚠️ {t('cl.allergies')}: {a.allergies}</p>}
      {a.alerts && <p className="rounded-lg bg-red-500/10 px-3 py-2 text-sm text-red-800 dark:text-red-200">❗ {t('cl.alerts')}: {a.alerts}</p>}
      <div className="space-y-1 text-sm">
        <div className="flex justify-between gap-2">
          <span className="min-w-0">{a.service} · {a.staff}{a.room ? ` · ${a.room}` : ''}</span>
          <span>{fmt(a.price)}</span>
        </div>
        {Number(a.covered) > 0 && <div className="flex justify-between gap-2"><span>{t('cl.coveredByPlan')}</span><span>{fmt(a.covered)}</span></div>}
        {a.note && <p className={ui.muted}>📝 {a.note}</p>}
      </div>

      <div className="flex flex-wrap gap-2">
        {a.phone && <a href={whatsappLink(a.phone)} target="_blank" rel="noreferrer" className={`${ui.btnGhost} !py-1.5 text-sm`}>💬 {t('cl.whatsapp')}</a>}
        <button type="button" onClick={() => onOpen(a.customer_id)} className={`${ui.btnGhost} !py-1.5 text-sm`}>👤 {t('cl.patientFile')}</button>
        {canNote && <button type="button" onClick={() => onOpen(a.customer_id, a.id)} className={`${ui.btnGhost} !py-1.5 text-sm`}>📋 {t(a.note_status ? 'cl.openNote' : 'cl.writeNote')}</button>}
        {edit && a.status === 'booked' && p['clinic.checkin'] && (
          <button type="button" disabled={busy} onClick={() => void run(() => rpc('cl_arrive', { p_appointment: a.id }), t('cl.arrivedOk'))} className={`${ui.btnGhost} !py-1.5 text-sm`}>✅ {t('cl.arrive')}</button>
        )}
        {edit && a.status === 'booked' && started && p['clinic.no_show'] && (
          <button type="button" disabled={busy} onClick={() => { if (window.confirm(t('cl.noShowAsk', { name: a.customer }))) void run(() => rpc('cl_no_show', { p_appointment: a.id }), t('cl.noShowOk')); }} className={`${ui.btnGhost} !py-1.5 text-sm`}>🚫 {t('cl.noShow')}</button>
        )}
        {edit && open && p['clinic.checkout'] && <button type="button" onClick={() => setMode('checkout')} className={`${ui.btnPrimary} !py-1.5 text-sm`}>💵 {t('cl.checkout')}</button>}
        {edit && a.status === 'booked' && p['clinic.book'] && <button type="button" onClick={() => setMode(mode === 'move' ? null : 'move')} className={`${ui.btnGhost} !py-1.5 text-sm`}>🔁 {t('cl.move')}</button>}
        {edit && open && p['clinic.cancel'] && <button type="button" onClick={() => setMode(mode === 'cancel' ? null : 'cancel')} className={`${ui.btnGhost} !py-1.5 text-sm`}>✖ {t('cl.cancel')}</button>}
      </div>

      {mode === 'move' && (
        <div className="flex flex-wrap items-end gap-2">
          <div><label className={ui.label}>{t('cl.date')}</label><input type="date" value={moveTo.date} min={branch.today} onChange={(e) => e.target.value && setMoveTo({ ...moveTo, date: e.target.value })} className={ui.input} /></div>
          <div><label className={ui.label}>{t('cl.time')}</label><input type="time" value={moveTo.time} onChange={(e) => setMoveTo({ ...moveTo, time: e.target.value })} className={ui.input} /></div>
          <button type="button" disabled={busy || !moveTo.time} onClick={() => void run(() => rpc('cl_move', { p_appointment: a.id, p_starts: instantIn(moveTo.date, moveTo.time, tz) }), t('cl.moved'), () => setMode(null))} className={ui.btnPrimary}>{t('cl.move')}</button>
        </div>
      )}
      {mode === 'cancel' && (
        <div className="space-y-2">
          <input value={reason} maxLength={200} placeholder={t('cl.cancelReason')} aria-label={t('cl.cancelReason')} onChange={(e) => setReason(e.target.value)} className={ui.input} />
          <button type="button" disabled={busy} className={ui.btnPrimary}
            onClick={() => void run(() => rpc('cl_cancel', { p_appointment: a.id, p_reason: reason.trim() || null }), t('cl.cancelled'), () => { setMode(null); onClose(); })}>{t('cl.cancelConfirm')}</button>
        </div>
      )}
      {a.status === 'done' && a.order_id && Number(a.balance) > 0.004 && (
        <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
          <p className="text-sm">{t('cl.balanceDue', { amount: fmt(Number(a.balance)) })}</p>
          {edit && p['clinic.checkout'] && (
            <CobroEnCaja errorText={clError} max={Number(a.balance)} suggested={Number(a.balance)} disabled={busy} fmt={fmt} flash={flash} onDone={reload}
              onPay={(method, amount, uuid) => rpc('cl_pay', { p_order: a.order_id, p_method: method, p_amount: amount, p_uuid: uuid })} />
          )}
        </div>
      )}
    </Card>
  );
}
