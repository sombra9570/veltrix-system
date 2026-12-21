'use client';
// Gimnasio y academia: ficha de una membresía o inscripción. Ingreso, renovar, congelar y descongelar, dar de baja,
// reservar clases o anotar en la lista de espera (gimnasio), cuotas con su saldo (se cobran en caja o con el cobrador),
// notas y certificado (academia), sesiones de entrenamiento personal y ficha de progreso; beneficiarios del plan
// familiar, penalidades de clase, consentimiento firmado, cambio de plan y carnet con QR (opcionales, cada uno con su permiso).
// Cada acción aparece solo si el rol tiene su permiso (la base lo vuelve a revisar).
import { useCallback, useEffect, useState, type ReactNode } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { Loading } from '../../_nucleo/interfaz/fit';
import { parseAmount } from '../../_nucleo/datos/format';
import { ConsentForm, printCard, printConsent } from './consentimiento';
import { mbError, plusDays, stateTone, word, TRAINER_ROLES, type Certificate, type Detail, type MbBranch, type ScheduleItem, type Setup } from './tipos';

type ProgressForm = { weight: string; fat: string; muscle: string; waist: string; goal: string; note: string };
type MemberForm = { name: string; phone: string; doc: string; birth: string };

export function Ficha({ membershipId, branch, setup, onClose, onChanged, flash, fmt, soloLectura }: {
  membershipId: string; branch: MbBranch; setup: Setup; onClose: () => void; onChanged: () => void;
  flash: (ok: boolean, text: string) => void; fmt: (n: number) => string; soloLectura: boolean;
}) {
  const { t } = useT();
  const [d, setD] = useState<Detail | null>(null);
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);
  const [freeze, setFreeze] = useState<{ until: string; note: string } | null>(null);
  const [cancel, setCancel] = useState<string | null>(null);
  const [grade, setGrade] = useState<{ label: string; score: string; max: string } | null>(null);
  const [finalScore, setFinalScore] = useState<string | null>(null);
  const [classes, setClasses] = useState<ScheduleItem[] | null>(null);
  const [progress, setProgress] = useState<ProgressForm | null>(null);
  const [trainerNew, setTrainerNew] = useState<string | null>(null);
  const [member, setMember] = useState<MemberForm | null>(null);
  const [newPlan, setNewPlan] = useState<string | null>(null);
  const [signing, setSigning] = useState(false);

  const load = useCallback(() => {
    rpc<Detail>('mb_member_detail', { p_membership: membershipId })
      .then((x) => { setD(x); setErr(''); })
      .catch((e) => setErr(mbError((e as Error).message, t)));
  }, [membershipId, t]);
  useEffect(() => { load(); }, [load]);

  const p = d?.perms ?? {};
  const canBook = branch.kind === 'gym' && !!p['members.book'] && d?.membership.status === 'active';
  // Clases abiertas de los próximos 7 días para reservar
  useEffect(() => {
    if (!canBook || classes) return;
    rpc<ScheduleItem[]>('mb_schedule', { p_branch: branch.id, p_from: branch.today, p_days: 7 })
      .then((list) => setClasses((list ?? []).filter((c) => !c.course)))
      .catch(() => setClasses([]));
  }, [canBook, classes, branch.id, branch.today]);

  const run = async (fn: () => Promise<unknown>, ok: string, after?: () => void) => {
    setBusy(true);
    try { await fn(); flash(true, ok); after?.(); load(); onChanged(); }
    catch (e) { flash(false, mbError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  if (err) return <Card className="space-y-2"><p className="text-sm text-red-600 dark:text-red-400">{err}</p><button type="button" onClick={onClose} className={ui.btnGhost}>{t('common.back')}</button></Card>;
  if (!d) return <Loading />;
  const m = d.membership;
  const edit = !soloLectura;
  const active = m.status === 'active';
  const frozenNow = !!m.frozen_until && m.frozen_until >= branch.today && !!m.frozen_from;
  const canGrade = branch.kind === 'education' && !!p['members.grades'] && !!d.group?.mine && m.certificate_no == null;
  const canWait = !!p['members.waitlist'];
  const consentText = setup.settings?.consent_text ?? null;
  // Cambio de plan: solo entre planes por período (no cursos, prueba, personal ni familiar)
  const changeTargets = setup.plans.filter((x) => x.id !== d.plan.id && x.kind === 'period' && !x.trial && !x.personal && !x.requires_group && x.periods == null && x.seats <= 1);
  const canChange = !!p['members.change_plan'] && d.plan.kind === 'period' && !d.plan.trial && d.plan.periods == null && d.seats <= 1 && !d.titular && !d.group;
  const addMember = () => {
    if (!member) return;
    void run(() => rpc('mb_family_add', { p_membership: m.id, p_name: member.name.trim(), p_phone: member.phone.trim() || null, p_doc: member.doc.trim(), p_birth: member.birth || null }),
      t('mb.familyAdded'), () => setMember(null));
  };
  const changePlan = () => {
    const target = setup.plans.find((x) => x.id === newPlan);
    if (!target || !window.confirm(t('mb.changePlanAsk', { plan: target.name }))) return;
    setBusy(true);
    rpc<{ difference: number; days_added: number }>('mb_change_plan', { p_membership: m.id, p_plan: target.id })
      .then((r) => {
        flash(true, r.difference > 0 ? t('mb.changedCharge', { amount: fmt(r.difference) }) : r.days_added > 0 ? t('mb.changedDays', { n: r.days_added }) : t('mb.changed'));
        setNewPlan(null); load(); onChanged();
      })
      .catch((e) => flash(false, mbError((e as Error).message, t)))
      .finally(() => setBusy(false));
  };
  const trainers = setup.staff.filter((x, i, all) => TRAINER_ROLES.includes(x.role) && all.findIndex((y) => y.id === x.id) === i);
  const num = (v: string) => (v.trim() ? parseAmount(v) : null);
  const saveProgress = () => {
    if (!progress) return;
    const vals = [num(progress.weight), num(progress.fat), num(progress.muscle), num(progress.waist)];
    if (vals.some((v) => v !== null && Number.isNaN(v))) return flash(false, t('mb.e.progressValue'));
    void run(() => rpc('mb_progress_save', {
      p_membership: m.id, p_weight: vals[0], p_body_fat: vals[1], p_muscle: vals[2], p_waist: vals[3],
      p_goal: progress.goal.trim() || null, p_note: progress.note.trim() || null,
    }), t('mb.progressSaved'), () => setProgress(null));
  };

  const printCertificate = async () => {
    try {
      const c = await rpc<Certificate>('mb_certificate', { p_membership: m.id });
      const w = window.open('', '_blank', 'width=800,height=600');
      if (!w) return;
      const esc = (s: string | number | null | undefined) => String(s ?? '').replace(/[&<>"]/g, (ch) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[ch] as string));
      w.document.write(`<html><head><title>${esc(t('mb.certificate'))} ${esc(c.certificate_no)}</title></head>
        <body style="font-family:Georgia,serif;text-align:center;padding:48px">
        <h2>${esc(c.company)}</h2><h1>${esc(t('mb.certificate'))}</h1>
        <p>${esc(t('mb.cert.text', { student: c.student, course: c.course }))}</p>
        <p>${esc(c.group ?? '')} · ${esc(c.starts_on)} – ${esc(c.ends_on)}</p>
        <p>${esc(t('mb.finalScore'))}: <b>${esc(c.final_score)}</b></p>
        <p>${esc(t('mb.attendance'))}: ${esc(c.attendance.present)} / ${esc(c.attendance.total)}</p>
        <p>${esc(t('mb.certNo', { n: c.certificate_no }))} · ${esc(c.certified_at.slice(0, 10))}</p>
        ${c.teacher ? `<p style="margin-top:64px">______________________<br>${esc(c.teacher)}</p>` : ''}
        </body></html>`);
      w.document.close(); w.print();
    } catch (e) { flash(false, mbError((e as Error).message, t)); }
  };

  const section = (title: string, children: ReactNode) => (
    <Card className="space-y-2"><h3 className="font-bold">{title}</h3>{children}</Card>
  );

  return (
    <div className="space-y-4">
      <button type="button" onClick={onClose} className={`text-sm ${ui.muted} hover:underline`}>← {word(t, branch.kind, 'members')}</button>
      <Card className="space-y-2">
        <div className="flex flex-wrap items-start justify-between gap-2">
          <div className="min-w-0">
            <h2 className="text-lg font-extrabold">{d.customer.name}</h2>
            <p className={`text-sm ${ui.muted}`}>{d.customer.doc ? `${t('mb.doc')} ${d.customer.doc}` : ''}{d.customer.phone ? ` · ${d.customer.phone}` : ''}</p>
          </div>
          <span className={`rounded-full px-2 py-0.5 text-xs font-bold ${stateTone[d.state]}`}>{t(`mb.s.${d.state}` as DictKey)}</span>
        </div>
        <div className="grid grid-cols-2 gap-x-4 gap-y-1 text-sm sm:grid-cols-3">
          <p>{word(t, branch.kind, 'plan')}: <b>{d.plan.name}</b></p>
          {d.group && <p>{word(t, branch.kind, 'group')}: <b>{d.group.name}</b>{d.group.staff ? ` · ${d.group.staff}` : ''}</p>}
          {d.trainer && <p>{t('mb.trainer')}: <b>{d.trainer.name}</b></p>}
          {d.titular && <p>{t('mb.titular')}: <b>{d.titular.name}</b></p>}
          {d.agreement && <p>{t('mb.agreement')}: <b>{d.agreement.name}</b> · {t('mb.discountN', { n: Number(d.agreement.discount_pct) })}</p>}
          {d.birth_date && <p>{t('mb.birthDate')}: <b>{d.birth_date}</b></p>}
          <p>{t('mb.startsOn')}: <b>{m.starts_on}</b></p>
          <p>{t('mb.endsOnLabel')}: <b>{m.ends_on}</b></p>
          {m.sessions_left != null && <p>{t('mb.sessions')}: <b>{m.sessions_left}</b></p>}
          <p>{t('mb.pricePeriod')}: <b>{fmt(m.price)}</b></p>
          {d.plan.periods != null && <p>{t('mb.periodsOf', { n: m.periods_issued, total: d.plan.periods })}</p>}
          {frozenNow && <p>❄️ {t('mb.frozenUntil', { date: m.frozen_until ?? '' })}{m.freeze_note ? ` · ${m.freeze_note}` : ''}</p>}
          {m.cancel_reason && <p>{t('mb.cancelReason')}: {m.cancel_reason}</p>}
        </div>
        {d.debt > 0 && <p className="text-sm font-bold text-red-600 dark:text-red-400">{t('mb.owesPayAtDesk', { amount: fmt(d.debt) })}</p>}
        {edit && active && (
          <div className="flex flex-wrap gap-2 pt-1">
            {p['members.checkin'] && branch.kind === 'gym' && (
              <button type="button" disabled={busy || d.state !== 'active' || d.debt > 0} onClick={() => void run(() => rpc('mb_checkin', { p_membership: m.id }), t('mb.checkedIn'))} className={ui.btnPrimary}>🚪 {t('mb.checkin')}</button>
            )}
            {p['members.renew'] && !d.plan.trial && (
              <button type="button" disabled={busy} onClick={() => { if (window.confirm(t('mb.renewAsk', { amount: fmt(m.price) }))) void run(() => rpc('mb_renew', { p_membership: m.id }), t('mb.renewed')); }} className={ui.btnGhost}>🔁 {t('mb.renew')}</button>
            )}
            {p['members.freeze'] && !frozenNow && (
              <button type="button" disabled={busy} onClick={() => setFreeze({ until: plusDays(branch.today, 6), note: '' })} className={ui.btnGhost}>❄️ {t('mb.freeze')}</button>
            )}
            {p['members.freeze'] && frozenNow && (
              <button type="button" disabled={busy} onClick={() => void run(() => rpc('mb_unfreeze', { p_membership: m.id }), t('mb.unfrozen'))} className={ui.btnGhost}>🔥 {t('mb.unfreeze')}</button>
            )}
            {canChange && changeTargets.length > 0 && newPlan === null && (
              <button type="button" disabled={busy} onClick={() => setNewPlan(changeTargets[0].id)} className={ui.btnGhost}>🔀 {t('mb.changePlan')}</button>
            )}
            {p['members.card'] && branch.kind === 'gym' && (
              <button type="button" disabled={busy} onClick={() => void printCard(m.id, false, t, flash).then(load)} className={ui.btnGhost}>🪪 {t('mb.card')}</button>
            )}
            {p['members.cancel'] && (
              <button type="button" disabled={busy} onClick={() => setCancel('')} className={`${ui.btnGhost} text-red-600 dark:text-red-400`}>✖ {t('mb.cancel')}</button>
            )}
          </div>
        )}
        {newPlan !== null && (
          <div className="flex flex-wrap items-end gap-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
            <div className="min-w-0 flex-1"><label className={ui.label}>{t('mb.newPlanFor')}</label>
              <select value={newPlan} onChange={(e) => setNewPlan(e.target.value)} className={ui.input}>
                {changeTargets.map((x) => <option key={x.id} value={x.id}>{x.name} · {fmt(x.price)}</option>)}
              </select>
            </div>
            <button type="button" disabled={busy} onClick={changePlan} className={ui.btnPrimary}>{t('mb.changePlan')}</button>
            <button type="button" onClick={() => setNewPlan(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
            <p className={`w-full text-xs ${ui.muted}`}>{t('mb.changePlanHint')}</p>
          </div>
        )}
        {d.card && p['members.card'] && edit && (
          <p className={`text-xs ${ui.muted}`}>🪪 {d.card} · <button type="button" disabled={busy}
            onClick={() => { if (window.confirm(t('mb.cardNewAsk'))) void printCard(m.id, true, t, flash).then(load); }} className="hover:underline">{t('mb.cardNew')}</button></p>
        )}
        {freeze && (
          <div className="grid grid-cols-2 gap-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
            <div><label className={ui.label}>{t('mb.freezeUntil')}</label><input type="date" value={freeze.until} min={branch.today} max={plusDays(branch.today, 120)} onChange={(e) => e.target.value && setFreeze({ ...freeze, until: e.target.value })} className={ui.input} /></div>
            <div><label className={ui.label}>{t('mb.reason')}</label><input value={freeze.note} maxLength={200} onChange={(e) => setFreeze({ ...freeze, note: e.target.value })} className={ui.input} /></div>
            <button type="button" disabled={busy} onClick={() => void run(() => rpc('mb_freeze', { p_membership: m.id, p_until: freeze.until, p_note: freeze.note.trim() || null }), t('mb.frozen'), () => setFreeze(null))} className={ui.btnPrimary}>{t('mb.freeze')}</button>
            <button type="button" onClick={() => setFreeze(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
          </div>
        )}
        {cancel !== null && (
          <div className="space-y-2 rounded-xl border border-red-300 p-3 dark:border-red-900">
            <label className={ui.label}>{t('mb.cancelReason')}</label>
            <input value={cancel} maxLength={200} onChange={(e) => setCancel(e.target.value)} className={ui.input} />
            <p className={`text-xs ${ui.muted}`}>{t('mb.cancelHint')}</p>
            <div className="flex gap-2">
              <button type="button" disabled={busy} onClick={() => void run(() => rpc('mb_cancel', { p_membership: m.id, p_reason: cancel.trim() || null }), t('mb.cancelled'), () => setCancel(null))} className={`${ui.btnPrimary} flex-1 !bg-red-600`}>{t('mb.cancel')}</button>
              <button type="button" onClick={() => setCancel(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
            </div>
          </div>
        )}
      </Card>

      {section(`💳 ${t('mb.dues')}`, (
        <>
          <p className={`text-xs ${ui.muted}`}>{t('mb.duesHint')}</p>
          <ul className="divide-y divide-slate-200 text-sm dark:divide-slate-800">
            {d.dues.map((x) => (
              <li key={x.id} className="flex items-center justify-between gap-2 py-1.5">
                <span>#{x.number} · {x.period_from} → {x.period_to}</span>
                <span className="text-right">
                  <b>{fmt(x.total)}</b>{' '}
                  {x.status === 'cancelled' ? <span className={ui.muted}>· {t('mb.noCharge')}</span>
                    : x.balance > 0.004 ? <span className="font-bold text-red-600 dark:text-red-400">· {t('mb.owes', { amount: fmt(x.balance) })}</span>
                    : <span className="text-emerald-700 dark:text-emerald-300">· {t('mb.paid')}</span>}
                </span>
              </li>
            ))}
          </ul>
          {d.plan_changes.length > 0 && (
            <ul className={`text-xs ${ui.muted}`}>
              {d.plan_changes.map((x) => (
                <li key={x.at}>🔀 {x.at.slice(0, 10)} · {x.from} → {x.to}{x.charge > 0 ? ` · ${fmt(x.charge)}` : ''}{x.days_added > 0 ? ` · ${t('mb.daysAdded', { n: x.days_added })}` : ''}</li>
              ))}
            </ul>
          )}
        </>
      ))}

      {d.seats > 1 && !d.titular && section(`👨‍👩‍👧 ${t('mb.family')} · ${t('mb.familyUsed', { n: d.family.length + 1, total: d.seats })}`, (
        <>
          {d.family.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('mb.noFamily')}</p> : (
            <ul className="divide-y divide-slate-200 text-sm dark:divide-slate-800">
              {d.family.map((f) => (
                <li key={f.id} className="flex items-center justify-between gap-2 py-1.5">
                  <span>{f.name}{f.doc ? ` · ${f.doc}` : ''}</span>
                  {edit && p['members.family'] && (
                    <button type="button" disabled={busy} onClick={() => { if (window.confirm(t('mb.familyRemoveAsk', { name: f.name }))) void run(() => rpc('mb_family_remove', { p_membership: f.id }), t('mb.familyRemoved')); }}
                      className={`text-xs ${ui.muted} hover:underline`}>{t('mb.familyRemove')}</button>
                  )}
                </li>
              ))}
            </ul>
          )}
          {edit && active && p['members.family'] && d.family.length + 1 < d.seats && (member ? (
            <div className="grid grid-cols-2 gap-2">
              <div><label className={ui.label}>{t('mb.doc')}</label><input value={member.doc} maxLength={24} onChange={(e) => setMember({ ...member, doc: e.target.value })} className={ui.input} /></div>
              <div><label className={ui.label}>{t('mb.name')}</label><input value={member.name} maxLength={120} onChange={(e) => setMember({ ...member, name: e.target.value })} className={ui.input} /></div>
              <div><label className={ui.label}>{t('mb.phone')}</label><input inputMode="tel" value={member.phone} maxLength={30} onChange={(e) => setMember({ ...member, phone: e.target.value })} className={ui.input} /></div>
              <div><label className={ui.label}>{t('mb.birthDate')}</label><input type="date" value={member.birth} max={branch.today} onChange={(e) => setMember({ ...member, birth: e.target.value })} className={ui.input} /></div>
              <button type="button" disabled={busy || !member.doc.trim()} onClick={addMember} className={ui.btnPrimary}>{t('mb.familyAdd')}</button>
              <button type="button" onClick={() => setMember(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
            </div>
          ) : <button type="button" onClick={() => setMember({ name: '', phone: '', doc: '', birth: '' })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('mb.familyAdd')}</button>)}
        </>
      ))}

      {d.penalties.length > 0 && section(`⚠️ ${t('mb.penalties')}`, (
        <ul className="divide-y divide-slate-200 text-sm dark:divide-slate-800">
          {d.penalties.map((x) => (
            <li key={x.id} className="flex items-center justify-between gap-2 py-1.5">
              <span>
                {t(x.kind === 'late_cancel' ? 'mb.pen.lateCancel' : 'mb.pen.noShow')} · {x.group} · {x.date}
                {x.session_taken && !x.waived ? ` · ${t('mb.pen.sessionTaken')}` : ''}
                {x.active && x.block_until ? ` · ${t('mb.pen.blockedUntil', { date: x.block_until })}` : ''}
                {x.waived ? ` · ${t('mb.pen.waived')}` : ''}
              </span>
              {edit && !x.waived && p['members.penalty_waive'] && (
                <button type="button" disabled={busy} onClick={() => { const note = window.prompt(t('mb.pen.waiveAsk')); if (note !== null) void run(() => rpc('mb_penalty_waive', { p_penalty: x.id, p_note: note.trim() || null }), t('mb.pen.waivedDone')); }}
                  className={`text-xs ${ui.muted} hover:underline`}>{t('mb.pen.waive')}</button>
              )}
            </li>
          ))}
        </ul>
      ))}

      {(consentText || d.consent) && section(`✍️ ${t('mb.consent')}`, (
        <>
          {d.consent ? (
            <p className="text-sm">✅ {t('mb.consentSignedOn', { date: d.consent.signed_at.slice(0, 10), name: d.consent.signer })}
              {d.consent.health_flag && <span className="block font-bold text-amber-700 dark:text-amber-300">⚠️ {t('mb.healthFlag')}</span>}
            </p>
          ) : <p className={`text-sm ${d.consent_required ? 'font-bold text-red-600 dark:text-red-400' : ui.muted}`}>{d.consent_required ? t('mb.consentMissingRequired') : t('mb.consentMissing')}</p>}
          {edit && p['members.consent'] && consentText && (signing ? (
            <ConsentForm membershipId={m.id} kind={branch.kind} text={consentText} defaultName={d.customer.name} birthDate={d.birth_date}
              flash={flash} onCancel={() => setSigning(false)} onDone={() => { setSigning(false); load(); onChanged(); }} />
          ) : (
            <div className="flex flex-wrap gap-2">
              <button type="button" onClick={() => setSigning(true)} className={`${ui.btnGhost} !py-1.5 text-sm`}>✍️ {d.consent ? t('mb.consentSignAgain') : t('mb.consentSign')}</button>
              {d.consent && <button type="button" onClick={() => void printConsent(m.id, t, flash)} className={`${ui.btnGhost} !py-1.5 text-sm`}>🖨️ {t('mb.print')}</button>}
            </div>
          ))}
        </>
      ))}

      {canBook && section(`📅 ${t('mb.bookings')}`, (
        <>
          {d.bookings.length > 0 && (
            <ul className="divide-y divide-slate-200 text-sm dark:divide-slate-800">
              {d.bookings.map((k) => (
                <li key={k.id} className="flex items-center justify-between gap-2 py-1.5">
                  <span>{k.date} · {k.start_time} · {k.group}</span>
                  {edit && <button type="button" disabled={busy} onClick={() => void run(() => rpc('mb_book_cancel', { p_booking: k.id }), t('mb.bookingCancelled'))} className={`text-xs ${ui.muted} hover:underline`}>{t('mb.cancelBooking')}</button>}
                </li>
              ))}
            </ul>
          )}
          {d.waitlist.length > 0 && (
            <ul className="divide-y divide-slate-200 text-sm dark:divide-slate-800">
              {d.waitlist.map((w) => (
                <li key={w.id} className="flex items-center justify-between gap-2 py-1.5">
                  <span>⏳ {w.date} · {w.start_time} · {w.group} · {t('mb.waitPosition', { n: w.position })}</span>
                  {edit && canWait && <button type="button" disabled={busy} onClick={() => void run(() => rpc('mb_waitlist_leave', { p_entry: w.id }), t('mb.waitLeft'), () => setClasses(null))} className={`text-xs ${ui.muted} hover:underline`}>{t('mb.waitLeave')}</button>}
                </li>
              ))}
            </ul>
          )}
          {edit && (classes === null ? <Loading list /> : classes.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('mb.noOpenClasses')}</p> : (
            <div className="flex flex-wrap gap-2">
              {classes.filter((c) => !d.bookings.some((k) => k.date === c.date && k.group === c.name) && !d.waitlist.some((w) => w.date === c.date && w.group === c.name)).slice(0, 20).map((c) => {
                const full = c.taken >= c.capacity;
                return (
                  <button key={`${c.group_id}|${c.date}`} type="button" disabled={busy || (full && !canWait)}
                    onClick={() => void (full
                      ? run(() => rpc('mb_waitlist_join', { p_group: c.group_id, p_date: c.date, p_membership: m.id }), t('mb.waitJoined'), () => setClasses(null))
                      : run(() => rpc('mb_book', { p_group: c.group_id, p_date: c.date, p_membership: m.id }), t('mb.booked'), () => setClasses(null)))}
                    className={`${ui.btnGhost} !py-1.5 text-xs`}>
                    {c.date.slice(5)} {c.start_time} · {c.name} · {t('mb.taken', { n: c.taken, cap: c.capacity })}{full && canWait ? ` · ⏳ ${t('mb.waitJoin')}` : ''}
                  </button>
                );
              })}
            </div>
          ))}
        </>
      ))}

      {branch.kind === 'education' && d.group && section(`📝 ${t('mb.grades')}`, (
        <>
          <p className="text-sm">{t('mb.attendance')}: <b>{d.attendance.present} / {d.attendance.total}</b></p>
          {d.grades.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('mb.noGrades')}</p> : (
            <ul className="divide-y divide-slate-200 text-sm dark:divide-slate-800">
              {d.grades.map((g) => (
                <li key={g.id} className="flex items-center justify-between gap-2 py-1.5">
                  <span>{g.label}</span>
                  <span className="flex items-center gap-2"><b>{g.score} / {g.max_score}</b>
                    {canGrade && edit && <button type="button" disabled={busy} aria-label={t('pos.removeItem')} onClick={() => void run(() => rpc('mb_grade_remove', { p_grade: g.id }), t('mb.gradeRemoved'))} className={`text-xs ${ui.muted}`}>✕</button>}
                  </span>
                </li>
              ))}
            </ul>
          )}
          {canGrade && edit && (grade ? (
            <div className="grid grid-cols-3 gap-2">
              <input value={grade.label} maxLength={60} placeholder={t('mb.gradeLabel')} aria-label={t('mb.gradeLabel')} onChange={(e) => setGrade({ ...grade, label: e.target.value })} className={`${ui.input} col-span-3 sm:col-span-1`} />
              <input inputMode="decimal" value={grade.score} placeholder={t('mb.score')} aria-label={t('mb.score')} onChange={(e) => setGrade({ ...grade, score: e.target.value })} className={ui.input} />
              <input inputMode="decimal" value={grade.max} placeholder={t('mb.maxScore')} aria-label={t('mb.maxScore')} onChange={(e) => setGrade({ ...grade, max: e.target.value })} className={ui.input} />
              <button type="button" disabled={busy || !grade.label.trim()} onClick={() => {
                const s = parseAmount(grade.score); const mx = parseAmount(grade.max);
                if (Number.isNaN(s) || Number.isNaN(mx)) return flash(false, t('mb.e.gradeScore'));
                void run(() => rpc('mb_grade_save', { p_membership: m.id, p_label: grade.label.trim(), p_score: s, p_max: mx }), t('mb.gradeSaved'), () => setGrade(null));
              }} className={`${ui.btnPrimary} col-span-2`}>{t('prod.save')}</button>
              <button type="button" onClick={() => setGrade(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
            </div>
          ) : <button type="button" onClick={() => setGrade({ label: '', score: '', max: '100' })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('mb.addGrade')}</button>)}
          {m.certificate_no != null ? (
            <div className="flex items-center justify-between gap-2 rounded-xl bg-emerald-500/10 p-3 text-sm">
              <span>🎓 {t('mb.certNo', { n: m.certificate_no })} · {t('mb.finalScore')} <b>{m.final_score}</b></span>
              <button type="button" onClick={() => void printCertificate()} className={`${ui.btnGhost} !py-1.5 text-sm`}>🖨️ {t('mb.print')}</button>
            </div>
          ) : p['members.certificate'] && edit && active && (finalScore === null ? (
            <button type="button" onClick={() => setFinalScore('')} className={`${ui.btnGhost} !py-1.5 text-sm`}>🎓 {t('mb.certify')}</button>
          ) : (
            <div className="flex flex-wrap items-end gap-2">
              <div><label className={ui.label}>{t('mb.finalScore')}</label><input inputMode="decimal" value={finalScore} onChange={(e) => setFinalScore(e.target.value)} className={`${ui.input} !w-28`} /></div>
              <button type="button" disabled={busy || !finalScore.trim()} onClick={() => {
                const f = parseAmount(finalScore);
                if (Number.isNaN(f)) return flash(false, t('mb.e.gradeScore'));
                if (!window.confirm(t('mb.certifyAsk', { name: d.customer.name }))) return;
                void run(() => rpc('mb_certify', { p_membership: m.id, p_final: f }), t('mb.certified'), () => setFinalScore(null));
              }} className={ui.btnPrimary}>{t('mb.certify')}</button>
              <button type="button" onClick={() => setFinalScore(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
            </div>
          ))}
        </>
      ))}

      {d.plan.personal && section(`🏋️ ${t('mb.training')}`, (
        <>
          <p className="text-sm">{t('mb.sessionsLeft', { n: m.sessions_left ?? 0 })}</p>
          {edit && active && p['members.training'] && d.trainer?.mine && (
            <button type="button" disabled={busy || d.state !== 'active' || d.debt > 0}
              onClick={() => void run(() => rpc('mb_training_log', { p_membership: m.id, p_note: null }), t('mb.trainingLogged'))}
              className={ui.btnPrimary}>✅ {t('mb.trainingLog')}</button>
          )}
          {edit && active && p['members.trainer'] && (trainerNew === null ? (
            <button type="button" onClick={() => setTrainerNew(d.trainer?.id ?? '')} className={`${ui.btnGhost} !py-1.5 text-sm`}>🔄 {t('mb.trainerChange')}</button>
          ) : (
            <div className="flex flex-wrap items-end gap-2">
              <div><label className={ui.label}>{t('mb.trainer')}</label>
                <select value={trainerNew} onChange={(e) => setTrainerNew(e.target.value)} className={`${ui.input} !w-auto`}>
                  <option value="">—</option>
                  {trainers.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
                </select>
              </div>
              <button type="button" disabled={busy || !trainerNew} onClick={() => void run(() => rpc('mb_trainer_set', { p_membership: m.id, p_trainer: trainerNew }), t('mb.trainerChanged'), () => setTrainerNew(null))} className={ui.btnPrimary}>{t('prod.save')}</button>
              <button type="button" onClick={() => setTrainerNew(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
            </div>
          ))}
          {d.training.length > 0 && (
            <ul className="divide-y divide-slate-200 text-sm dark:divide-slate-800">
              {d.training.map((x) => (
                <li key={x.id} className="flex items-center justify-between gap-2 py-1.5">
                  <span>{x.date} · {x.trainer}{x.note ? ` · ${x.note}` : ''}</span>
                  {edit && x.today && p['members.training'] && d.trainer?.mine && (
                    <button type="button" disabled={busy} onClick={() => void run(() => rpc('mb_training_undo', { p_training: x.id }), t('mb.trainingUndone'))} className={`text-xs ${ui.muted} hover:underline`}>{t('mb.trainingUndo')}</button>
                  )}
                </li>
              ))}
            </ul>
          )}
        </>
      ))}

      {d.progress !== null && section(`📈 ${t('mb.progress')}`, (
        <>
          {d.progress.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('mb.noProgress')}</p> : (
            <ul className="divide-y divide-slate-200 text-sm dark:divide-slate-800">
              {d.progress.map((x) => (
                <li key={x.id} className="flex items-start justify-between gap-2 py-1.5">
                  <span className="min-w-0">
                    <b>{x.date}</b>
                    {[x.weight_kg != null ? `${t('mb.weight')} ${x.weight_kg} kg` : '', x.body_fat_pct != null ? `${t('mb.bodyFat')} ${x.body_fat_pct} %` : '',
                      x.muscle_kg != null ? `${t('mb.muscle')} ${x.muscle_kg} kg` : '', x.waist_cm != null ? `${t('mb.waist')} ${x.waist_cm} cm` : ''].filter(Boolean).map((v) => ` · ${v}`).join('')}
                    {x.goal && <span className={`block text-xs ${ui.muted}`}>🎯 {x.goal}</span>}
                    {x.note && <span className={`block text-xs ${ui.muted}`}>{x.note}</span>}
                  </span>
                  {edit && p['members.progress'] && (
                    <button type="button" disabled={busy} aria-label={t('pos.removeItem')} onClick={() => { if (window.confirm(t('mb.removeAsk', { name: x.date }))) void run(() => rpc('mb_progress_remove', { p_id: x.id }), t('mb.removed')); }} className={`text-xs ${ui.muted}`}>✕</button>
                  )}
                </li>
              ))}
            </ul>
          )}
          {edit && p['members.progress'] && (progress ? (
            <div className="space-y-2">
              <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
                <div><label className={ui.label}>{t('mb.weight')} (kg)</label><input inputMode="decimal" value={progress.weight} onChange={(e) => setProgress({ ...progress, weight: e.target.value })} className={ui.input} /></div>
                <div><label className={ui.label}>{t('mb.bodyFat')} (%)</label><input inputMode="decimal" value={progress.fat} onChange={(e) => setProgress({ ...progress, fat: e.target.value })} className={ui.input} /></div>
                <div><label className={ui.label}>{t('mb.muscle')} (kg)</label><input inputMode="decimal" value={progress.muscle} onChange={(e) => setProgress({ ...progress, muscle: e.target.value })} className={ui.input} /></div>
                <div><label className={ui.label}>{t('mb.waist')} (cm)</label><input inputMode="decimal" value={progress.waist} onChange={(e) => setProgress({ ...progress, waist: e.target.value })} className={ui.input} /></div>
                <div className="col-span-2"><label className={ui.label}>{t('mb.goal')}</label><input value={progress.goal} maxLength={120} onChange={(e) => setProgress({ ...progress, goal: e.target.value })} className={ui.input} /></div>
                <div className="col-span-2"><label className={ui.label}>{t('mb.notes')}</label><input value={progress.note} maxLength={300} onChange={(e) => setProgress({ ...progress, note: e.target.value })} className={ui.input} /></div>
              </div>
              <div className="flex gap-2">
                <button type="button" disabled={busy} onClick={saveProgress} className={`${ui.btnPrimary} flex-1`}>{busy ? t('common.wait') : t('prod.save')}</button>
                <button type="button" onClick={() => setProgress(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
              </div>
            </div>
          ) : (
            <button type="button" onClick={() => setProgress({ weight: '', fat: '', muscle: '', waist: '', goal: d.progress?.[0]?.goal ?? '', note: '' })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('mb.addProgress')}</button>
          ))}
        </>
      ))}

      {branch.kind === 'gym' && d.checkins.length > 0 && section(`🚪 ${t('mb.lastCheckins')}`, (
        <p className="text-sm">{d.checkins.slice(0, 12).join(' · ')}</p>
      ))}
    </div>
  );
}
