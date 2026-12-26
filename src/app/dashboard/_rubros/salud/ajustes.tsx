'use client';
// Salud: ajustes del consultorio, cada parte con su permiso: intervalo de la agenda, aviso de pacientes que dejaron de venir y
// encabezado de lo impreso ("Ajustes"); especialidad y matrícula de cada profesional ("Ajustes"); servicios con su duración,
// consultorio, control y plantilla ("Servicios"); plantillas de historia clínica ("Plantillas"); consultorios ("Consultorios");
// horarios y ausencias ("Horarios"); convenios y lo que cubren ("Configurar convenios"); paquetes de sesiones ("Configurar
// paquetes") y el ingreso con su consentimiento ("Configurar el ingreso").
import { useState, type ReactNode } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { parseAmount } from '../../_nucleo/datos/format';
import { instantIn } from '../../_nucleo/datos/fechas';
import { clError, FIELD_TYPES, WEEKDAYS, type Field, type Question, type ScreenProps, type Setup, type StaffRow } from './tipos';

const Section = ({ title, children }: { title: string; children: ReactNode }) => (
  <Card className="space-y-3"><h3 className="font-bold">{title}</h3>{children}</Card>
);
const Lbl = ({ label, children }: { label: string; children: ReactNode }) => <div><label className={ui.label}>{label}</label>{children}</div>;
type HoursRow = { weekday: number; start: string; end: string };
type SvcForm = { id: string | null; name: string; price: string; duration: string; room: string; followup: string; template: string; staff: string[] };
type TplForm = { id: string | null; name: string; specialty: string; vitals: boolean; fields: (Field & { opts: string })[] };
type PlanForm = { id: string | null; name: string; insurer: string; prices: Record<string, string> };
type PackForm = { id: string | null; name: string; product: string; sessions: string; price: string; days: string };

/** Clave de un campo a partir de su nombre (letras sin acentos, números y guion bajo) */
const keyOf = (label: string, used: string[]) => {
  const base = label.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, '_').replace(/^_+|_+$/g, '').slice(0, 24) || 'campo';
  let k = base; let n = 2;
  while (used.includes(k)) k = `${base}_${n++}`;
  return k;
};

export function Ajustes({ branch, setup, onChanged, flash, fmt, soloLectura }: ScreenProps & { setup: Setup }) {
  const { t } = useT();
  const p = branch.perms;
  const tz = branch.timezone;
  const edit = !soloLectura;
  const [busy, setBusy] = useState(false);
  const [gen, setGen] = useState<{ slot: string; inactive: string; header: string } | null>(null);
  const [pro, setPro] = useState<{ user: string; specialty: string; license: string } | null>(null);
  const [svc, setSvc] = useState<SvcForm | null>(null);
  const [tpl, setTpl] = useState<TplForm | null>(null);
  const [room, setRoom] = useState<{ id: string | null; name: string; kind: string } | null>(null);
  const [hours, setHours] = useState<{ user: string; rows: HoursRow[] } | null>(null);
  const [off, setOff] = useState<{ user: string; from: string; fromT: string; to: string; toT: string; note: string } | null>(null);
  const [plan, setPlan] = useState<PlanForm | null>(null);
  const [pack, setPack] = useState<PackForm | null>(null);
  const [intake, setIntake] = useState<{ text: string; questions: Question[] } | null>(null);
  const s = setup.settings;

  const run = async (fn: () => Promise<unknown>, ok: string, after: () => void) => {
    setBusy(true);
    try { await fn(); flash(true, ok); after(); onChanged(); }
    catch (e) { flash(false, clError((e as Error).message, t)); }
    finally { setBusy(false); }
  };
  const saveRow = (onSave: () => void, onCancel: () => void) => (
    <div className="flex gap-2">
      <button type="button" disabled={busy} onClick={onSave} className={`${ui.btnPrimary} flex-1`}>{busy ? t('common.wait') : t('prod.save')}</button>
      <button type="button" onClick={onCancel} className={ui.btnGhost}>{t('prod.cancel')}</button>
    </div>
  );
  const staffHours = (x: StaffRow) => (x.hours.length ? WEEKDAYS.map((d) => {
    const h = x.hours.filter((y) => y.weekday === d);
    return h.length ? `${t(`cl.wd.${d}` as DictKey)} ${h.map((y) => `${y.start}–${y.end}`).join(', ')}` : '';
  }).filter(Boolean).join(' · ') : t('cl.noHours'));
  const roomKinds = [...new Set(setup.rooms.map((r) => r.kind))];

  return (
    <div className="space-y-4">
      {p['clinic.setup'] && (
        <Section title={`⚙️ ${t('cl.generalSettings')}`}>
          {gen ? (
            <div className="space-y-2">
              <div className="grid grid-cols-2 gap-2">
                <Lbl label={t('cl.slotMinutes')}>
                  <select value={gen.slot} onChange={(e) => setGen({ ...gen, slot: e.target.value })} className={ui.input}>
                    {[5, 10, 15, 20, 30, 60].map((m) => <option key={m} value={m}>{m} min</option>)}
                  </select></Lbl>
                <Lbl label={t('cl.inactiveDays')}><input inputMode="numeric" value={gen.inactive} onChange={(e) => setGen({ ...gen, inactive: e.target.value })} className={ui.input} /></Lbl>
              </div>
              <Lbl label={t('cl.printHeader')}><textarea value={gen.header} maxLength={400} rows={2} onChange={(e) => setGen({ ...gen, header: e.target.value })} className={ui.input} /></Lbl>
              {saveRow(() => void run(() => rpc('cl_setup_save', { p_branch: branch.id, p_slot_minutes: Number(gen.slot), p_inactive_days: Number(gen.inactive), p_print_header: gen.header.trim() || null }), t('cl.saved'), () => setGen(null)), () => setGen(null))}
            </div>
          ) : (
            <>
              <p className="text-sm">{t('cl.slotMinutes')}: <b>{s.slot_minutes} min</b> · {t('cl.inactiveDays')}: <b>{s.inactive_days}</b></p>
              {s.print_header && <p className={`whitespace-pre-line text-sm ${ui.muted}`}>{s.print_header}</p>}
              {edit && <button type="button" onClick={() => setGen({ slot: String(s.slot_minutes), inactive: String(s.inactive_days), header: s.print_header ?? '' })} className={`${ui.btnGhost} !py-1.5 text-sm`}>✏️ {t('cl.edit')}</button>}
            </>
          )}
        </Section>
      )}

      {p['clinic.setup'] && (
        <Section title={`🧑‍⚕️ ${t('cl.professionals')}`}>
          {setup.staff.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('cl.noStaff')}</p> : setup.staff.map((x) => (
            <div key={x.id} className="space-y-2">
              <div className="flex flex-wrap items-center justify-between gap-2 text-sm">
                <span className="min-w-0"><b>{x.name}</b>{[x.specialty, x.license ? `${t('cl.license')} ${x.license}` : ''].filter(Boolean).map((y) => ` · ${y}`).join('')}</span>
                {edit && pro?.user !== x.id && <button type="button" onClick={() => setPro({ user: x.id, specialty: x.specialty ?? '', license: x.license ?? '' })} className={`${ui.btnGhost} !py-1 text-xs`}>✏️ {t('cl.edit')}</button>}
              </div>
              {pro?.user === x.id && (
                <div className="space-y-2">
                  <div className="grid grid-cols-2 gap-2">
                    <Lbl label={t('cl.specialty')}><input value={pro.specialty} maxLength={80} onChange={(e) => setPro({ ...pro, specialty: e.target.value })} className={ui.input} /></Lbl>
                    <Lbl label={t('cl.license')}><input value={pro.license} maxLength={40} onChange={(e) => setPro({ ...pro, license: e.target.value })} className={ui.input} /></Lbl>
                  </div>
                  {saveRow(() => void run(() => rpc('cl_staff_save', { p_branch: branch.id, p_user: x.id, p_specialty: pro.specialty.trim() || null, p_license: pro.license.trim() || null }), t('cl.saved'), () => setPro(null)), () => setPro(null))}
                </div>
              )}
            </div>
          ))}
        </Section>
      )}

      {p['clinic.services'] && (
        <Section title={`🩺 ${t('cl.services')}`}>
          {setup.services.length === 0 && !svc && <p className={`text-sm ${ui.muted}`}>{t('cl.noServices')}</p>}
          {setup.services.map((x) => (
            <div key={x.id} className="flex flex-wrap items-center justify-between gap-2 text-sm">
              <span className="min-w-0"><b>{x.name}</b> · {fmt(x.price)} · {x.duration} min
                <span className={`block text-xs ${ui.muted}`}>{[x.room_kind, x.followup_days ? t('cl.followupEvery', { n: x.followup_days }) : '', setup.templates.find((y) => y.id === x.template_id)?.name,
                  x.staff.length ? x.staff.map((u) => setup.staff.find((y) => y.id === u)?.name).filter(Boolean).join(', ') : t('cl.anyone')].filter(Boolean).join(' · ')}</span></span>
              {edit && <span className="flex gap-2">
                <button type="button" onClick={() => setSvc({ id: x.id, name: x.name, price: String(x.price), duration: String(x.duration), room: x.room_kind ?? '', followup: x.followup_days ? String(x.followup_days) : '', template: x.template_id ?? '', staff: [...x.staff] })} className={`${ui.btnGhost} !py-1 text-xs`}>✏️</button>
                <button type="button" disabled={busy} onClick={() => { if (window.confirm(t('cl.removeAsk', { name: x.name }))) void run(() => rpc('cl_service_remove', { p_product: x.id, p_branch: branch.id }), t('cl.removed'), () => undefined); }} className={`${ui.btnGhost} !py-1 text-xs`}>{t('pos.removeItem')}</button>
              </span>}
            </div>
          ))}
          {svc ? (
            <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
              <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
                <div className="col-span-2"><Lbl label={t('cl.serviceName')}><input value={svc.name} maxLength={80} onChange={(e) => setSvc({ ...svc, name: e.target.value })} className={ui.input} /></Lbl></div>
                <Lbl label={t('cl.price')}><input inputMode="decimal" value={svc.price} onChange={(e) => setSvc({ ...svc, price: e.target.value })} className={ui.input} /></Lbl>
                <Lbl label={t('cl.durationMin')}><input inputMode="numeric" value={svc.duration} onChange={(e) => setSvc({ ...svc, duration: e.target.value })} className={ui.input} /></Lbl>
                <Lbl label={t('cl.roomKind')}><input value={svc.room} maxLength={40} list="cl-room-kinds" placeholder="—" onChange={(e) => setSvc({ ...svc, room: e.target.value })} className={ui.input} />
                  <datalist id="cl-room-kinds">{roomKinds.map((k) => <option key={k} value={k} />)}</datalist></Lbl>
                <Lbl label={t('cl.followupDays')}><input inputMode="numeric" value={svc.followup} placeholder="—" onChange={(e) => setSvc({ ...svc, followup: e.target.value })} className={ui.input} /></Lbl>
                <div className="col-span-2"><Lbl label={t('cl.template')}>
                  <select value={svc.template} onChange={(e) => setSvc({ ...svc, template: e.target.value })} className={ui.input}>
                    <option value="">{t('cl.noTemplate')}</option>
                    {setup.templates.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
                  </select></Lbl></div>
              </div>
              <div>
                <p className={ui.label}>{t('cl.whoDoesIt')}</p>
                <div className="flex flex-wrap gap-2">
                  {setup.staff.map((x) => (
                    <label key={x.id} className="flex items-center gap-1 text-sm">
                      <input type="checkbox" checked={svc.staff.includes(x.id)} onChange={(e) => setSvc({ ...svc, staff: e.target.checked ? [...svc.staff, x.id] : svc.staff.filter((y) => y !== x.id) })} /> {x.name}
                    </label>
                  ))}
                </div>
                <p className={`text-xs ${ui.muted}`}>{t('cl.whoDoesItHint')}</p>
              </div>
              {saveRow(() => void run(() => rpc('cl_service_save', {
                p_product: svc.id, p_branch: branch.id, p_name: svc.name.trim(), p_price: parseAmount(svc.price), p_duration: Number(svc.duration),
                p_room_kind: svc.room.trim() || null, p_followup_days: svc.followup.trim() ? Number(svc.followup) : null, p_template: svc.template || null, p_staff: svc.staff,
              }), t('cl.saved'), () => setSvc(null)), () => setSvc(null))}
            </div>
          ) : edit && <button type="button" onClick={() => setSvc({ id: null, name: '', price: '', duration: '30', room: '', followup: '', template: '', staff: [] })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('cl.addService')}</button>}
        </Section>
      )}

      {p['clinic.templates'] && (
        <Section title={`📋 ${t('cl.templates')}`}>
          {setup.templates.length === 0 && !tpl && <p className={`text-sm ${ui.muted}`}>{t('cl.noTemplates')}</p>}
          {setup.templates.map((x) => (
            <div key={x.id} className="flex flex-wrap items-center justify-between gap-2 text-sm">
              <span className="min-w-0"><b>{x.name}</b>{x.specialty ? ` · ${x.specialty}` : ''}<span className={`block text-xs ${ui.muted}`}>{x.fields.map((f) => f.label).join(', ') || t('cl.noFields')}</span></span>
              {edit && <span className="flex gap-2">
                <button type="button" onClick={() => setTpl({ id: x.id, name: x.name, specialty: x.specialty ?? '', vitals: x.vitals, fields: x.fields.map((f) => ({ ...f, opts: f.options.join(', ') })) })} className={`${ui.btnGhost} !py-1 text-xs`}>✏️</button>
                <button type="button" disabled={busy} onClick={() => { if (window.confirm(t('cl.removeAsk', { name: x.name }))) void run(() => rpc('cl_template_remove', { p_id: x.id, p_branch: branch.id }), t('cl.removed'), () => undefined); }} className={`${ui.btnGhost} !py-1 text-xs`}>{t('pos.removeItem')}</button>
              </span>}
            </div>
          ))}
          {tpl ? (
            <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
              <div className="grid grid-cols-2 gap-2">
                <Lbl label={t('cl.templateName')}><input value={tpl.name} maxLength={60} onChange={(e) => setTpl({ ...tpl, name: e.target.value })} className={ui.input} /></Lbl>
                <Lbl label={t('cl.specialty')}><input value={tpl.specialty} maxLength={80} onChange={(e) => setTpl({ ...tpl, specialty: e.target.value })} className={ui.input} /></Lbl>
              </div>
              <label className="flex items-center gap-2 text-sm"><input type="checkbox" checked={tpl.vitals} onChange={(e) => setTpl({ ...tpl, vitals: e.target.checked })} /> {t('cl.askVitals')}</label>
              {tpl.fields.map((f, k) => (
                <div key={k} className="grid grid-cols-2 gap-2 sm:grid-cols-6">
                  <input value={f.label} maxLength={80} placeholder={t('cl.fieldLabel')} aria-label={t('cl.fieldLabel')} onChange={(e) => setTpl({ ...tpl, fields: tpl.fields.map((y, j) => (j === k ? { ...y, label: e.target.value } : y)) })} className={`${ui.input} col-span-2`} />
                  <select value={f.type} aria-label={t('cl.fieldType')} onChange={(e) => setTpl({ ...tpl, fields: tpl.fields.map((y, j) => (j === k ? { ...y, type: e.target.value as Field['type'] } : y)) })} className={ui.input}>
                    {FIELD_TYPES.map((x) => <option key={x} value={x}>{t(`cl.ft.${x}` as DictKey)}</option>)}
                  </select>
                  <input value={f.opts} disabled={f.type !== 'select'} placeholder={t('cl.fieldOptions')} aria-label={t('cl.fieldOptions')} onChange={(e) => setTpl({ ...tpl, fields: tpl.fields.map((y, j) => (j === k ? { ...y, opts: e.target.value } : y)) })} className={`${ui.input} sm:col-span-2`} />
                  <div className="flex items-center gap-2">
                    <label className="flex items-center gap-1 text-xs"><input type="checkbox" checked={f.required} onChange={(e) => setTpl({ ...tpl, fields: tpl.fields.map((y, j) => (j === k ? { ...y, required: e.target.checked } : y)) })} /> {t('cl.required')}</label>
                    <button type="button" onClick={() => setTpl({ ...tpl, fields: tpl.fields.filter((_, j) => j !== k) })} aria-label={t('pos.removeItem')} className={`${ui.btnGhost} !px-2`}>✕</button>
                  </div>
                </div>
              ))}
              {tpl.fields.length < 40 && <button type="button" onClick={() => setTpl({ ...tpl, fields: [...tpl.fields, { key: '', label: '', type: 'text', options: [], required: false, opts: '' }] })} className={`${ui.btnGhost} !py-1 text-sm`}>➕ {t('cl.addField')}</button>}
              {saveRow(() => {
                const used: string[] = tpl.fields.map((f) => f.key).filter(Boolean);
                const fields = tpl.fields.filter((f) => f.label.trim()).map((f) => {
                  const key = f.key || keyOf(f.label, used);
                  if (!f.key) used.push(key);
                  return { key, label: f.label.trim(), type: f.type, required: f.required, options: f.type === 'select' ? f.opts.split(',').map((o) => o.trim()).filter(Boolean) : [] };
                });
                void run(() => rpc('cl_template_save', { p_id: tpl.id, p_branch: branch.id, p_name: tpl.name.trim(), p_specialty: tpl.specialty.trim() || null, p_fields: fields, p_vitals: tpl.vitals }), t('cl.saved'), () => setTpl(null));
              }, () => setTpl(null))}
            </div>
          ) : edit && <button type="button" onClick={() => setTpl({ id: null, name: '', specialty: '', vitals: true, fields: [] })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('cl.addTemplate')}</button>}
        </Section>
      )}

      {p['clinic.rooms'] && (
        <Section title={`🚪 ${t('cl.rooms')}`}>
          {setup.rooms.length === 0 && !room && <p className={`text-sm ${ui.muted}`}>{t('cl.noRooms')}</p>}
          {setup.rooms.map((x) => (
            <div key={x.id} className="flex items-center justify-between gap-2 text-sm">
              <span><b>{x.name}</b> · {x.kind}</span>
              {edit && <span className="flex gap-2">
                <button type="button" onClick={() => setRoom({ id: x.id, name: x.name, kind: x.kind })} className={`${ui.btnGhost} !py-1 text-xs`}>✏️</button>
                <button type="button" disabled={busy} onClick={() => void run(() => rpc('cl_room_remove', { p_id: x.id }), t('cl.removed'), () => undefined)} className={`${ui.btnGhost} !py-1 text-xs`}>{t('pos.removeItem')}</button>
              </span>}
            </div>
          ))}
          {room ? (
            <div className="space-y-2">
              <div className="grid grid-cols-2 gap-2">
                <Lbl label={t('cl.roomName')}><input value={room.name} maxLength={40} onChange={(e) => setRoom({ ...room, name: e.target.value })} className={ui.input} /></Lbl>
                <Lbl label={t('cl.roomKind')}><input value={room.kind} maxLength={40} list="cl-room-kinds2" onChange={(e) => setRoom({ ...room, kind: e.target.value })} className={ui.input} />
                  <datalist id="cl-room-kinds2">{roomKinds.map((k) => <option key={k} value={k} />)}</datalist></Lbl>
              </div>
              {saveRow(() => void run(() => rpc('cl_room_save', { p_id: room.id, p_branch: branch.id, p_name: room.name.trim(), p_kind: room.kind.trim() }), t('cl.saved'), () => setRoom(null)), () => setRoom(null))}
            </div>
          ) : edit && <button type="button" onClick={() => setRoom({ id: null, name: '', kind: roomKinds[0] ?? t('cl.roomDefault') })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('cl.addRoom')}</button>}
        </Section>
      )}

      {p['clinic.hours'] && (
        <Section title={`🕒 ${t('cl.hoursTitle')}`}>
          {setup.staff.map((x) => (
            <div key={x.id} className="space-y-2">
              <div className="flex flex-wrap items-start justify-between gap-2 text-sm">
                <span className="min-w-0"><b>{x.name}</b><span className={`block text-xs ${ui.muted}`}>{staffHours(x)}</span>
                  {x.time_off.map((o) => (
                    <span key={o.id} className="block text-xs text-amber-700 dark:text-amber-300">⛔ {o.from.slice(0, 16).replace('T', ' ')} → {o.to.slice(0, 16).replace('T', ' ')}{o.note ? ` · ${o.note}` : ''}{' '}
                      {edit && <button type="button" disabled={busy} onClick={() => void run(() => rpc('cl_time_off_remove', { p_id: o.id }), t('cl.removed'), () => undefined)} className="underline">{t('pos.removeItem')}</button>}</span>
                  ))}
                </span>
                {edit && <span className="flex gap-2">
                  <button type="button" onClick={() => setHours({ user: x.id, rows: x.hours.map((h) => ({ ...h })) })} className={`${ui.btnGhost} !py-1 text-xs`}>{t('cl.editHours')}</button>
                  <button type="button" onClick={() => setOff({ user: x.id, from: branch.today, fromT: '08:00', to: branch.today, toT: '18:00', note: '' })} className={`${ui.btnGhost} !py-1 text-xs`}>⛔ {t('cl.addTimeOff')}</button>
                </span>}
              </div>
              {hours?.user === x.id && (
                <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
                  {hours.rows.map((h, k) => (
                    <div key={k} className="flex gap-2">
                      <select value={h.weekday} aria-label={t('cl.weekday')} onChange={(e) => setHours({ ...hours, rows: hours.rows.map((y, j) => (j === k ? { ...y, weekday: Number(e.target.value) } : y)) })} className={`${ui.input} min-w-0 flex-1`}>
                        {WEEKDAYS.map((d) => <option key={d} value={d}>{t(`cl.wd.${d}` as DictKey)}</option>)}
                      </select>
                      <input type="time" value={h.start} aria-label={t('cl.from')} onChange={(e) => setHours({ ...hours, rows: hours.rows.map((y, j) => (j === k ? { ...y, start: e.target.value } : y)) })} className={`${ui.input} !w-28`} />
                      <input type="time" value={h.end} aria-label={t('cl.to')} onChange={(e) => setHours({ ...hours, rows: hours.rows.map((y, j) => (j === k ? { ...y, end: e.target.value } : y)) })} className={`${ui.input} !w-28`} />
                      <button type="button" onClick={() => setHours({ ...hours, rows: hours.rows.filter((_, j) => j !== k) })} aria-label={t('pos.removeItem')} className={`${ui.btnGhost} !px-2`}>✕</button>
                    </div>
                  ))}
                  {hours.rows.length < 21 && <button type="button" onClick={() => setHours({ ...hours, rows: [...hours.rows, { weekday: Math.min(7, (hours.rows.at(-1)?.weekday ?? 0) + 1), start: hours.rows.at(-1)?.start ?? '08:00', end: hours.rows.at(-1)?.end ?? '18:00' }] })} className={`${ui.btnGhost} !py-1 text-sm`}>➕ {t('cl.addDay')}</button>}
                  {saveRow(() => void run(() => rpc('cl_hours_save', { p_branch: branch.id, p_user: x.id, p_rows: hours.rows }), t('cl.saved'), () => setHours(null)), () => setHours(null))}
                </div>
              )}
              {off?.user === x.id && (
                <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
                  <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
                    <Lbl label={t('cl.from')}><input type="date" value={off.from} onChange={(e) => setOff({ ...off, from: e.target.value })} className={ui.input} /></Lbl>
                    <Lbl label=" "><input type="time" value={off.fromT} aria-label={t('cl.from')} onChange={(e) => setOff({ ...off, fromT: e.target.value })} className={ui.input} /></Lbl>
                    <Lbl label={t('cl.to')}><input type="date" value={off.to} onChange={(e) => setOff({ ...off, to: e.target.value })} className={ui.input} /></Lbl>
                    <Lbl label=" "><input type="time" value={off.toT} aria-label={t('cl.to')} onChange={(e) => setOff({ ...off, toT: e.target.value })} className={ui.input} /></Lbl>
                  </div>
                  <input value={off.note} maxLength={120} placeholder={t('cl.note')} aria-label={t('cl.note')} onChange={(e) => setOff({ ...off, note: e.target.value })} className={ui.input} />
                  {saveRow(() => void run(() => rpc('cl_time_off_add', { p_branch: branch.id, p_user: x.id, p_from: instantIn(off.from, off.fromT, tz), p_to: instantIn(off.to, off.toT, tz), p_note: off.note.trim() || null }), t('cl.saved'), () => setOff(null)), () => setOff(null))}
                </div>
              )}
            </div>
          ))}
        </Section>
      )}

      {p['clinic.plans_setup'] && (
        <Section title={`🛡️ ${t('cl.plansTitle')}`}>
          {setup.plans.length === 0 && !plan && <p className={`text-sm ${ui.muted}`}>{t('cl.noPlansSetup')}</p>}
          {setup.plans.map((x) => (
            <div key={x.id} className="flex flex-wrap items-center justify-between gap-2 text-sm">
              <span className="min-w-0"><b>{x.name}</b>{x.insurer ? ` · ${x.insurer}` : ''}
                <span className={`block text-xs ${ui.muted}`}>{x.prices.map((y) => `${setup.services.find((z) => z.id === y.product_id)?.name ?? ''} ${y.covered_pct}%`).join(' · ') || t('cl.noCoverage')}</span></span>
              {edit && <span className="flex gap-2">
                <button type="button" onClick={() => setPlan({ id: x.id, name: x.name, insurer: x.insurer ?? '', prices: Object.fromEntries(x.prices.map((y) => [y.product_id, String(y.covered_pct)])) })} className={`${ui.btnGhost} !py-1 text-xs`}>✏️</button>
                <button type="button" disabled={busy} onClick={() => { if (window.confirm(t('cl.removeAsk', { name: x.name }))) void run(() => rpc('cl_plan_remove', { p_id: x.id, p_branch: branch.id }), t('cl.removed'), () => undefined); }} className={`${ui.btnGhost} !py-1 text-xs`}>{t('pos.removeItem')}</button>
              </span>}
            </div>
          ))}
          {plan ? (
            <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
              <div className="grid grid-cols-2 gap-2">
                <Lbl label={t('cl.planName')}><input value={plan.name} maxLength={60} onChange={(e) => setPlan({ ...plan, name: e.target.value })} className={ui.input} /></Lbl>
                <Lbl label={t('cl.insurer')}><input value={plan.insurer} maxLength={80} onChange={(e) => setPlan({ ...plan, insurer: e.target.value })} className={ui.input} /></Lbl>
              </div>
              <p className={ui.label}>{t('cl.coveredPctPerService')}</p>
              {setup.services.map((x) => (
                <div key={x.id} className="flex items-center justify-between gap-2 text-sm">
                  <span className="min-w-0">{x.name} · {fmt(x.price)}</span>
                  <input inputMode="decimal" value={plan.prices[x.id] ?? ''} placeholder="—" aria-label={`${x.name} %`} onChange={(e) => setPlan({ ...plan, prices: { ...plan.prices, [x.id]: e.target.value } })} className={`${ui.input} !w-24`} />
                </div>
              ))}
              {saveRow(() => void run(() => rpc('cl_plan_save', {
                p_id: plan.id, p_branch: branch.id, p_name: plan.name.trim(), p_insurer: plan.insurer.trim() || null,
                p_prices: Object.entries(plan.prices).filter(([, v]) => v.trim() !== '').map(([k, v]) => ({ product_id: k, covered_pct: parseAmount(v) })),
              }), t('cl.saved'), () => setPlan(null)), () => setPlan(null))}
            </div>
          ) : edit && <button type="button" disabled={setup.services.length === 0} onClick={() => setPlan({ id: null, name: '', insurer: '', prices: {} })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('cl.addPlanSetup')}</button>}
        </Section>
      )}

      {p['clinic.packages_setup'] && (
        <Section title={`🎟️ ${t('cl.packagesTitle')}`}>
          {setup.packages.length === 0 && !pack && <p className={`text-sm ${ui.muted}`}>{t('cl.noPackages')}</p>}
          {setup.packages.map((x) => (
            <div key={x.id} className="flex items-center justify-between gap-2 text-sm">
              <span className="min-w-0"><b>{x.name}</b> · {x.service} · {x.sessions} · {fmt(x.price)} · {t('cl.validDays', { n: x.valid_days })}</span>
              {edit && <span className="flex gap-2">
                <button type="button" onClick={() => setPack({ id: x.id, name: x.name, product: x.product_id, sessions: String(x.sessions), price: String(x.price), days: String(x.valid_days) })} className={`${ui.btnGhost} !py-1 text-xs`}>✏️</button>
                <button type="button" disabled={busy} onClick={() => void run(() => rpc('cl_package_remove', { p_id: x.id }), t('cl.removed'), () => undefined)} className={`${ui.btnGhost} !py-1 text-xs`}>{t('pos.removeItem')}</button>
              </span>}
            </div>
          ))}
          {pack ? (
            <div className="space-y-2">
              <div className="grid grid-cols-2 gap-2 sm:grid-cols-5">
                <div className="col-span-2"><Lbl label={t('cl.packageName')}><input value={pack.name} maxLength={60} onChange={(e) => setPack({ ...pack, name: e.target.value })} className={ui.input} /></Lbl></div>
                <div className="col-span-2 sm:col-span-3"><Lbl label={t('cl.service')}>
                  <select value={pack.product} onChange={(e) => setPack({ ...pack, product: e.target.value })} className={ui.input}>
                    <option value="">—</option>
                    {setup.services.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
                  </select></Lbl></div>
                <Lbl label={t('cl.sessions')}><input inputMode="numeric" value={pack.sessions} onChange={(e) => setPack({ ...pack, sessions: e.target.value })} className={ui.input} /></Lbl>
                <Lbl label={t('cl.price')}><input inputMode="decimal" value={pack.price} onChange={(e) => setPack({ ...pack, price: e.target.value })} className={ui.input} /></Lbl>
                <Lbl label={t('cl.validDaysLabel')}><input inputMode="numeric" value={pack.days} onChange={(e) => setPack({ ...pack, days: e.target.value })} className={ui.input} /></Lbl>
              </div>
              {saveRow(() => void run(() => rpc('cl_package_save', { p_id: pack.id, p_branch: branch.id, p_name: pack.name.trim(), p_product: pack.product, p_sessions: Number(pack.sessions), p_price: parseAmount(pack.price), p_valid_days: Number(pack.days) }), t('cl.saved'), () => setPack(null)), () => setPack(null))}
            </div>
          ) : edit && <button type="button" disabled={setup.services.length === 0} onClick={() => setPack({ id: null, name: '', product: '', sessions: '10', price: '', days: '120' })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('cl.addPackage')}</button>}
        </Section>
      )}

      {p['clinic.intake_setup'] && (
        <Section title={`✍️ ${t('cl.intakeSetup')}`}>
          {intake ? (
            <div className="space-y-2">
              <Lbl label={t('cl.intakeText')}><textarea value={intake.text} maxLength={6000} rows={6} onChange={(e) => setIntake({ ...intake, text: e.target.value })} className={ui.input} /></Lbl>
              <p className={ui.label}>{t('cl.intakeQuestions')}</p>
              {intake.questions.map((q, k) => (
                <div key={k} className="flex gap-2">
                  <input value={q.label} maxLength={160} aria-label={t('cl.question')} onChange={(e) => setIntake({ ...intake, questions: intake.questions.map((y, j) => (j === k ? { ...y, label: e.target.value } : y)) })} className={`${ui.input} min-w-0 flex-1`} />
                  <button type="button" onClick={() => setIntake({ ...intake, questions: intake.questions.filter((_, j) => j !== k) })} aria-label={t('pos.removeItem')} className={`${ui.btnGhost} !px-2`}>✕</button>
                </div>
              ))}
              {intake.questions.length < 20 && <button type="button" onClick={() => setIntake({ ...intake, questions: [...intake.questions, { key: '', label: '' }] })} className={`${ui.btnGhost} !py-1 text-sm`}>➕ {t('cl.addQuestion')}</button>}
              {saveRow(() => {
                const used: string[] = intake.questions.map((q) => q.key).filter(Boolean);
                const questions = intake.questions.filter((q) => q.label.trim()).map((q) => { const key = q.key || keyOf(q.label, used); if (!q.key) used.push(key); return { key, label: q.label.trim() }; });
                void run(() => rpc('cl_intake_setup_save', { p_branch: branch.id, p_text: intake.text.trim() || null, p_questions: questions }), t('cl.saved'), () => setIntake(null));
              }, () => setIntake(null))}
            </div>
          ) : (
            <>
              {s.intake_text ? <p className={`line-clamp-3 whitespace-pre-line text-sm ${ui.muted}`}>{s.intake_text}</p> : <p className={`text-sm ${ui.muted}`}>{t('cl.noIntakeText')}</p>}
              {s.intake_questions.length > 0 && <p className="text-sm">{s.intake_questions.map((q) => q.label).join(' · ')}</p>}
              {edit && <button type="button" onClick={() => setIntake({ text: s.intake_text ?? '', questions: s.intake_questions.map((q) => ({ ...q })) })} className={`${ui.btnGhost} !py-1.5 text-sm`}>✏️ {t('cl.edit')}</button>}
            </>
          )}
        </Section>
      )}
    </div>
  );
}
