'use client';
// Salud: avisos de a quién escribirle hoy por WhatsApp (permiso "Ver avisos"): citas de mañana para confirmar, quienes no
// vinieron, controles que ya tocan según el servicio, pacientes que dejaron de venir y la lista de espera con lugar libre;
// lo que cubren los seguros, pendiente o cobrado, y el registro de su pago (permiso "Cobros a seguros"); y el informe de
// consultas, ventas, ausencias, pacientes nuevos, servicios y ocupación de cada profesional (permiso "Informes").
import { useCallback, useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { Loading } from '../../_nucleo/interfaz/fit';
import { whatsappLink } from '../../_nucleo/datos/format';
import { plusDays } from '../../_nucleo/datos/fechas';
import { clError, firstName, type Alert, type AlertKind, type Claim, type Report, type ScreenProps } from './tipos';

const ALERT_KINDS: AlertKind[] = ['waitlist', 'tomorrow', 'no_show', 'followup', 'inactive'];

export function InformeSalud({ branch, onOpen, onChanged, flash, fmt, soloLectura }: ScreenProps & { onOpen: (id: string) => void }) {
  const { t } = useT();
  const p = branch.perms;
  const [from, setFrom] = useState(plusDays(branch.today, -29));
  const [to, setTo] = useState(branch.today);
  const key = `${branch.id}|${from}|${to}`;
  const [rep, setRep] = useState<{ key: string; data: Report | null; err: string } | null>(null);
  const [alerts, setAlerts] = useState<Alert[] | null>(null);
  const [kind, setKind] = useState<AlertKind | ''>('');
  const [claims, setClaims] = useState<Claim[] | null>(null);
  const [claimStatus, setClaimStatus] = useState<'pending' | 'paid' | 'rejected'>('pending');
  const [settle, setSettle] = useState<{ id: string; status: 'paid' | 'rejected'; ref: string } | null>(null);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    if (!p['clinic.reports']) return;
    rpc<Report>('cl_report', { p_branch: branch.id, p_from: from, p_to: to })
      .then((data) => setRep({ key, data, err: '' }))
      .catch((e) => setRep({ key, data: null, err: clError((e as Error).message, t) }));
  }, [branch.id, from, to, key, t, p]);
  useEffect(() => {
    if (!p['clinic.alerts']) return;
    rpc<Alert[]>('cl_alerts', { p_branch: branch.id }).then((a) => setAlerts(a ?? [])).catch(() => setAlerts([]));
  }, [branch.id, p]);
  const loadClaims = useCallback(() => {
    if (!p['clinic.claims']) return;
    setClaims(null);
    rpc<Claim[]>('cl_claims_list', { p_branch: branch.id, p_status: claimStatus }).then((c) => setClaims(c ?? [])).catch(() => setClaims([]));
  }, [branch.id, claimStatus, p]);
  useEffect(() => { loadClaims(); }, [loadClaims]);

  // Mensaje de WhatsApp listo para cada aviso; al abrirlo queda como atendido (la lista de espera se atiende agendando)
  const alertText = (a: Alert) => t(`cl.al.msg.${a.kind}` as DictKey, { name: firstName(a.name), company: branch.company, date: a.date ?? '', time: a.time ?? '', service: a.detail ?? '', staff: a.staff ?? '' });
  const alertInfo = (a: Alert) => [a.date ? (a.kind === 'inactive' || a.kind === 'followup' ? t('cl.lastVisit', { date: a.date }) : `${a.date}${a.time ? ` ${a.time}` : ''}`) : '', a.detail, a.staff].filter(Boolean).join(' · ');
  const alertDone = (a: Alert) => {
    if (a.kind === 'waitlist') return;
    rpc('cl_alert_done', { p_branch: branch.id, p_kind: a.kind, p_customer: a.customer_id, p_appointment: a.appointment_id ?? null })
      .then(() => setAlerts((list) => (list ?? []).filter((x) => !(x.kind === a.kind && x.customer_id === a.customer_id && x.appointment_id === a.appointment_id))))
      .catch((e) => flash(false, clError((e as Error).message, t)));
  };
  const shown = (alerts ?? []).filter((a) => !kind || a.kind === kind);

  const settleNow = async () => {
    if (!settle) return;
    setBusy(true);
    try {
      await rpc('cl_claim_settle', { p_claim: settle.id, p_status: settle.status, p_reference: settle.ref.trim() || null });
      flash(true, t(settle.status === 'paid' ? 'cl.claimPaidOk' : 'cl.claimRejectedOk')); setSettle(null); loadClaims(); onChanged();
    } catch (e) { flash(false, clError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  const r = rep?.key === key ? rep.data : undefined;
  const tile = (label: string, value: string, hint?: string) => (
    <Card className="!p-3"><p className={`text-xs ${ui.muted}`}>{label}</p><p className="text-xl font-extrabold">{value}</p>{hint && <p className={`text-xs ${ui.muted}`}>{hint}</p>}</Card>
  );
  const pct = (a: number, b: number) => (b > 0 ? `${Math.round((a * 100) / b)} %` : '—');

  return (
    <div className="space-y-4">
      {p['clinic.alerts'] && alerts !== null && (
        <Card className="space-y-2">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <h3 className="font-bold">🔔 {t('cl.alertsTitle')}</h3>
            <select value={kind} aria-label={t('cl.alertsTitle')} onChange={(e) => setKind(e.target.value as AlertKind | '')} className={`${ui.input} !w-auto`}>
              <option value="">{t('cl.al.all')}</option>
              {ALERT_KINDS.map((k) => <option key={k} value={k}>{t(`cl.al.${k}` as DictKey)}</option>)}
            </select>
          </div>
          {shown.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('cl.al.none')}</p> : shown.map((a) => (
            <div key={`${a.kind}|${a.customer_id}|${a.appointment_id ?? a.waitlist_id ?? ''}`} className="flex items-center justify-between gap-2 text-sm">
              <button type="button" onClick={() => onOpen(a.customer_id)} className="min-w-0 text-left">
                <span className="block truncate"><b>{a.name}</b> · {t(`cl.al.${a.kind}` as DictKey)}</span>
                <span className={`block text-xs ${ui.muted}`}>{alertInfo(a)}</span>
              </button>
              <span className="flex shrink-0 items-center gap-2">
                {a.phone && !soloLectura && <a href={`${whatsappLink(a.phone)}?text=${encodeURIComponent(alertText(a))}`} target="_blank" rel="noreferrer" onClick={() => alertDone(a)} aria-label={t('cl.whatsapp')} className="text-lg">💬</a>}
                {a.kind !== 'waitlist' && !soloLectura && <button type="button" onClick={() => alertDone(a)} className={`${ui.btnGhost} !py-1 text-xs`}>{t('cl.al.done')}</button>}
              </span>
            </div>
          ))}
        </Card>
      )}

      {p['clinic.claims'] && (
        <Card className="space-y-2">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <h3 className="font-bold">🛡️ {t('cl.claims')}</h3>
            <select value={claimStatus} aria-label={t('cl.claims')} onChange={(e) => setClaimStatus(e.target.value as typeof claimStatus)} className={`${ui.input} !w-auto`}>
              {(['pending', 'paid', 'rejected'] as const).map((s) => <option key={s} value={s}>{t(`cl.claim.${s}` as DictKey)}</option>)}
            </select>
          </div>
          {claims === null ? <Loading list /> : claims.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('cl.noClaims')}</p> : (
            <>
              {claimStatus === 'pending' && <p className="text-sm">{t('cl.claimsTotal', { amount: fmt(claims.reduce((n, c) => n + Number(c.amount), 0)) })}</p>}
              {claims.map((c) => (
                <div key={c.id} className="space-y-1 text-sm">
                  <div className="flex items-start justify-between gap-2">
                    <span className="min-w-0"><b>{c.plan}</b> · {c.patient}{c.member_no ? ` · ${c.member_no}` : ''}
                      <span className={`block text-xs ${ui.muted}`}>{[c.date, c.service, c.reference, c.settled_at?.slice(0, 10)].filter(Boolean).join(' · ')}</span></span>
                    <span className="shrink-0 font-bold">{fmt(c.amount)}</span>
                  </div>
                  {c.status === 'pending' && !soloLectura && (settle?.id === c.id ? (
                    <div className="flex flex-wrap items-end gap-2 rounded-xl border border-slate-200 p-2 dark:border-slate-800">
                      <input value={settle.ref} maxLength={80} placeholder={t('cl.claimRef')} aria-label={t('cl.claimRef')} onChange={(e) => setSettle({ ...settle, ref: e.target.value })} className={`${ui.input} min-w-0 flex-1`} />
                      <button type="button" disabled={busy} onClick={() => void settleNow()} className={ui.btnPrimary}>{busy ? t('common.wait') : t(settle.status === 'paid' ? 'cl.claimMarkPaid' : 'cl.claimMarkRejected')}</button>
                      <button type="button" onClick={() => setSettle(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
                    </div>
                  ) : (
                    <span className="flex gap-2">
                      <button type="button" onClick={() => setSettle({ id: c.id, status: 'paid', ref: '' })} className={`${ui.btnGhost} !py-1 text-xs`}>✅ {t('cl.claimMarkPaid')}</button>
                      <button type="button" onClick={() => setSettle({ id: c.id, status: 'rejected', ref: '' })} className={`${ui.btnGhost} !py-1 text-xs`}>✖ {t('cl.claimMarkRejected')}</button>
                    </span>
                  ))}
                </div>
              ))}
            </>
          )}
        </Card>
      )}

      {p['clinic.reports'] && (
        <>
          <div className="flex flex-wrap items-end gap-2">
            <div><label className={ui.label}>{t('cl.fromDate')}</label><input type="date" value={from} max={to} onChange={(e) => e.target.value && setFrom(e.target.value)} className={ui.input} /></div>
            <div><label className={ui.label}>{t('cl.toDate')}</label><input type="date" value={to} min={from} onChange={(e) => e.target.value && setTo(e.target.value)} className={ui.input} /></div>
          </div>
          {r === undefined ? <Loading list /> : r === null ? <Card><p className="text-sm text-red-600 dark:text-red-400">{rep?.err}</p></Card> : (
            <>
              <div className="grid grid-cols-2 gap-3 md:grid-cols-4">
                {tile(t('cl.r.done'), String(r.appointments.done), t('cl.r.ofTotal', { n: r.appointments.total }))}
                {tile(t('cl.r.noShow'), pct(r.appointments.no_show, r.appointments.total), String(r.appointments.no_show))}
                {tile(t('cl.r.patients'), String(r.patients.total), t('cl.r.new', { n: r.patients.new }))}
                {tile(t('cl.r.sales'), fmt(Number(r.sales.services ?? 0) + Number(r.sales.products ?? 0)), r.sales.covered > 0 ? t('cl.r.covered', { amount: fmt(r.sales.covered) }) : undefined)}
              </div>
              <div className="grid grid-cols-2 gap-3 md:grid-cols-4">
                {tile(t('cl.r.cancelled'), String(r.appointments.cancelled))}
                {tile(t('cl.r.claimsPending'), fmt(r.claims.pending), r.claims.paid > 0 ? t('cl.r.claimsPaid', { amount: fmt(r.claims.paid) }) : undefined)}
                {tile(t('cl.r.packagesSold'), String(r.packages_sold))}
                {tile(t('cl.r.notesOpen'), String(r.notes_open))}
              </div>
              {r.services.length > 0 && (
                <Card className="space-y-1">
                  <h3 className="font-bold">{t('cl.r.topServices')}</h3>
                  {r.services.map((s) => <div key={s.name} className="flex justify-between gap-2 text-sm"><span className="min-w-0 truncate">{s.name} · {s.count}</span><span>{fmt(s.amount)}</span></div>)}
                </Card>
              )}
              {r.staff.length > 0 && (
                <Card className="space-y-1">
                  <h3 className="font-bold">{t('cl.r.byStaff')}</h3>
                  {r.staff.map((s) => (
                    <div key={s.name} className="flex justify-between gap-2 text-sm">
                      <span className="min-w-0 truncate">{s.name} · {t('cl.r.staffLine', { done: s.done, noShow: s.no_show })}</span>
                      <span className="shrink-0 text-right">{fmt(s.amount)}<span className={`block text-xs ${ui.muted}`}>{t('cl.r.occupancy', { pct: pct(s.booked_min, s.available_min) })}</span></span>
                    </div>
                  ))}
                </Card>
              )}
            </>
          )}
        </>
      )}
    </div>
  );
}
