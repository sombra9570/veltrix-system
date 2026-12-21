'use client';
// Gimnasio y academia: planes con su precio (permiso "Configurar planes y precios") y clases o grupos con su horario,
// cupo e instructor o docente (permiso "Configurar clases y grupos"). Un grupo con plan es el grupo de un curso;
// sin plan, es una clase abierta que se reserva. En gimnasio, un plan puede ser una clase de prueba (una sola vez, a quien
// todavía no fue socio) o un paquete de entrenamiento personal con la comisión del entrenador por sesión; un plan por
// período puede ser familiar (cupos). Cada clase abierta puede tener su plazo para cancelar y su penalidad, y cada clase
// su pago al instructor. Convenios de empresa (permiso "Configurar convenios") y consentimiento (permiso "Configurar
// el consentimiento"). Todo es opcional: si no se configura, no se aplica.
import { useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { parseAmount, parsePercent } from '../../_nucleo/datos/format';
import { mbError, word, WEEKDAYS, type Agreement, type Group, type MbBranch, type Plan, type Setup } from './tipos';

type PlanUse = 'normal' | 'trial' | 'personal';
type PlanForm = { id: string | null; name: string; kind: Plan['kind']; days: string; sessions: string; price: string; fee: string; periods: string; group: boolean; use: PlanUse; commission: string; seats: string };
type GroupForm = {
  id: string | null; name: string; plan: string; staff: string; capacity: string; weekdays: number[]; start: string; end: string; startsOn: string; endsOn: string;
  cancelHours: string; penaltyDays: string; pay: string;
};

export function Planes({ branch, setup, onChanged, flash, fmt, soloLectura }: {
  branch: MbBranch; setup: Setup; onChanged: () => void; flash: (ok: boolean, text: string) => void; fmt: (n: number) => string; soloLectura: boolean;
}) {
  const { t } = useT();
  const p = branch.perms;
  const edu = branch.kind === 'education';
  const [busy, setBusy] = useState(false);
  const [plan, setPlan] = useState<PlanForm | null>(null);
  const [group, setGroup] = useState<GroupForm | null>(null);
  const [agreement, setAgreement] = useState<{ id: string | null; name: string; discount: string } | null>(null);
  const [consent, setConsent] = useState<{ text: string; required: boolean } | null>(null);

  const run = async (fn: () => Promise<unknown>, ok: string, after: () => void) => {
    setBusy(true);
    try { await fn(); flash(true, ok); after(); onChanged(); }
    catch (e) { flash(false, mbError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  const savePlan = () => {
    if (!plan) return;
    const price = parseAmount(plan.price || '');
    const fee = plan.fee.trim() ? parseAmount(plan.fee) : 0;
    if (Number.isNaN(price) || price < 0 || Number.isNaN(fee) || fee < 0) return flash(false, t('cash.invalidAmount'));
    void run(() => rpc('mb_plan_save', {
      p_id: plan.id, p_branch: branch.id, p_name: plan.name.trim(), p_kind: plan.kind, p_period_days: Number(plan.days) || 0,
      p_sessions: plan.kind === 'sessions' ? Number(plan.sessions) || 0 : null, p_price: price, p_enrollment_fee: fee,
      p_periods: plan.kind === 'period' && plan.periods.trim() ? Number(plan.periods) : null, p_requires_group: plan.use === 'normal' && plan.group,
      p_trial: plan.use === 'trial', p_personal: plan.use === 'personal',
      p_commission_pct: plan.use === 'personal' && plan.commission.trim() ? parsePercent(plan.commission) : 0,
      p_seats: plan.use === 'normal' && plan.kind === 'period' && !plan.group ? Math.max(1, Number(plan.seats) || 1) : 1,
    }), t('mb.planSaved'), () => setPlan(null));
  };
  const saveGroup = () => {
    if (!group) return;
    const pay = group.pay.trim() ? parseAmount(group.pay) : 0;
    if (Number.isNaN(pay) || pay < 0) return flash(false, t('cash.invalidAmount'));
    void run(() => rpc('mb_group_save', {
      p_id: group.id, p_branch: branch.id, p_name: group.name.trim(), p_plan: group.plan || null, p_staff: group.staff || null,
      p_capacity: Number(group.capacity) || 0, p_weekdays: group.weekdays, p_start: group.start, p_end: group.end,
      p_starts_on: group.startsOn, p_ends_on: group.endsOn || null,
      p_cancel_hours: !group.plan && group.cancelHours.trim() ? Number(group.cancelHours) || 0 : null,
      p_penalty_days: !group.plan && group.cancelHours.trim() ? Number(group.penaltyDays) || 0 : 0,
      p_pay_per_class: pay,
    }), t('mb.groupSaved'), () => setGroup(null));
  };
  const saveAgreement = () => {
    if (!agreement) return;
    const d = parseAmount(agreement.discount || '');
    if (Number.isNaN(d) || d <= 0 || d > 90) return flash(false, t('mb.e.agreementDiscount'));
    void run(() => rpc('mb_agreement_save', { p_id: agreement.id, p_branch: branch.id, p_name: agreement.name.trim(), p_discount: d }),
      t('mb.agreementSaved'), () => setAgreement(null));
  };
  const removeAgreement = (x: Agreement) => {
    if (!window.confirm(t('mb.removeAsk', { name: x.name }))) return;
    void run(() => rpc('mb_agreement_remove', { p_id: x.id }), t('mb.removed'), () => setAgreement(null));
  };
  const saveConsent = () => {
    if (!consent) return;
    void run(() => rpc('mb_settings_save', { p_branch: branch.id, p_consent_text: consent.text.trim() || null, p_consent_required: consent.required }),
      t('mb.consentSaved'), () => setConsent(null));
  };
  const removePlan = (x: Plan) => {
    if (!window.confirm(t('mb.removeAsk', { name: x.name }))) return;
    void run(() => rpc('mb_plan_remove', { p_id: x.id }), t('mb.removed'), () => setPlan(null));
  };
  const removeGroup = (x: Group) => {
    if (!window.confirm(t('mb.removeAsk', { name: x.name }))) return;
    void run(() => rpc('mb_group_remove', { p_id: x.id }), t('mb.removed'), () => setGroup(null));
  };
  const planInfo = (x: Plan) => [
    x.kind === 'sessions' ? t('mb.sessionsIn', { n: x.sessions ?? 0, days: x.period_days }) : t('mb.everyDays', { n: x.period_days }),
    x.periods ? t('mb.periodsN', { n: x.periods }) : '',
    Number(x.enrollment_fee) > 0 ? t('mb.withFee', { amount: fmt(x.enrollment_fee) }) : '',
    x.requires_group ? word(t, branch.kind, 'group') : '',
    x.trial ? t('mb.use.trial') : '',
    x.personal ? `${t('mb.use.personal')}${Number(x.commission_pct) > 0 ? ` · ${t('mb.commissionN', { n: Number(x.commission_pct) })}` : ''}` : '',
    x.seats > 1 ? t('mb.familySeats', { n: x.seats }) : '',
  ].filter(Boolean).join(' · ');
  const days = (wd: number[]) => wd.map((d) => t(`mb.wd.${d}` as DictKey)).join(' ');
  const edit = !soloLectura;

  return (
    <div className="space-y-4">
      {p['members.plans'] && (
        <Card className="space-y-3">
          <div className="flex items-center justify-between gap-2">
            <h3 className="font-bold">🏷️ {word(t, branch.kind, 'plans')}</h3>
            {edit && !plan && <button type="button" onClick={() => setPlan({ id: null, name: '', kind: 'period', days: '30', sessions: '10', price: '', fee: '', periods: '', group: edu, use: 'normal', commission: '', seats: '1' })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('mb.newPlan')}</button>}
          </div>
          {plan && (
            <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
              <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
                <div className="col-span-2"><label className={ui.label}>{t('mb.planName')}</label><input value={plan.name} maxLength={60} onChange={(e) => setPlan({ ...plan, name: e.target.value })} className={ui.input} /></div>
                {!edu && (
                  <div className="col-span-2"><label className={ui.label}>{t('mb.planUse')}</label>
                    <select value={plan.use} onChange={(e) => { const use = e.target.value as PlanUse; setPlan({ ...plan, use, kind: use === 'personal' ? 'sessions' : plan.kind }); }} className={ui.input}>
                      <option value="normal">{t('mb.use.normal')}</option>
                      <option value="trial">{t('mb.use.trial')}</option>
                      <option value="personal">{t('mb.use.personal')}</option>
                    </select>
                  </div>
                )}
                <div className="col-span-2"><label className={ui.label}>{t('mb.planKind')}</label>
                  <select value={plan.kind} disabled={plan.use === 'personal'} onChange={(e) => setPlan({ ...plan, kind: e.target.value as Plan['kind'] })} className={ui.input}>
                    <option value="period">{t('mb.kind.period')}</option>
                    <option value="sessions">{t('mb.kind.sessions')}</option>
                  </select>
                </div>
                <div><label className={ui.label}>{plan.kind === 'sessions' ? t('mb.validDays') : t('mb.periodDays')}</label><input inputMode="numeric" value={plan.days} onChange={(e) => setPlan({ ...plan, days: e.target.value })} className={ui.input} /></div>
                {plan.kind === 'sessions'
                  ? <div><label className={ui.label}>{t('mb.sessions')}</label><input inputMode="numeric" value={plan.sessions} onChange={(e) => setPlan({ ...plan, sessions: e.target.value })} className={ui.input} /></div>
                  : <div><label className={ui.label}>{t('mb.periodsCount')}</label><input inputMode="numeric" value={plan.periods} placeholder={t('mb.noLimit')} onChange={(e) => setPlan({ ...plan, periods: e.target.value })} className={ui.input} /></div>}
                <div><label className={ui.label}>{t('mb.price')}</label><input inputMode="decimal" value={plan.price} onChange={(e) => setPlan({ ...plan, price: e.target.value })} className={ui.input} /></div>
                <div><label className={ui.label}>{t('mb.enrollmentFee')}</label><input inputMode="decimal" value={plan.fee} placeholder="0" onChange={(e) => setPlan({ ...plan, fee: e.target.value })} className={ui.input} /></div>
                {plan.use === 'personal' && (
                  <div><label className={ui.label}>{t('mb.commissionPct')}</label><input inputMode="decimal" value={plan.commission} placeholder="0" onChange={(e) => setPlan({ ...plan, commission: e.target.value })} className={ui.input} /></div>
                )}
              </div>
              {plan.use === 'trial' && <p className={`text-xs ${ui.muted}`}>{t('mb.trialHint')}</p>}
              {plan.use === 'personal' && <p className={`text-xs ${ui.muted}`}>{t('mb.personalHint')}</p>}
              {plan.use === 'normal' && <label className="flex items-center gap-2 text-sm"><input type="checkbox" checked={plan.group} onChange={(e) => setPlan({ ...plan, group: e.target.checked })} /> {t('mb.requiresGroup')}</label>}
              {plan.use === 'normal' && plan.kind === 'period' && !plan.group && (
                <div className="flex flex-wrap items-end gap-2">
                  <div><label className={ui.label}>{t('mb.seats')}</label><input inputMode="numeric" value={plan.seats} onChange={(e) => setPlan({ ...plan, seats: e.target.value })} className={`${ui.input} !w-24`} /></div>
                  <p className={`flex-1 text-xs ${ui.muted}`}>{t('mb.seatsHint')}</p>
                </div>
              )}
              <div className="flex gap-2">
                <button type="button" disabled={busy || !plan.name.trim()} onClick={savePlan} className={`${ui.btnPrimary} flex-1`}>{busy ? t('common.wait') : t('prod.save')}</button>
                <button type="button" onClick={() => setPlan(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
              </div>
            </div>
          )}
          {setup.plans.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('mb.noPlans')}</p> : (
            <ul className="divide-y divide-slate-200 dark:divide-slate-800">
              {setup.plans.map((x) => (
                <li key={x.id} className="flex items-center justify-between gap-2 py-2 text-sm">
                  <span className="min-w-0"><b>{x.name}</b> <span className={ui.muted}>· {planInfo(x)} · {t('mb.activeN', { n: x.active })}</span></span>
                  <span className="flex shrink-0 items-center gap-2">
                    <b>{fmt(x.price)}</b>
                    {edit && <button type="button" onClick={() => setPlan({ id: x.id, name: x.name, kind: x.kind, days: String(x.period_days), sessions: String(x.sessions ?? 10), price: String(x.price), fee: String(x.enrollment_fee || ''), periods: x.periods ? String(x.periods) : '', group: x.requires_group, use: x.trial ? 'trial' : x.personal ? 'personal' : 'normal', commission: Number(x.commission_pct) > 0 ? String(x.commission_pct) : '', seats: String(x.seats || 1) })} className={`text-xs ${ui.muted} hover:underline`}>✏️</button>}
                    {edit && x.active === 0 && <button type="button" disabled={busy} onClick={() => removePlan(x)} aria-label={t('pos.removeItem')} className={`text-xs ${ui.muted} hover:underline`}>✕</button>}
                  </span>
                </li>
              ))}
            </ul>
          )}
        </Card>
      )}

      {p['members.groups'] && (
        <Card className="space-y-3">
          <div className="flex items-center justify-between gap-2">
            <h3 className="font-bold">📅 {word(t, branch.kind, 'groups')}</h3>
            {edit && !group && <button type="button" onClick={() => setGroup({ id: null, name: '', plan: edu ? (setup.plans.find((x) => x.requires_group)?.id ?? '') : '', staff: '', capacity: '20', weekdays: [1, 3, 5], start: '18:00', end: '19:00', startsOn: branch.today, endsOn: '', cancelHours: '', penaltyDays: '0', pay: '' })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('mb.newGroup')}</button>}
          </div>
          {group && (
            <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
              <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
                <div className="col-span-2"><label className={ui.label}>{t('mb.groupName')}</label><input value={group.name} maxLength={60} onChange={(e) => setGroup({ ...group, name: e.target.value })} className={ui.input} /></div>
                <div className="col-span-2"><label className={ui.label}>{word(t, branch.kind, 'plan')}</label>
                  <select value={group.plan} onChange={(e) => setGroup({ ...group, plan: e.target.value })} className={ui.input}>
                    <option value="">{t('mb.openClassOption')}</option>
                    {setup.plans.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
                  </select>
                </div>
                <div className="col-span-2"><label className={ui.label}>{word(t, branch.kind, 'staff')}</label>
                  <select value={group.staff} onChange={(e) => setGroup({ ...group, staff: e.target.value })} className={ui.input}>
                    <option value="">—</option>
                    {setup.staff.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
                  </select>
                </div>
                <div><label className={ui.label}>{t('mb.capacity')}</label><input inputMode="numeric" value={group.capacity} onChange={(e) => setGroup({ ...group, capacity: e.target.value })} className={ui.input} /></div>
                <div />
                <div><label className={ui.label}>{t('mb.from')}</label><input type="time" value={group.start} onChange={(e) => setGroup({ ...group, start: e.target.value })} className={ui.input} /></div>
                <div><label className={ui.label}>{t('mb.to')}</label><input type="time" value={group.end} onChange={(e) => setGroup({ ...group, end: e.target.value })} className={ui.input} /></div>
                <div><label className={ui.label}>{t('mb.startsOn')}</label><input type="date" value={group.startsOn} onChange={(e) => e.target.value && setGroup({ ...group, startsOn: e.target.value })} className={ui.input} /></div>
                <div><label className={ui.label}>{t('mb.endsOnOptional')}</label><input type="date" value={group.endsOn} min={group.startsOn} onChange={(e) => setGroup({ ...group, endsOn: e.target.value })} className={ui.input} /></div>
                <div><label className={ui.label}>{t('mb.payPerClass')}</label><input inputMode="decimal" value={group.pay} placeholder="0" onChange={(e) => setGroup({ ...group, pay: e.target.value })} className={ui.input} /></div>
                {!edu && !group.plan && <>
                  <div><label className={ui.label}>{t('mb.cancelHours')}</label><input inputMode="numeric" value={group.cancelHours} placeholder={t('mb.noPenalty')} onChange={(e) => setGroup({ ...group, cancelHours: e.target.value })} className={ui.input} /></div>
                  <div><label className={ui.label}>{t('mb.penaltyDays')}</label><input inputMode="numeric" value={group.penaltyDays} disabled={!group.cancelHours.trim()} onChange={(e) => setGroup({ ...group, penaltyDays: e.target.value })} className={ui.input} /></div>
                </>}
              </div>
              {!edu && !group.plan && <p className={`text-xs ${ui.muted}`}>{t('mb.penaltyHint')}</p>}
              <div className="flex flex-wrap gap-1" role="group" aria-label={t('mb.weekdays')}>
                {WEEKDAYS.map((d) => {
                  const on = group.weekdays.includes(d);
                  return (
                    <button key={d} type="button" aria-pressed={on} onClick={() => setGroup({ ...group, weekdays: on ? group.weekdays.filter((x) => x !== d) : [...group.weekdays, d].sort() })}
                      className={`rounded-lg px-3 py-1.5 text-sm font-bold ${on ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
                      {t(`mb.wd.${d}` as DictKey)}
                    </button>
                  );
                })}
              </div>
              <div className="flex gap-2">
                <button type="button" disabled={busy || !group.name.trim() || group.weekdays.length === 0} onClick={saveGroup} className={`${ui.btnPrimary} flex-1`}>{busy ? t('common.wait') : t('prod.save')}</button>
                <button type="button" onClick={() => setGroup(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
              </div>
            </div>
          )}
          {setup.groups.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('mb.noGroups')}</p> : (
            <ul className="divide-y divide-slate-200 dark:divide-slate-800">
              {setup.groups.map((x) => (
                <li key={x.id} className="flex items-center justify-between gap-2 py-2 text-sm">
                  <span className="min-w-0">
                    <b>{x.name}</b>{' '}
                    <span className={ui.muted}>· {days(x.weekdays)} {x.start_time}–{x.end_time}{x.staff ? ` · ${x.staff}` : ''}
                      {x.cancel_hours ? ` · ${t('mb.cancelHoursN', { n: x.cancel_hours })}` : ''}{Number(x.pay_per_class) > 0 ? ` · ${t('mb.payPerClassN', { amount: fmt(x.pay_per_class) })}` : ''}
                      {' · '}{x.plan_id ? `${setup.plans.find((pl) => pl.id === x.plan_id)?.name ?? ''} · ${t('mb.taken', { n: x.enrolled ?? 0, cap: x.capacity })}` : `${t('mb.openClass')} · ${t('mb.capacityN', { n: x.capacity })}`}
                    </span>
                  </span>
                  {edit && (
                    <span className="flex shrink-0 items-center gap-2">
                      <button type="button" onClick={() => setGroup({ id: x.id, name: x.name, plan: x.plan_id ?? '', staff: x.staff_id ?? '', capacity: String(x.capacity), weekdays: x.weekdays, start: x.start_time, end: x.end_time, startsOn: x.starts_on, endsOn: x.ends_on ?? '', cancelHours: x.cancel_hours ? String(x.cancel_hours) : '', penaltyDays: String(x.penalty_days ?? 0), pay: Number(x.pay_per_class) > 0 ? String(x.pay_per_class) : '' })} className={`text-xs ${ui.muted} hover:underline`}>✏️</button>
                      {!x.enrolled && <button type="button" disabled={busy} onClick={() => removeGroup(x)} aria-label={t('pos.removeItem')} className={`text-xs ${ui.muted} hover:underline`}>✕</button>}
                    </span>
                  )}
                </li>
              ))}
            </ul>
          )}
        </Card>
      )}

      {p['members.agreements'] && (
        <Card className="space-y-3">
          <div className="flex items-center justify-between gap-2">
            <h3 className="font-bold">🏢 {t('mb.agreements')}</h3>
            {edit && !agreement && <button type="button" onClick={() => setAgreement({ id: null, name: '', discount: '' })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('mb.newAgreement')}</button>}
          </div>
          {agreement && (
            <div className="flex flex-wrap items-end gap-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
              <div className="min-w-0 flex-1"><label className={ui.label}>{t('mb.agreementName')}</label><input value={agreement.name} maxLength={80} onChange={(e) => setAgreement({ ...agreement, name: e.target.value })} className={ui.input} /></div>
              <div><label className={ui.label}>{t('mb.discountPct')}</label><input inputMode="decimal" value={agreement.discount} onChange={(e) => setAgreement({ ...agreement, discount: e.target.value })} className={`${ui.input} !w-24`} /></div>
              <button type="button" disabled={busy || !agreement.name.trim()} onClick={saveAgreement} className={ui.btnPrimary}>{t('prod.save')}</button>
              <button type="button" onClick={() => setAgreement(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
            </div>
          )}
          {setup.agreements.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('mb.noAgreements')}</p> : (
            <ul className="divide-y divide-slate-200 dark:divide-slate-800">
              {setup.agreements.map((x) => (
                <li key={x.id} className="flex items-center justify-between gap-2 py-2 text-sm">
                  <span><b>{x.name}</b> <span className={ui.muted}>· {t('mb.discountN', { n: Number(x.discount_pct) })}</span></span>
                  {edit && (
                    <span className="flex shrink-0 items-center gap-2">
                      <button type="button" onClick={() => setAgreement({ id: x.id, name: x.name, discount: String(x.discount_pct) })} className={`text-xs ${ui.muted} hover:underline`}>✏️</button>
                      <button type="button" disabled={busy} onClick={() => removeAgreement(x)} aria-label={t('pos.removeItem')} className={`text-xs ${ui.muted} hover:underline`}>✕</button>
                    </span>
                  )}
                </li>
              ))}
            </ul>
          )}
        </Card>
      )}

      {p['members.consent_setup'] && (
        <Card className="space-y-3">
          <div className="flex items-center justify-between gap-2">
            <h3 className="font-bold">✍️ {t('mb.consent')}</h3>
            {edit && !consent && <button type="button" onClick={() => setConsent({ text: setup.settings?.consent_text ?? '', required: !!setup.settings?.consent_required })} className={`${ui.btnGhost} !py-1.5 text-sm`}>✏️ {t('mb.edit')}</button>}
          </div>
          {consent ? (
            <div className="space-y-2">
              <textarea value={consent.text} maxLength={6000} rows={8} onChange={(e) => setConsent({ ...consent, text: e.target.value })} aria-label={t('mb.consent')} className={ui.input} />
              <label className="flex items-center gap-2 text-sm"><input type="checkbox" checked={consent.required} onChange={(e) => setConsent({ ...consent, required: e.target.checked })} /> {t('mb.consentRequired')}</label>
              <div className="flex gap-2">
                <button type="button" disabled={busy} onClick={saveConsent} className={`${ui.btnPrimary} flex-1`}>{busy ? t('common.wait') : t('prod.save')}</button>
                <button type="button" onClick={() => setConsent(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
              </div>
            </div>
          ) : setup.settings?.consent_text ? (
            <>
              <p className={`line-clamp-4 whitespace-pre-line text-sm ${ui.muted}`}>{setup.settings.consent_text}</p>
              <p className="text-sm">{setup.settings.consent_required ? `🔒 ${t('mb.consentRequired')}` : t('mb.consentOptional')}</p>
            </>
          ) : <p className={`text-sm ${ui.muted}`}>{t('mb.noConsent')}</p>}
        </Card>
      )}
    </div>
  );
}
