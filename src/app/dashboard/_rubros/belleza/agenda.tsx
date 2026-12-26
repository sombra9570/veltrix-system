'use client';
// Belleza: agenda de un día por profesional. Cada cita muestra sus servicios (con la pausa del color, en la que el
// profesional atiende a otro cliente), su sillón o cabina, la seña y si falta el consentimiento. Acciones, cada una con su
// permiso: agendar (con los horarios libres de cada servicio), mover, cancelar (la seña se devuelve o se retiene según la
// regla), marcar que llegó o que no vino, cobrar la seña y cobrar la cita. La lista de espera del día va al final.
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
import { ClientPicker, type Picked } from './clientes';
import { Cobro } from './cobro';
import { slError, statusTone, type Appointment, type Day, type ScreenProps, type Service, type Setup, type Slot, type Waiting } from './tipos';

type Row = { product: string; staff: string; resource: string };
type BookForm = { client: Picked; date: string; time: string; rows: Row[]; note: string; waitlist: string | null };
type WaitForm = { client: Picked; product: string; staff: string; from: string; to: string; note: string };

export function Agenda({ branch, setup, onOpen, onChanged, flash, fmt, soloLectura }: ScreenProps & { setup: Setup; onOpen: (id: string) => void }) {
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
    rpc<Day>('sl_day', { p_branch: branch.id, p_date: date })
      .then((data) => setDay({ date, data, err: '' }))
      .catch((e) => setDay({ date, data: null, err: slError((e as Error).message, t) }));
  }, [branch.id, date, t]);
  useEffect(() => { load(); }, [load]);

  const run = async (fn: () => Promise<unknown>, ok: string, after?: () => void) => {
    setBusy(true);
    try { await fn(); flash(true, ok); after?.(); load(); onChanged(); }
    catch (e) { flash(false, slError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  const d = day?.date === date ? day.data : undefined;
  const staffName = useMemo(() => new Map(setup.staff.map((s) => [s.id, s.name])), [setup.staff]);
  // Una columna por profesional: los que trabajan ese día o tienen citas (el profesional sin "ver toda la agenda", solo él)
  const columns = useMemo(() => {
    if (!d) return [];
    const ids = new Set<string>();
    d.hours.forEach((h) => ids.add(h.user_id));
    d.appointments.forEach((a) => a.items.forEach((i) => ids.add(i.staff_id)));
    return [...ids].filter((id) => branch.all || id === branch.me)
      .map((id) => ({ id, name: staffName.get(id) ?? d.appointments.flatMap((a) => a.items).find((i) => i.staff_id === id)?.staff ?? '' }))
      .sort((a, b) => a.name.localeCompare(b.name));
  }, [d, branch.all, branch.me, staffName]);
  const appt = d?.appointments.find((a) => a.id === sel) ?? null;

  const newBook = (w?: Waiting): BookForm => ({
    client: w ? { id: w.customer_id, name: w.customer, phone: w.phone ?? '' } : { id: null, name: '', phone: '' },
    date, time: w?.from ?? '', note: w?.note ?? '', waitlist: w?.id ?? null,
    rows: [{ product: w?.product_id ?? '', staff: w?.staff_id ?? (branch.all ? '' : branch.me), resource: '' }],
  });

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center gap-2">
        <button type="button" onClick={() => { setDate(plusDays(date, -1)); setSel(null); }} className={`${ui.btnGhost} !px-3`} aria-label={t('sl.prevDay')}>‹</button>
        <input type="date" value={date} onChange={(e) => { if (e.target.value) { setDate(e.target.value); setSel(null); } }} aria-label={t('sl.date')} className={`${ui.input} !w-auto`} />
        <button type="button" onClick={() => { setDate(plusDays(date, 1)); setSel(null); }} className={`${ui.btnGhost} !px-3`} aria-label={t('sl.nextDay')}>›</button>
        {date !== branch.today && <button type="button" onClick={() => { setDate(branch.today); setSel(null); }} className={`${ui.btnGhost} text-sm`}>{t('sl.today')}</button>}
        {p['salon.book'] && edit && !book && (
          <button type="button" disabled={setup.services.length === 0} onClick={() => setBook(newBook())} className={`${ui.btnPrimary} ml-auto`}>➕ {t('sl.newAppointment')}</button>
        )}
      </div>
      {p['salon.book'] && setup.services.length === 0 && <p className={`text-sm ${ui.muted}`}>{t('sl.servicesFirst')}</p>}

      {book && <BookFormView form={book} setForm={setBook} branch={branch} setup={setup} busy={busy} flash={flash}
        onSave={(f) => void run(() => rpc('sl_book', {
          p_branch: branch.id, p_customer: f.client.id, p_name: f.client.id ? null : f.client.name.trim(), p_phone: f.client.id ? null : f.client.phone.trim() || null,
          p_starts: instantIn(f.date, f.time, tz),
          p_items: f.rows.map((r) => ({ product_id: r.product, staff_id: r.staff, resource_id: r.resource || null })),
          p_note: f.note.trim() || null, p_waitlist: f.waitlist,
        }), t('sl.booked'), () => { setBook(null); if (f.date !== date) setDate(f.date); })} />}

      {appt && (
        <AppointmentPanel a={appt} branch={branch} setup={setup} busy={busy} run={run} flash={flash} fmt={fmt} edit={edit}
          onOpen={onOpen} onClose={() => setSel(null)} reload={() => { load(); onChanged(); }} />
      )}

      {d === undefined ? <Loading list /> : d === null ? (
        <Card><p className="text-sm text-red-600 dark:text-red-400">{day?.err}</p></Card>
      ) : columns.length === 0 ? (
        <Card><p className={`text-sm ${ui.muted}`}>{t('sl.noOneWorks')}</p></Card>
      ) : (
        <div className="grid gap-3 md:grid-cols-2 xl:grid-cols-3">
          {columns.map((c) => {
            const hours = d.hours.filter((h) => h.user_id === c.id);
            const off = d.time_off.filter((x) => x.user_id === c.id);
            const items = d.appointments.flatMap((a) => a.items.filter((i) => i.staff_id === c.id).map((i) => ({ a, i })))
              .sort((x, y) => x.i.starts_at.localeCompare(y.i.starts_at));
            return (
              <Card key={c.id} className="space-y-2 !p-3">
                <div>
                  <p className="font-bold">{c.name}</p>
                  <p className={`text-xs ${ui.muted}`}>{hours.length ? hours.map((h) => `${h.start}–${h.end}`).join(' · ') : t('sl.notWorking')}</p>
                  {off.map((x, k) => <p key={k} className="text-xs text-amber-700 dark:text-amber-300">⛔ {hourIn(x.from, tz)}–{dayIn(x.to, tz) === date ? hourIn(x.to, tz) : '…'}{x.note ? ` · ${x.note}` : ''}</p>)}
                </div>
                {items.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('sl.free')}</p> : items.map(({ a, i }) => (
                  <button key={i.id} type="button" onClick={() => setSel(a.id)}
                    className={`block w-full rounded-xl border px-3 py-2 text-left text-sm ${sel === a.id ? 'border-blue-500' : 'border-slate-200 dark:border-slate-800'} ${a.status === 'cancelled' ? 'opacity-60' : ''}`}>
                    <span className="flex items-center justify-between gap-2">
                      <b>{hourIn(i.starts_at, tz)}–{hourIn(i.ends_at, tz)}</b>
                      <span className={`rounded-full px-2 py-0.5 text-xs font-bold ${statusTone[a.status]}`}>{t(`sl.st.${a.status}` as DictKey)}</span>
                    </span>
                    <span className="block truncate">{a.customer} · {i.service}</span>
                    <span className={`block text-xs ${ui.muted}`}>
                      {[i.resource, i.proc_from && i.proc_to ? t('sl.pauseAt', { from: hourIn(i.proc_from, tz), to: hourIn(i.proc_to, tz) }) : '',
                        a.allergies ? `⚠️ ${t('sl.allergies')}` : '', a.needs_consent ? `✍️ ${t('sl.consentMissing')}` : ''].filter(Boolean).join(' · ')}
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
            <h3 className="font-bold">⏳ {t('sl.waitlist')}</h3>
            {edit && !wait && <button type="button" onClick={() => setWait({ client: { id: null, name: '', phone: '' }, product: '', staff: '', from: '09:00', to: '18:00', note: '' })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('sl.waitAdd')}</button>}
          </div>
          {wait && (
            <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
              <ClientPicker branchId={branch.id} value={wait.client} onChange={(client) => setWait({ ...wait, client })} />
              <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
                <div className="col-span-2"><label className={ui.label}>{t('sl.service')}</label>
                  <select value={wait.product} onChange={(e) => setWait({ ...wait, product: e.target.value })} className={ui.input}>
                    <option value="">{t('sl.anyService')}</option>
                    {setup.services.map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}
                  </select></div>
                <div className="col-span-2"><label className={ui.label}>{t('sl.professional')}</label>
                  <select value={wait.staff} onChange={(e) => setWait({ ...wait, staff: e.target.value })} className={ui.input}>
                    <option value="">{t('sl.anyone')}</option>
                    {setup.staff.map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}
                  </select></div>
                <div><label className={ui.label}>{t('sl.from')}</label><input type="time" value={wait.from} onChange={(e) => setWait({ ...wait, from: e.target.value })} className={ui.input} /></div>
                <div><label className={ui.label}>{t('sl.to')}</label><input type="time" value={wait.to} onChange={(e) => setWait({ ...wait, to: e.target.value })} className={ui.input} /></div>
                <div className="col-span-2"><label className={ui.label}>{t('sl.note')}</label><input value={wait.note} maxLength={300} onChange={(e) => setWait({ ...wait, note: e.target.value })} className={ui.input} /></div>
              </div>
              <div className="flex gap-2">
                <button type="button" disabled={busy || (!wait.client.id && wait.client.name.trim().length < 2)} className={`${ui.btnPrimary} flex-1`}
                  onClick={() => void run(() => rpc('sl_waitlist_add', {
                    p_branch: branch.id, p_customer: wait.client.id, p_name: wait.client.id ? null : wait.client.name.trim(), p_phone: wait.client.id ? null : wait.client.phone.trim() || null,
                    p_product: wait.product || null, p_staff: wait.staff || null, p_date: date, p_from: wait.from, p_to: wait.to, p_note: wait.note.trim() || null,
                  }), t('sl.waitAdded'), () => setWait(null))}>{busy ? t('common.wait') : t('prod.save')}</button>
                <button type="button" onClick={() => setWait(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
              </div>
            </div>
          )}
          {d.waitlist.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('sl.waitEmpty')}</p> : d.waitlist.map((w) => (
            <div key={w.id} className="flex flex-wrap items-center justify-between gap-2 text-sm">
              <span className="min-w-0"><b>{w.customer}</b> · {w.service ?? t('sl.anyService')} · {w.from}–{w.to}{w.staff_id ? ` · ${staffName.get(w.staff_id) ?? ''}` : ''}{w.note ? ` · ${w.note}` : ''}</span>
              <span className="flex items-center gap-2">
                {w.phone && <a href={whatsappLink(w.phone)} target="_blank" rel="noreferrer" aria-label={t('sl.whatsapp')} className="text-lg">💬</a>}
                {edit && p['salon.book'] && <button type="button" onClick={() => setBook(newBook(w))} className={`${ui.btnGhost} !py-1 text-xs`}>{t('sl.bookNow')}</button>}
                {edit && <button type="button" disabled={busy} onClick={() => void run(() => rpc('sl_waitlist_remove', { p_id: w.id }), t('sl.removed'))} className={`${ui.btnGhost} !py-1 text-xs`}>{t('pos.removeItem')}</button>}
              </span>
            </div>
          ))}
        </Card>
      )}
    </div>
  );
}

/** Profesionales que hacen el servicio (si el servicio no tiene una lista, cualquiera); sin "ver toda la agenda", solo uno mismo */
function staffFor(s: Service | undefined, setup: Setup, all: boolean, me: string) {
  const list = s && s.staff.length ? setup.staff.filter((x) => s.staff.some((y) => y.user_id === x.id)) : setup.staff;
  return all ? list : list.filter((x) => x.id === me);
}

function BookFormView({ form, setForm, branch, setup, busy, flash, onSave }: {
  form: BookForm; setForm: (f: BookForm | null) => void; branch: ScreenProps['branch']; setup: Setup; busy: boolean;
  flash: (ok: boolean, text: string) => void; onSave: (f: BookForm) => void;
}) {
  const { t } = useT();
  const [slots, setSlots] = useState<Slot[] | null>(null);
  const first = form.rows[0];
  const setRow = (k: number, r: Partial<Row>) => setForm({ ...form, rows: form.rows.map((x, j) => (j === k ? { ...x, ...r } : x)) });
  const findSlots = () => {
    if (!first?.product) return flash(false, t('sl.e.noServices'));
    setSlots(null);
    rpc<Slot[]>('sl_slots', { p_branch: branch.id, p_product: first.product, p_staff: first.staff || null, p_date: form.date })
      .then((s) => setSlots(s ?? []))
      .catch((e) => { setSlots([]); flash(false, slError((e as Error).message, t)); });
  };
  const ok = (form.client.id || form.client.name.trim().length >= 2) && /^\d{2}:\d{2}$/.test(form.time) && form.rows.every((r) => r.product && r.staff);
  return (
    <Card className="space-y-3">
      <h3 className="font-bold">➕ {t('sl.newAppointment')}</h3>
      <ClientPicker branchId={branch.id} value={form.client} onChange={(client) => setForm({ ...form, client })} />
      {form.rows.map((r, k) => {
        const s = setup.services.find((x) => x.id === r.product);
        const staff = staffFor(s, setup, branch.all, branch.me);
        const res = setup.resources.filter((x) => !s?.resource_kind || x.kind === s.resource_kind);
        return (
          <div key={k} className="grid grid-cols-2 gap-2 sm:grid-cols-4">
            <div className="col-span-2"><label className={ui.label}>{t('sl.service')} {form.rows.length > 1 ? k + 1 : ''}</label>
              <select value={r.product} onChange={(e) => { const ns = setup.services.find((x) => x.id === e.target.value); const st = staffFor(ns, setup, branch.all, branch.me); setRow(k, { product: e.target.value, staff: st.some((x) => x.id === r.staff) ? r.staff : st.length === 1 ? st[0].id : '', resource: '' }); }} className={ui.input}>
                <option value="">—</option>
                {setup.services.map((x) => <option key={x.id} value={x.id}>{x.name} · {x.duration} min</option>)}
              </select></div>
            <div><label className={ui.label}>{t('sl.professional')}</label>
              <select value={r.staff} onChange={(e) => setRow(k, { staff: e.target.value })} className={ui.input}>
                <option value="">—</option>
                {staff.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
              </select></div>
            <div className="flex items-end gap-1">
              <div className="min-w-0 flex-1"><label className={ui.label}>{t('sl.resource')}</label>
                <select value={r.resource} onChange={(e) => setRow(k, { resource: e.target.value })} className={ui.input}>
                  <option value="">{t('sl.resourceAuto')}</option>
                  {res.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
                </select></div>
              {form.rows.length > 1 && <button type="button" onClick={() => setForm({ ...form, rows: form.rows.filter((_, j) => j !== k) })} aria-label={t('pos.removeItem')} className={`${ui.btnGhost} !px-2`}>✕</button>}
            </div>
          </div>
        );
      })}
      {form.rows.length < 8 && <button type="button" onClick={() => setForm({ ...form, rows: [...form.rows, { product: '', staff: branch.all ? '' : branch.me, resource: '' }] })} className={`${ui.btnGhost} !py-1 text-sm`}>➕ {t('sl.addService')}</button>}
      <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
        <div><label className={ui.label}>{t('sl.date')}</label><input type="date" value={form.date} min={branch.today} onChange={(e) => { if (e.target.value) { setForm({ ...form, date: e.target.value }); setSlots(null); } }} className={ui.input} /></div>
        <div><label className={ui.label}>{t('sl.time')}</label><input type="time" value={form.time} onChange={(e) => setForm({ ...form, time: e.target.value })} className={ui.input} /></div>
        <div className="col-span-2 flex items-end"><button type="button" onClick={findSlots} className={`${ui.btnGhost} w-full text-sm`}>🕒 {t('sl.findSlots')}</button></div>
      </div>
      {slots && (slots.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('sl.noSlots')}</p> : (
        <div className="flex flex-wrap gap-1">
          {slots.map((s) => (
            <button key={`${s.starts_at}|${s.staff_id}`} type="button" onClick={() => setForm({ ...form, time: s.time, rows: form.rows.map((x, j) => (j === 0 ? { ...x, staff: s.staff_id } : x)) })}
              className={`rounded-lg border px-2 py-1 text-xs ${form.time === s.time && first?.staff === s.staff_id ? 'border-blue-500 bg-blue-500/10' : 'border-slate-300 dark:border-slate-700'}`}>
              {s.time}{first?.staff ? '' : ` · ${setup.staff.find((x) => x.id === s.staff_id)?.name ?? ''}`}
            </button>
          ))}
        </div>
      ))}
      <div><label className={ui.label}>{t('sl.note')}</label><input value={form.note} maxLength={300} onChange={(e) => setForm({ ...form, note: e.target.value })} className={ui.input} /></div>
      <div className="flex gap-2">
        <button type="button" disabled={busy || !ok} onClick={() => onSave(form)} className={`${ui.btnPrimary} flex-1`}>{busy ? t('common.wait') : t('sl.book')}</button>
        <button type="button" onClick={() => setForm(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
      </div>
    </Card>
  );
}

function AppointmentPanel({ a, branch, setup, busy, run, flash, fmt, edit, onOpen, onClose, reload }: {
  a: Appointment; branch: ScreenProps['branch']; setup: Setup; busy: boolean;
  run: (fn: () => Promise<unknown>, ok: string, after?: () => void) => Promise<void>;
  flash: (ok: boolean, text: string) => void; fmt: (n: number) => string; edit: boolean;
  onOpen: (id: string) => void; onClose: () => void; reload: () => void;
}) {
  const { t } = useT();
  const p = branch.perms;
  const tz = branch.timezone;
  const [mode, setMode] = useState<'move' | 'cancel' | 'deposit' | 'checkout' | null>(null);
  const [moveTo, setMoveTo] = useState({ date: dayIn(a.starts_at, tz), time: hourIn(a.starts_at, tz) });
  const [reason, setReason] = useState('');
  const open = a.status === 'booked' || a.status === 'arrived';
  const total = a.items.reduce((n, i) => n + Number(i.price), 0);
  // Ya empezó (se lee en el navegador: la hora no se toma al dibujar)
  const started = useDelNavegador(() => new Date(a.starts_at).getTime() <= Date.now(), false);
  // Seña sugerida: el porcentaje de la regla sobre los servicios que piden seña, menos lo ya pagado
  const depositBase = a.items.filter((i) => setup.services.find((s) => s.id === i.product_id)?.deposit).reduce((n, i) => n + Number(i.price), 0);
  const depositSuggested = Math.max(0, Math.round((depositBase * Number(setup.settings.deposit_pct)) / 100 * 100) / 100 - Number(a.deposit));

  if (mode === 'checkout') {
    return <Cobro a={a} branch={branch} setup={setup} flash={flash} fmt={fmt} onCancel={() => setMode(null)} onDone={() => { setMode(null); reload(); }} />;
  }
  return (
    <Card className="space-y-3">
      <div className="flex items-start justify-between gap-2">
        <div className="min-w-0">
          <p className="font-bold">{a.customer} <span className={`ml-1 rounded-full px-2 py-0.5 text-xs ${statusTone[a.status]}`}>{t(`sl.st.${a.status}` as DictKey)}</span></p>
          <p className={`text-sm ${ui.muted}`}>{dayIn(a.starts_at, tz)} · {hourIn(a.starts_at, tz)}–{hourIn(a.ends_at, tz)}{a.phone ? ` · ${a.phone}` : ''}</p>
        </div>
        <button type="button" onClick={onClose} aria-label={t('common.back')} className={`${ui.btnGhost} !px-2 !py-1`}>✕</button>
      </div>
      {a.allergies && <p className="rounded-lg bg-amber-500/10 px-3 py-2 text-sm text-amber-800 dark:text-amber-200">⚠️ {t('sl.allergies')}: {a.allergies}</p>}
      {a.needs_consent && <p className="rounded-lg bg-amber-500/10 px-3 py-2 text-sm text-amber-800 dark:text-amber-200">✍️ {t('sl.consentNeeded')}</p>}
      {a.late_cancel && <p className={`text-sm ${ui.muted}`}>{t('sl.lateCancel')}</p>}
      <div className="space-y-1 text-sm">
        {a.items.map((i) => (
          <div key={i.id} className="flex justify-between gap-2">
            <span className="min-w-0">{hourIn(i.starts_at, tz)} · {i.service} · {i.staff}{i.resource ? ` · ${i.resource}` : ''}</span>
            <span>{fmt(i.price)}</span>
          </div>
        ))}
        <div className="flex justify-between gap-2 font-bold"><span>{t('sl.total')}</span><span>{fmt(total)}</span></div>
        {Number(a.deposit) > 0 && <div className="flex justify-between gap-2"><span>{t('sl.depositPaid')}</span><span>{fmt(a.deposit)}</span></div>}
        {a.note && <p className={ui.muted}>📝 {a.note}</p>}
      </div>

      <div className="flex flex-wrap gap-2">
        {a.phone && <a href={whatsappLink(a.phone)} target="_blank" rel="noreferrer" className={`${ui.btnGhost} !py-1.5 text-sm`}>💬 {t('sl.whatsapp')}</a>}
        <button type="button" onClick={() => onOpen(a.customer_id)} className={`${ui.btnGhost} !py-1.5 text-sm`}>👤 {t('sl.clientFile')}</button>
        {edit && open && a.status === 'booked' && p['salon.checkin'] && (
          <button type="button" disabled={busy} onClick={() => void run(() => rpc('sl_arrive', { p_appointment: a.id }), t('sl.arrivedOk'))} className={`${ui.btnGhost} !py-1.5 text-sm`}>✅ {t('sl.arrive')}</button>
        )}
        {edit && a.status === 'booked' && started && p['salon.no_show'] && (
          <button type="button" disabled={busy} onClick={() => { if (window.confirm(t('sl.noShowAsk', { name: a.customer }))) void run(() => rpc('sl_no_show', { p_appointment: a.id }), t('sl.noShowOk')); }} className={`${ui.btnGhost} !py-1.5 text-sm`}>🚫 {t('sl.noShow')}</button>
        )}
        {edit && open && p['salon.checkout'] && <button type="button" onClick={() => setMode('checkout')} className={`${ui.btnPrimary} !py-1.5 text-sm`}>💵 {t('sl.checkout')}</button>}
        {edit && open && p['salon.deposit'] && <button type="button" onClick={() => setMode(mode === 'deposit' ? null : 'deposit')} className={`${ui.btnGhost} !py-1.5 text-sm`}>💳 {t('sl.deposit')}</button>}
        {edit && a.status === 'booked' && p['salon.book'] && <button type="button" onClick={() => setMode(mode === 'move' ? null : 'move')} className={`${ui.btnGhost} !py-1.5 text-sm`}>🔁 {t('sl.move')}</button>}
        {edit && a.status === 'booked' && p['salon.cancel'] && <button type="button" onClick={() => setMode(mode === 'cancel' ? null : 'cancel')} className={`${ui.btnGhost} !py-1.5 text-sm`}>✖ {t('sl.cancel')}</button>}
      </div>

      {mode === 'move' && (
        <div className="flex flex-wrap items-end gap-2">
          <div><label className={ui.label}>{t('sl.date')}</label><input type="date" value={moveTo.date} min={branch.today} onChange={(e) => e.target.value && setMoveTo({ ...moveTo, date: e.target.value })} className={ui.input} /></div>
          <div><label className={ui.label}>{t('sl.time')}</label><input type="time" value={moveTo.time} onChange={(e) => setMoveTo({ ...moveTo, time: e.target.value })} className={ui.input} /></div>
          <button type="button" disabled={busy || !moveTo.time} onClick={() => void run(() => rpc('sl_move', { p_appointment: a.id, p_starts: instantIn(moveTo.date, moveTo.time, tz) }), t('sl.moved'), () => setMode(null))} className={ui.btnPrimary}>{t('sl.move')}</button>
        </div>
      )}
      {mode === 'cancel' && (
        <div className="space-y-2">
          {Number(a.deposit) > 0 && <p className={`text-sm ${ui.muted}`}>{t('sl.cancelDepositHint')}</p>}
          <input value={reason} maxLength={200} placeholder={t('sl.cancelReason')} aria-label={t('sl.cancelReason')} onChange={(e) => setReason(e.target.value)} className={ui.input} />
          <button type="button" disabled={busy} className={ui.btnPrimary}
            onClick={() => void run(async () => {
              const r = await rpc<{ late: boolean; deposit_kept: number; deposit_refunded: number }>('sl_cancel', { p_appointment: a.id, p_reason: reason.trim() || null });
              if (Number(r?.deposit_kept) > 0) flash(true, t('sl.depositKept', { amount: fmt(r.deposit_kept) }));
              else if (Number(r?.deposit_refunded) > 0) flash(true, t('sl.depositRefunded', { amount: fmt(r.deposit_refunded) }));
            }, t('sl.cancelled'), () => { setMode(null); onClose(); })}>{t('sl.cancelConfirm')}</button>
        </div>
      )}
      {mode === 'deposit' && (
        <CobroEnCaja errorText={slError} max={Math.max(0, total - Number(a.deposit))} suggested={depositSuggested} disabled={busy} fmt={fmt} flash={flash}
          onDone={() => { setMode(null); reload(); }}
          onPay={(method, amount, uuid) => rpc('sl_deposit_pay', { p_appointment: a.id, p_method: method, p_amount: amount, p_uuid: uuid })} />
      )}
      {a.status === 'done' && a.order_id && Number(a.balance) > 0.004 && (
        <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
          <p className="text-sm">{t('sl.balanceDue', { amount: fmt(Number(a.balance)) })}</p>
          {edit && p['salon.checkout'] && (
            <CobroEnCaja errorText={slError} max={Number(a.balance)} suggested={Number(a.balance)} disabled={busy} fmt={fmt} flash={flash} onDone={reload}
              onPay={(method, amount, uuid) => rpc('sl_pay', { p_order: a.order_id, p_method: method, p_amount: amount, p_uuid: uuid })} />
          )}
        </div>
      )}
    </Card>
  );
}
