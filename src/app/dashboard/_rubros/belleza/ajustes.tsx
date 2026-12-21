'use client';
// Belleza: ajustes del salón, cada bloque con su permiso. Agenda (minutos entre turnos, comisión por venta de productos
// y días para avisar a quien no vuelve), servicios con su duración, la pausa del color, el precio, la comisión, cada cuánto
// volver, el tipo de sillón o cabina y quién los hace (con su propia comisión), lo que consume cada servicio del inventario,
// sillones y cabinas, el horario semanal y las ausencias de cada profesional, paquetes, la regla de la seña y el texto del
// consentimiento. Lo opcional que no se configura no se aplica.
import { useState, type ReactNode } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { parseAmount, parsePercent } from '../../_nucleo/datos/format';
import { hourIn, dayIn, instantIn } from '../../_nucleo/datos/fechas';
import { slError, WEEKDAYS, type Package, type Resource, type ScreenProps, type Service, type Setup, type StaffRow } from './tipos';

type ServiceForm = {
  id: string | null; name: string; price: string; duration: string; procStart: string; proc: string; commission: string; rebook: string;
  kind: string; staff: Record<string, { on: boolean; pct: string }>; deposit: boolean; consent: boolean;
};
type HoursRow = { weekday: number; start: string; end: string };

const Block = ({ title, action, children }: { title: string; action?: ReactNode; children: ReactNode }) => (
  <Card className="space-y-3">
    <div className="flex items-center justify-between gap-2"><h3 className="font-bold">{title}</h3>{action}</div>
    {children}
  </Card>
);
const Field = ({ label, children, wide }: { label: string; children: ReactNode; wide?: boolean }) => (
  <div className={wide ? 'col-span-2' : ''}><label className={ui.label}>{label}</label>{children}</div>
);

export function Ajustes({ branch, setup, onChanged, flash, fmt, soloLectura }: ScreenProps & { setup: Setup }) {
  const { t } = useT();
  const p = branch.perms;
  const tz = branch.timezone;
  const edit = !soloLectura;
  const st = setup.settings;
  const [busy, setBusy] = useState(false);
  const [cfg, setCfg] = useState<{ slot: string; pct: string; inactive: string } | null>(null);
  const [dep, setDep] = useState<{ pct: string; hours: string } | null>(null);
  const [consent, setConsent] = useState<string | null>(null);
  const [svc, setSvc] = useState<ServiceForm | null>(null);
  const [cons, setCons] = useState<{ product: string; rows: { product_id: string; qty: string }[] } | null>(null);
  const [res, setRes] = useState<{ id: string | null; name: string; kind: string } | null>(null);
  const [hours, setHours] = useState<{ user: string; rows: HoursRow[] } | null>(null);
  const [off, setOff] = useState<{ user: string; from: string; fromT: string; to: string; toT: string; note: string } | null>(null);
  const [pack, setPack] = useState<{ id: string | null; name: string; product: string; sessions: string; price: string; days: string } | null>(null);

  const run = async (fn: () => Promise<unknown>, ok: string, after: () => void) => {
    setBusy(true);
    try { await fn(); flash(true, ok); after(); onChanged(); }
    catch (e) { flash(false, slError((e as Error).message, t)); }
    finally { setBusy(false); }
  };
  const ask = (name: string) => window.confirm(t('sl.removeAsk', { name }));
  const kinds = [...new Set(setup.resources.map((r) => r.kind))];
  const ingredients = setup.products.filter((x) => x.type !== 'combo');
  const save = (onClick: () => void, cancel: () => void, ok = true) => (
    <div className="flex gap-2">
      <button type="button" disabled={busy || !ok} onClick={onClick} className={`${ui.btnPrimary} flex-1`}>{busy ? t('common.wait') : t('prod.save')}</button>
      <button type="button" onClick={cancel} className={ui.btnGhost}>{t('prod.cancel')}</button>
    </div>
  );
  const editBtn = (onClick: () => void, label: DictKey = 'prod.edit') => edit ? <button type="button" onClick={onClick} className={`${ui.btnGhost} !py-1.5 text-sm`}>{t(label)}</button> : null;

  const openService = (s?: Service) => setSvc({
    id: s?.id ?? null, name: s?.name ?? '', price: s ? String(s.price) : '', duration: s ? String(s.duration) : '30',
    procStart: s?.processing_start != null ? String(s.processing_start) : '', proc: s?.processing != null ? String(s.processing) : '',
    commission: s ? String(s.commission_pct) : '0', rebook: s?.rebook_days != null ? String(s.rebook_days) : '', kind: s?.resource_kind ?? '',
    staff: Object.fromEntries(setup.staff.map((x) => {
      const y = s?.staff.find((z) => z.user_id === x.id);
      return [x.id, { on: !!y, pct: y?.commission_pct != null ? String(y.commission_pct) : '' }];
    })),
    deposit: s?.deposit ?? false, consent: s?.consent ?? false,
  });
  const saveService = () => {
    if (!svc) return;
    const price = parseAmount(svc.price || '');
    const pct = parsePercent(svc.commission || '0');
    if (Number.isNaN(price) || price < 0 || Number.isNaN(pct)) return flash(false, t('cash.invalidAmount'));
    void run(() => rpc('sl_service_save', {
      p_product: svc.id, p_branch: branch.id, p_name: svc.name.trim(), p_price: price, p_duration: Number(svc.duration) || 0,
      p_processing_start: svc.proc.trim() ? Number(svc.procStart) || 0 : null, p_processing: svc.proc.trim() ? Number(svc.proc) || 0 : null,
      p_commission: pct, p_rebook_days: svc.rebook.trim() ? Number(svc.rebook) || 0 : null, p_resource_kind: svc.kind.trim() || null,
      p_staff: Object.entries(svc.staff).filter(([, v]) => v.on).map(([id, v]) => ({ user_id: id, commission_pct: v.pct.trim() ? parsePercent(v.pct) : null })),
      p_deposit: p['salon.deposit_setup'] ? svc.deposit : null, p_consent: p['salon.consent_setup'] ? svc.consent : null,
    }), t('sl.saved'), () => setSvc(null));
  };
  const serviceInfo = (s: Service) => [
    `${s.duration} min`, fmt(s.price),
    s.processing ? t('sl.pauseN', { from: s.processing_start ?? 0, n: s.processing }) : '',
    Number(s.commission_pct) > 0 ? t('sl.commissionN', { n: Number(s.commission_pct) }) : '',
    s.rebook_days ? t('sl.rebookN', { n: s.rebook_days }) : '', s.resource_kind ?? '',
    s.deposit ? t('sl.withDeposit') : '', s.consent ? t('sl.withConsent') : '',
    s.staff.length ? s.staff.map((x) => setup.staff.find((y) => y.id === x.user_id)?.name).filter(Boolean).join(', ') : t('sl.anyone'),
  ].filter(Boolean).join(' · ');
  const staffHours = (x: StaffRow) => (x.hours.length ? WEEKDAYS.map((d) => {
    const h = x.hours.filter((y) => y.weekday === d);
    return h.length ? `${t(`sl.wd.${d}` as DictKey)} ${h.map((y) => `${y.start}–${y.end}`).join(', ')}` : '';
  }).filter(Boolean).join(' · ') : t('sl.noHours'));

  return (
    <div className="space-y-4">
      {p['salon.setup'] && (
        <Block title={`🗓️ ${t('sl.agendaSettings')}`} action={!cfg && editBtn(() => setCfg({ slot: String(st.slot_minutes), pct: String(st.product_commission_pct), inactive: String(st.inactive_days) }))}>
          {cfg ? (
            <>
              <div className="grid grid-cols-2 gap-2 sm:grid-cols-3">
                <Field label={t('sl.slotMinutes')}><select value={cfg.slot} onChange={(e) => setCfg({ ...cfg, slot: e.target.value })} className={ui.input}>{[5, 10, 15, 20, 30, 60].map((n) => <option key={n} value={n}>{n}</option>)}</select></Field>
                <Field label={t('sl.productCommission')}><input inputMode="decimal" value={cfg.pct} onChange={(e) => setCfg({ ...cfg, pct: e.target.value })} className={ui.input} /></Field>
                <Field label={t('sl.inactiveDays')}><input inputMode="numeric" value={cfg.inactive} onChange={(e) => setCfg({ ...cfg, inactive: e.target.value })} className={ui.input} /></Field>
              </div>
              {save(() => void run(() => rpc('sl_setup_save', { p_branch: branch.id, p_slot_minutes: Number(cfg.slot), p_product_commission: parsePercent(cfg.pct || '0'), p_inactive_days: Number(cfg.inactive) || 0 }), t('sl.saved'), () => setCfg(null)), () => setCfg(null))}
            </>
          ) : <p className={`text-sm ${ui.muted}`}>{[t('sl.slotN', { n: st.slot_minutes }), t('sl.productCommissionN', { n: Number(st.product_commission_pct) }), t('sl.inactiveN', { n: st.inactive_days })].join(' · ')}</p>}
        </Block>
      )}

      {p['salon.services'] && (
        <Block title={`✂️ ${t('sl.servicesTitle')}`} action={edit && !svc && <button type="button" onClick={() => openService()} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('sl.newService')}</button>}>
          {svc && (
            <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
              <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
                <Field wide label={t('sl.serviceName')}><input value={svc.name} maxLength={80} onChange={(e) => setSvc({ ...svc, name: e.target.value })} className={ui.input} /></Field>
                <Field label={t('sl.price')}><input inputMode="decimal" value={svc.price} onChange={(e) => setSvc({ ...svc, price: e.target.value })} className={ui.input} /></Field>
                <Field label={t('sl.durationMin')}><input inputMode="numeric" value={svc.duration} onChange={(e) => setSvc({ ...svc, duration: e.target.value })} className={ui.input} /></Field>
                <Field label={t('sl.pauseStart')}><input inputMode="numeric" value={svc.procStart} placeholder="—" onChange={(e) => setSvc({ ...svc, procStart: e.target.value })} className={ui.input} /></Field>
                <Field label={t('sl.pauseMin')}><input inputMode="numeric" value={svc.proc} placeholder="—" onChange={(e) => setSvc({ ...svc, proc: e.target.value })} className={ui.input} /></Field>
                <Field label={t('sl.commission')}><input inputMode="decimal" value={svc.commission} onChange={(e) => setSvc({ ...svc, commission: e.target.value })} className={ui.input} /></Field>
                <Field label={t('sl.rebookDays')}><input inputMode="numeric" value={svc.rebook} placeholder="—" onChange={(e) => setSvc({ ...svc, rebook: e.target.value })} className={ui.input} /></Field>
                <Field wide label={t('sl.resourceKind')}>
                  <input value={svc.kind} maxLength={40} list="sl-kinds" placeholder={t('sl.resourceKindNone')} onChange={(e) => setSvc({ ...svc, kind: e.target.value })} className={ui.input} />
                  <datalist id="sl-kinds">{kinds.map((k) => <option key={k} value={k} />)}</datalist>
                </Field>
              </div>
              <p className={`text-xs ${ui.muted}`}>{t('sl.pauseHint')}</p>
              <div className="space-y-1">
                <p className="text-sm font-bold">{t('sl.whoDoesIt')}</p>
                <p className={`text-xs ${ui.muted}`}>{t('sl.whoDoesItHint')}</p>
                {setup.staff.map((x) => (
                  <div key={x.id} className="flex items-center gap-2 text-sm">
                    <label className="flex min-w-0 flex-1 items-center gap-2"><input type="checkbox" checked={svc.staff[x.id]?.on ?? false} onChange={(e) => setSvc({ ...svc, staff: { ...svc.staff, [x.id]: { pct: svc.staff[x.id]?.pct ?? '', on: e.target.checked } } })} /> {x.name}</label>
                    {svc.staff[x.id]?.on && <input inputMode="decimal" value={svc.staff[x.id].pct} placeholder={t('sl.ownCommission')} aria-label={t('sl.ownCommission')} onChange={(e) => setSvc({ ...svc, staff: { ...svc.staff, [x.id]: { on: true, pct: e.target.value } } })} className={`${ui.input} !w-32`} />}
                  </div>
                ))}
              </div>
              {p['salon.deposit_setup'] && <label className="flex items-center gap-2 text-sm"><input type="checkbox" checked={svc.deposit} onChange={(e) => setSvc({ ...svc, deposit: e.target.checked })} /> {t('sl.serviceDeposit')}</label>}
              {p['salon.consent_setup'] && <label className="flex items-center gap-2 text-sm"><input type="checkbox" checked={svc.consent} onChange={(e) => setSvc({ ...svc, consent: e.target.checked })} /> {t('sl.serviceConsent')}</label>}
              {save(saveService, () => setSvc(null), svc.name.trim().length >= 2)}
            </div>
          )}
          {setup.services.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('sl.noServices')}</p> : setup.services.map((s) => (
            <div key={s.id} className="space-y-2 border-t border-slate-200 pt-2 first:border-0 first:pt-0 dark:border-slate-800">
              <div className="flex items-start justify-between gap-2 text-sm">
                <span className="min-w-0"><b>{s.name}</b><span className={`block text-xs ${ui.muted}`}>{serviceInfo(s)}</span>
                  {s.consumption && s.consumption.length > 0 && <span className={`block text-xs ${ui.muted}`}>🧪 {s.consumption.map((x) => `${x.name} ${x.qty} ${x.unit}`).join(', ')}</span>}</span>
                {edit && (
                  <span className="flex shrink-0 gap-1">
                    {s.consumption && <button type="button" onClick={() => setCons({ product: s.id, rows: s.consumption!.map((x) => ({ product_id: x.product_id, qty: String(x.qty) })) })} className={`${ui.btnGhost} !py-1 text-xs`}>🧪</button>}
                    <button type="button" onClick={() => openService(s)} className={`${ui.btnGhost} !py-1 text-xs`}>{t('prod.edit')}</button>
                    <button type="button" disabled={busy} onClick={() => { if (ask(s.name)) void run(() => rpc('sl_service_remove', { p_product: s.id, p_branch: branch.id }), t('sl.removed'), () => setSvc(null)); }} className={`${ui.btnGhost} !py-1 text-xs`}>{t('pos.removeItem')}</button>
                  </span>
                )}
              </div>
              {cons?.product === s.id && (
                <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
                  <p className="text-sm font-bold">{t('sl.consumption')}</p>
                  <p className={`text-xs ${ui.muted}`}>{t('sl.consumptionHint')}</p>
                  {cons.rows.map((r, k) => (
                    <div key={k} className="flex gap-2">
                      <select value={r.product_id} aria-label={t('sl.product')} onChange={(e) => setCons({ ...cons, rows: cons.rows.map((y, j) => (j === k ? { ...y, product_id: e.target.value } : y)) })} className={`${ui.input} min-w-0 flex-1`}>
                        <option value="">—</option>
                        {ingredients.map((y) => <option key={y.id} value={y.id}>{y.name} ({y.unit})</option>)}
                      </select>
                      <input inputMode="decimal" value={r.qty} aria-label={t('sl.qty')} onChange={(e) => setCons({ ...cons, rows: cons.rows.map((y, j) => (j === k ? { ...y, qty: e.target.value } : y)) })} className={`${ui.input} !w-24`} />
                      <button type="button" onClick={() => setCons({ ...cons, rows: cons.rows.filter((_, j) => j !== k) })} aria-label={t('pos.removeItem')} className={`${ui.btnGhost} !px-2`}>✕</button>
                    </div>
                  ))}
                  <button type="button" onClick={() => setCons({ ...cons, rows: [...cons.rows, { product_id: '', qty: '1' }] })} className={`${ui.btnGhost} !py-1 text-sm`}>➕ {t('sl.addProduct')}</button>
                  {save(() => {
                    if (cons.rows.some((r) => !r.product_id || !(parseAmount(r.qty) > 0))) return flash(false, t('cash.invalidAmount'));
                    void run(() => rpc('sl_consumption_save', { p_product: s.id, p_branch: branch.id, p_items: cons.rows.map((r) => ({ product_id: r.product_id, qty: parseAmount(r.qty) })) }), t('sl.saved'), () => setCons(null));
                  }, () => setCons(null))}
                </div>
              )}
            </div>
          ))}
        </Block>
      )}

      {p['salon.resources'] && (
        <Block title={`💺 ${t('sl.resources')}`} action={edit && !res && <button type="button" onClick={() => setRes({ id: null, name: '', kind: kinds[0] ?? '' })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('sl.newResource')}</button>}>
          <p className={`text-xs ${ui.muted}`}>{t('sl.resourcesHint')}</p>
          {res && (
            <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
              <div className="grid grid-cols-2 gap-2">
                <Field label={t('sl.resourceName')}><input value={res.name} maxLength={60} onChange={(e) => setRes({ ...res, name: e.target.value })} className={ui.input} /></Field>
                <Field label={t('sl.resourceKindOf')}><input value={res.kind} maxLength={40} list="sl-kinds-r" onChange={(e) => setRes({ ...res, kind: e.target.value })} className={ui.input} />
                  <datalist id="sl-kinds-r">{kinds.map((k) => <option key={k} value={k} />)}</datalist></Field>
              </div>
              {save(() => void run(() => rpc('sl_resource_save', { p_id: res.id, p_branch: branch.id, p_name: res.name.trim(), p_kind: res.kind.trim() }), t('sl.saved'), () => setRes(null)), () => setRes(null), res.name.trim().length >= 1 && res.kind.trim().length >= 1)}
            </div>
          )}
          {setup.resources.map((r: Resource) => (
            <div key={r.id} className="flex items-center justify-between gap-2 text-sm">
              <span><b>{r.name}</b> · {r.kind}</span>
              {edit && <span className="flex gap-1">
                <button type="button" onClick={() => setRes({ id: r.id, name: r.name, kind: r.kind })} className={`${ui.btnGhost} !py-1 text-xs`}>{t('prod.edit')}</button>
                <button type="button" disabled={busy} onClick={() => { if (ask(r.name)) void run(() => rpc('sl_resource_remove', { p_id: r.id }), t('sl.removed'), () => setRes(null)); }} className={`${ui.btnGhost} !py-1 text-xs`}>{t('pos.removeItem')}</button>
              </span>}
            </div>
          ))}
        </Block>
      )}

      {p['salon.hours'] && (
        <Block title={`⏰ ${t('sl.hoursTitle')}`}>
          {setup.staff.length === 0 && <p className={`text-sm ${ui.muted}`}>{t('sl.noStaff')}</p>}
          {setup.staff.map((x) => (
            <div key={x.id} className="space-y-2 border-t border-slate-200 pt-2 text-sm first:border-0 first:pt-0 dark:border-slate-800">
              <div className="flex items-start justify-between gap-2">
                <span className="min-w-0"><b>{x.name}</b><span className={`block text-xs ${ui.muted}`}>{staffHours(x)}</span>
                  {x.time_off.map((o) => (
                    <span key={o.id} className="flex items-center gap-2 text-xs text-amber-700 dark:text-amber-300">⛔ {dayIn(o.from, tz)} {hourIn(o.from, tz)} → {dayIn(o.to, tz)} {hourIn(o.to, tz)}{o.note ? ` · ${o.note}` : ''}
                      {edit && <button type="button" disabled={busy} onClick={() => void run(() => rpc('sl_time_off_remove', { p_id: o.id }), t('sl.removed'), () => undefined)} className="underline">{t('pos.removeItem')}</button>}</span>
                  ))}</span>
                {edit && <span className="flex shrink-0 gap-1">
                  <button type="button" onClick={() => setHours({ user: x.id, rows: x.hours.map((h) => ({ ...h })) })} className={`${ui.btnGhost} !py-1 text-xs`}>{t('sl.editHours')}</button>
                  <button type="button" onClick={() => setOff({ user: x.id, from: branch.today, fromT: '00:00', to: branch.today, toT: '23:59', note: '' })} className={`${ui.btnGhost} !py-1 text-xs`}>{t('sl.addTimeOff')}</button>
                </span>}
              </div>
              {hours?.user === x.id && (
                <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
                  {hours.rows.map((h, k) => (
                    <div key={k} className="flex gap-2">
                      <select value={h.weekday} aria-label={t('sl.weekday')} onChange={(e) => setHours({ ...hours, rows: hours.rows.map((y, j) => (j === k ? { ...y, weekday: Number(e.target.value) } : y)) })} className={`${ui.input} min-w-0 flex-1`}>
                        {WEEKDAYS.map((d) => <option key={d} value={d}>{t(`sl.wd.${d}` as DictKey)}</option>)}
                      </select>
                      <input type="time" value={h.start} aria-label={t('sl.from')} onChange={(e) => setHours({ ...hours, rows: hours.rows.map((y, j) => (j === k ? { ...y, start: e.target.value } : y)) })} className={`${ui.input} !w-28`} />
                      <input type="time" value={h.end} aria-label={t('sl.to')} onChange={(e) => setHours({ ...hours, rows: hours.rows.map((y, j) => (j === k ? { ...y, end: e.target.value } : y)) })} className={`${ui.input} !w-28`} />
                      <button type="button" onClick={() => setHours({ ...hours, rows: hours.rows.filter((_, j) => j !== k) })} aria-label={t('pos.removeItem')} className={`${ui.btnGhost} !px-2`}>✕</button>
                    </div>
                  ))}
                  {hours.rows.length < 21 && <button type="button" onClick={() => setHours({ ...hours, rows: [...hours.rows, { weekday: Math.min(7, (hours.rows.at(-1)?.weekday ?? 0) + 1), start: hours.rows.at(-1)?.start ?? '09:00', end: hours.rows.at(-1)?.end ?? '18:00' }] })} className={`${ui.btnGhost} !py-1 text-sm`}>➕ {t('sl.addDay')}</button>}
                  {save(() => void run(() => rpc('sl_hours_save', { p_branch: branch.id, p_user: x.id, p_rows: hours.rows }), t('sl.saved'), () => setHours(null)), () => setHours(null))}
                </div>
              )}
              {off?.user === x.id && (
                <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
                  <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
                    <Field label={t('sl.fromDate')}><input type="date" value={off.from} onChange={(e) => e.target.value && setOff({ ...off, from: e.target.value })} className={ui.input} /></Field>
                    <Field label={t('sl.from')}><input type="time" value={off.fromT} onChange={(e) => setOff({ ...off, fromT: e.target.value })} className={ui.input} /></Field>
                    <Field label={t('sl.toDate')}><input type="date" value={off.to} min={off.from} onChange={(e) => e.target.value && setOff({ ...off, to: e.target.value })} className={ui.input} /></Field>
                    <Field label={t('sl.to')}><input type="time" value={off.toT} onChange={(e) => setOff({ ...off, toT: e.target.value })} className={ui.input} /></Field>
                    <Field wide label={t('sl.note')}><input value={off.note} maxLength={200} onChange={(e) => setOff({ ...off, note: e.target.value })} className={ui.input} /></Field>
                  </div>
                  {save(() => void run(() => rpc('sl_time_off_add', { p_branch: branch.id, p_user: x.id, p_from: instantIn(off.from, off.fromT, tz), p_to: instantIn(off.to, off.toT, tz), p_note: off.note.trim() || null }), t('sl.saved'), () => setOff(null)), () => setOff(null))}
                </div>
              )}
            </div>
          ))}
        </Block>
      )}

      {p['salon.packages_setup'] && (
        <Block title={`🎟️ ${t('sl.packages')}`} action={edit && !pack && <button type="button" disabled={setup.services.length === 0} onClick={() => setPack({ id: null, name: '', product: setup.services[0]?.id ?? '', sessions: '5', price: '', days: '180' })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('sl.newPackage')}</button>}>
          {pack && (
            <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
              <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
                <Field wide label={t('sl.packageName')}><input value={pack.name} maxLength={80} onChange={(e) => setPack({ ...pack, name: e.target.value })} className={ui.input} /></Field>
                <Field wide label={t('sl.service')}><select value={pack.product} onChange={(e) => setPack({ ...pack, product: e.target.value })} className={ui.input}>{setup.services.map((s) => <option key={s.id} value={s.id}>{s.name}</option>)}</select></Field>
                <Field label={t('sl.sessions')}><input inputMode="numeric" value={pack.sessions} onChange={(e) => setPack({ ...pack, sessions: e.target.value })} className={ui.input} /></Field>
                <Field label={t('sl.price')}><input inputMode="decimal" value={pack.price} onChange={(e) => setPack({ ...pack, price: e.target.value })} className={ui.input} /></Field>
                <Field label={t('sl.validDays')}><input inputMode="numeric" value={pack.days} onChange={(e) => setPack({ ...pack, days: e.target.value })} className={ui.input} /></Field>
              </div>
              {save(() => {
                const price = parseAmount(pack.price || '');
                if (Number.isNaN(price) || price <= 0) return flash(false, t('cash.invalidAmount'));
                void run(() => rpc('sl_package_save', { p_id: pack.id, p_branch: branch.id, p_name: pack.name.trim(), p_product: pack.product, p_sessions: Number(pack.sessions) || 0, p_price: price, p_valid_days: Number(pack.days) || 0 }), t('sl.saved'), () => setPack(null));
              }, () => setPack(null), pack.name.trim().length >= 2 && !!pack.product)}
            </div>
          )}
          {setup.packages.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('sl.noPackagesSetup')}</p> : setup.packages.map((k: Package) => (
            <div key={k.id} className="flex items-center justify-between gap-2 text-sm">
              <span className="min-w-0"><b>{k.name}</b> · {k.service} · {t('sl.sessionsN', { n: k.sessions })} · {fmt(k.price)} · {t('sl.validN', { n: k.valid_days })}</span>
              {edit && <span className="flex shrink-0 gap-1">
                <button type="button" onClick={() => setPack({ id: k.id, name: k.name, product: k.product_id, sessions: String(k.sessions), price: String(k.price), days: String(k.valid_days) })} className={`${ui.btnGhost} !py-1 text-xs`}>{t('prod.edit')}</button>
                <button type="button" disabled={busy} onClick={() => { if (ask(k.name)) void run(() => rpc('sl_package_remove', { p_id: k.id }), t('sl.removed'), () => setPack(null)); }} className={`${ui.btnGhost} !py-1 text-xs`}>{t('pos.removeItem')}</button>
              </span>}
            </div>
          ))}
        </Block>
      )}

      {p['salon.deposit_setup'] && (
        <Block title={`💳 ${t('sl.depositRule')}`} action={!dep && editBtn(() => setDep({ pct: String(st.deposit_pct), hours: st.cancel_hours != null ? String(st.cancel_hours) : '' }))}>
          <p className={`text-xs ${ui.muted}`}>{t('sl.depositRuleHint')}</p>
          {dep ? (
            <>
              <div className="grid grid-cols-2 gap-2">
                <Field label={t('sl.depositPct')}><input inputMode="decimal" value={dep.pct} onChange={(e) => setDep({ ...dep, pct: e.target.value })} className={ui.input} /></Field>
                <Field label={t('sl.cancelHours')}><input inputMode="numeric" value={dep.hours} placeholder="—" onChange={(e) => setDep({ ...dep, hours: e.target.value })} className={ui.input} /></Field>
              </div>
              {save(() => void run(() => rpc('sl_deposit_rules_save', { p_branch: branch.id, p_deposit_pct: parsePercent(dep.pct || '0'), p_cancel_hours: dep.hours.trim() ? Number(dep.hours) || 0 : null }), t('sl.saved'), () => setDep(null)), () => setDep(null))}
            </>
          ) : <p className="text-sm">{Number(st.deposit_pct) > 0 ? t('sl.depositRuleN', { n: Number(st.deposit_pct), h: st.cancel_hours ?? 0 }) : t('sl.depositOff')}</p>}
        </Block>
      )}

      {p['salon.consent_setup'] && (
        <Block title={`✍️ ${t('sl.consent')}`} action={consent === null && editBtn(() => setConsent(st.consent_text ?? ''))}>
          {consent !== null ? (
            <>
              <textarea rows={8} maxLength={8000} value={consent} placeholder={t('sl.consentTextHint')} aria-label={t('sl.consent')} onChange={(e) => setConsent(e.target.value)} className={ui.input} />
              {save(() => void run(() => rpc('sl_consent_text_save', { p_branch: branch.id, p_text: consent.trim() || null }), t('sl.saved'), () => setConsent(null)), () => setConsent(null))}
            </>
          ) : <p className={`whitespace-pre-line text-sm ${st.consent_text ? '' : ui.muted}`}>{st.consent_text || t('sl.consentNoText')}</p>}
        </Block>
      )}
    </div>
  );
}
