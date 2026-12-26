'use client';
// Salud: ficha del paciente. Datos clínicos con alergias, alertas y antecedentes (permiso "Datos clínicos del paciente"),
// la nota de la consulta y la historia clínica (la ve el profesional que lo atiende o quien tiene "Ver todas las historias"),
// recetas y documentos, archivos (exámenes e imágenes), convenios, paquetes con su venta, ingreso con consentimiento firmado,
// escalas de evolución con su gráfico e historial de citas. Cada parte aparece solo con su permiso (la base lo vuelve a revisar).
import { useCallback, useEffect, useState, type ReactNode } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { Loading } from '../../_nucleo/interfaz/fit';
import { parseAmount, whatsappLink } from '../../_nucleo/datos/format';
import { PhotoPicker } from '../../_nucleo/interfaz/photo-picker';
import { SignaturePad } from '../../_nucleo/interfaz/firma';
import { escHtml, openPrintWindow, writePrintWindow } from '../../_nucleo/interfaz/imprimir';
import { customerFileUrl, uploadCustomerFile } from '../../_nucleo/clientes/archivos';
import { CobroEnCaja } from '../../_nucleo/ventas/cobro-en-caja';
import { NoteEditor, NoteView } from './nota';
import { Documentos } from './documentos';
import { clError, statusTone, type Intake, type Note, type PatientFile, type ScreenProps, type Setup } from './tipos';

const Section = ({ title, children }: { title: string; children: ReactNode }) => (
  <Card className="space-y-2"><h3 className="font-bold">{title}</h3>{children}</Card>
);
type Info = { birth: string; sex: string; allergies: string; alerts: string; background: string; emergency: string };

export function Ficha({ customerId, appointmentId, branch, setup, onClose, onChanged, flash, fmt, soloLectura }: ScreenProps & {
  customerId: string; appointmentId: string | null; setup: Setup; onClose: () => void;
}) {
  const { t } = useT();
  const edit = !soloLectura;
  const [c, setC] = useState<PatientFile | null>(null);
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);
  const [info, setInfo] = useState<Info | null>(null);
  const [editing, setEditing] = useState<Note | 'new' | null>(null);
  const [file, setFile] = useState<{ kind: 'exam' | 'image' | 'document'; label: string; file: File | null } | null>(null);
  const [planForm, setPlanForm] = useState<{ plan: string; member: string; until: string } | null>(null);
  const [sellPack, setSellPack] = useState('');
  const [score, setScore] = useState<{ scale: string; value: string } | null>(null);
  const [signing, setSigning] = useState(false);

  const load = useCallback(() => {
    rpc<PatientFile>('cl_patient', { p_branch: branch.id, p_customer: customerId })
      .then((x) => { setC(x); setErr(''); })
      .catch((e) => setErr(clError((e as Error).message, t)));
  }, [branch.id, customerId, t]);
  useEffect(() => { load(); }, [load]);

  const run = async (fn: () => Promise<unknown>, ok: string, after?: () => void) => {
    setBusy(true);
    try { await fn(); flash(true, ok); after?.(); load(); onChanged(); }
    catch (e) { flash(false, clError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  const addFile = async () => {
    if (!c || !file?.file) return;
    setBusy(true);
    try {
      const path = await uploadCustomerFile(c.org_id, c.customer.id, file.file, `clinic-${file.kind}`);
      await rpc('cl_file_add', { p_branch: branch.id, p_customer: c.customer.id, p_appointment: appointmentId, p_kind: file.kind, p_label: file.label.trim() || null, p_path: path });
      flash(true, t('cl.fileSaved')); setFile(null); load();
    } catch (e) { flash(false, clError((e as Error).message, t)); }
    finally { setBusy(false); }
  };
  const viewFile = async (path: string) => {
    const url = await customerFileUrl(path);
    if (url) window.open(url, '_blank', 'noopener'); else flash(false, t('err.generic'));
  };
  const printIntake = async () => {
    const w = openPrintWindow(800, 900);
    if (!w) return;
    try {
      const k = await rpc<Intake | null>('cl_intake_get', { p_branch: branch.id, p_customer: customerId });
      if (!k) { w.close(); return flash(false, t('cl.noIntake')); }
      const answers = k.questions.map((q) => `<li>${escHtml(q.label)}: <b>${escHtml(k.answers[q.key] ? t('cl.yes') : t('cl.no'))}</b></li>`).join('');
      writePrintWindow(w, {
        title: escHtml(t('cl.intake')),
        css: 'body{font-family:system-ui,sans-serif;padding:32px;max-width:720px;margin:auto} p.t{white-space:pre-line} img{height:120px;border-bottom:1px solid #000}',
        body: `<h2>${escHtml(k.company)}</h2><h3>${escHtml(t('cl.intake'))}</h3>${answers ? `<ul>${answers}</ul>` : ''}${k.note ? `<p>${escHtml(k.note)}</p>` : ''}
          <p class="t">${escHtml(k.text)}</p><p>${escHtml(k.customer)}${k.doc ? ` · ${escHtml(k.doc)}` : ''}</p>
          <img src="${escHtml(k.signature)}" alt=""><p>${escHtml(k.signer)} · ${escHtml(new Date(k.signed_at).toLocaleString())}</p>`,
      });
    } catch (e) { w.close(); flash(false, clError((e as Error).message, t)); }
  };

  if (err) return <Card className="space-y-2"><p className="text-sm text-red-600 dark:text-red-400">{err}</p><button type="button" onClick={onClose} className={ui.btnGhost}>{t('common.back')}</button></Card>;
  if (!c) return <Loading />;
  const q = c.perms;
  const appt = appointmentId ? c.history.find((h) => h.id === appointmentId) : null;
  const apptNote = appointmentId ? c.notes?.find((n) => n.appointment_id === appointmentId) ?? null : null;
  const serviceTemplate = appt ? setup.services.find((s) => s.id === appt.product_id)?.template_id ?? null : null;
  const scales = c.scores ? [...new Set(c.scores.map((s) => s.scale))] : [];
  const i = c.info;

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-start justify-between gap-2">
        <div className="min-w-0">
          <button type="button" onClick={onClose} className={`${ui.btnGhost} mb-2 !py-1 text-sm`}>{t('common.back')}</button>
          <h2 className="text-lg font-extrabold">{c.customer.name}</h2>
          <p className={`text-sm ${ui.muted}`}>{[c.customer.doc, c.customer.phone, i?.birth_date ? t('cl.born', { date: i.birth_date }) : ''].filter(Boolean).join(' · ')}</p>
        </div>
        {c.customer.phone && <a href={whatsappLink(c.customer.phone)} target="_blank" rel="noreferrer" className={`${ui.btnGhost} !py-1.5 text-sm`}>💬 {t('cl.whatsapp')}</a>}
      </div>
      {i?.allergies && <p className="rounded-lg bg-amber-500/10 px-3 py-2 text-sm text-amber-800 dark:text-amber-200">⚠️ {t('cl.allergies')}: {i.allergies}</p>}
      {i?.alerts && <p className="rounded-lg bg-red-500/10 px-3 py-2 text-sm text-red-800 dark:text-red-200">❗ {t('cl.alerts')}: {i.alerts}</p>}

      {/* La nota de esta consulta */}
      {appointmentId && c.records && (editing === null || editing === 'new') && (
        apptNote && apptNote.status === 'closed' ? null : (
          <NoteEditor key={apptNote?.id ?? 'nueva'} branch={branch} setup={setup} customerId={c.customer.id} appointmentId={appointmentId} serviceTemplate={serviceTemplate}
            note={apptNote} flash={flash} onSaved={() => { load(); onChanged(); }} onCancel={onClose} />
        )
      )}

      <Section title={`🩺 ${t('cl.clinicalData')}`}>
        {info ? (
          <div className="space-y-2">
            <div className="grid grid-cols-2 gap-2">
              <div><label className={ui.label}>{t('cl.birthDate')}</label><input type="date" value={info.birth} max={branch.today} onChange={(e) => setInfo({ ...info, birth: e.target.value })} className={ui.input} /></div>
              <div><label className={ui.label}>{t('cl.sex')}</label>
                <select value={info.sex} onChange={(e) => setInfo({ ...info, sex: e.target.value })} className={ui.input}>
                  <option value="">—</option>
                  {(['f', 'm', 'x'] as const).map((s) => <option key={s} value={s}>{t(`cl.sex.${s}` as DictKey)}</option>)}
                </select></div>
            </div>
            <div><label className={ui.label}>{t('cl.allergies')}</label><input value={info.allergies} maxLength={300} onChange={(e) => setInfo({ ...info, allergies: e.target.value })} className={ui.input} /></div>
            <div><label className={ui.label}>{t('cl.alerts')}</label><input value={info.alerts} maxLength={300} onChange={(e) => setInfo({ ...info, alerts: e.target.value })} className={ui.input} /></div>
            <div><label className={ui.label}>{t('cl.background')}</label><textarea value={info.background} maxLength={2000} rows={3} onChange={(e) => setInfo({ ...info, background: e.target.value })} className={ui.input} /></div>
            <div><label className={ui.label}>{t('cl.emergencyContact')}</label><input value={info.emergency} maxLength={120} onChange={(e) => setInfo({ ...info, emergency: e.target.value })} className={ui.input} /></div>
            <div className="flex gap-2">
              <button type="button" disabled={busy} className={`${ui.btnPrimary} flex-1`}
                onClick={() => void run(() => rpc('cl_patient_save', {
                  p_branch: branch.id, p_customer: c.customer.id, p_birth: info.birth || null, p_sex: info.sex || null, p_allergies: info.allergies.trim() || null,
                  p_alerts: info.alerts.trim() || null, p_background: info.background.trim() || null, p_emergency: info.emergency.trim() || null,
                }), t('cl.saved'), () => setInfo(null))}>{busy ? t('common.wait') : t('prod.save')}</button>
              <button type="button" onClick={() => setInfo(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
            </div>
          </div>
        ) : (
          <>
            {!i ? <p className={`text-sm ${ui.muted}`}>{t('cl.noClinicalData')}</p> : (
              <div className="space-y-1 text-sm">
                {i.sex && <p><span className={ui.muted}>{t('cl.sex')}:</span> {t(`cl.sex.${i.sex}` as DictKey)}</p>}
                {i.background && <p className="whitespace-pre-line"><span className={ui.muted}>{t('cl.background')}:</span> {i.background}</p>}
                {i.emergency_contact && <p><span className={ui.muted}>{t('cl.emergencyContact')}:</span> {i.emergency_contact}</p>}
              </div>
            )}
            {edit && q['clinic.patient_info'] && (
              <button type="button" onClick={() => setInfo({ birth: i?.birth_date ?? '', sex: i?.sex ?? '', allergies: i?.allergies ?? '', alerts: i?.alerts ?? '', background: i?.background ?? '', emergency: i?.emergency_contact ?? '' })}
                className={`${ui.btnGhost} !py-1.5 text-sm`}>✏️ {t('cl.edit')}</button>
            )}
          </>
        )}
      </Section>

      {c.notes && (
        <Section title={`📋 ${t('cl.history')}`}>
          {editing && editing !== 'new' ? (
            <NoteEditor key={editing.id} branch={branch} setup={setup} customerId={c.customer.id} appointmentId={null} serviceTemplate={null} note={editing}
              flash={flash} onSaved={() => { setEditing(null); load(); onChanged(); }} onCancel={() => setEditing(null)} />
          ) : editing === 'new' && !appointmentId ? (
            <NoteEditor key="libre" branch={branch} setup={setup} customerId={c.customer.id} appointmentId={null} serviceTemplate={null} note={null}
              flash={flash} onSaved={() => { setEditing(null); load(); onChanged(); }} onCancel={() => setEditing(null)} />
          ) : edit && q['clinic.records'] && !appointmentId && (
            <button type="button" onClick={() => setEditing('new')} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('cl.newNote')}</button>
          )}
          {c.notes.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('cl.noNotes')}</p> : c.notes.filter((n) => !(editing && editing !== 'new' && editing.id === n.id)).map((n) => (
            <NoteView key={n.id} n={n} busy={busy} canAmend={edit && !!q['clinic.amend']} onEdit={() => setEditing(n)}
              onAmend={(text) => void run(() => rpc('cl_amend_add', { p_note: n.id, p_text: text }), t('cl.amendSaved'))} />
          ))}
        </Section>
      )}

      {c.documents && (
        <Section title={`🧾 ${t('cl.documents')}`}>
          <Documentos branch={branch} perms={q} customerId={c.customer.id} appointmentId={appointmentId} docs={c.documents} edit={edit} flash={flash} reload={load} />
        </Section>
      )}

      {c.files && (
        <Section title={`🗂️ ${t('cl.files')}`}>
          {edit && !file && <button type="button" onClick={() => setFile({ kind: 'exam', label: '', file: null })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('cl.addFile')}</button>}
          {file && (
            <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
              <div className="grid grid-cols-2 gap-2">
                <select value={file.kind} onChange={(e) => setFile({ ...file, kind: e.target.value as typeof file.kind })} aria-label={t('cl.fileKind')} className={ui.input}>
                  {(['exam', 'image', 'document'] as const).map((k) => <option key={k} value={k}>{t(`cl.file.${k}` as DictKey)}</option>)}
                </select>
                <input value={file.label} maxLength={120} placeholder={t('cl.fileLabel')} aria-label={t('cl.fileLabel')} onChange={(e) => setFile({ ...file, label: e.target.value })} className={ui.input} />
              </div>
              <PhotoPicker value={file.file} onChange={(f) => setFile({ ...file, file: f })} />
              <div className="flex gap-2">
                <button type="button" disabled={busy || !file.file} onClick={() => void addFile()} className={`${ui.btnPrimary} flex-1`}>{busy ? t('common.wait') : t('prod.save')}</button>
                <button type="button" onClick={() => setFile(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
              </div>
            </div>
          )}
          {c.files.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('cl.noFiles')}</p> : c.files.map((f) => (
            <div key={f.id} className="flex flex-wrap items-center justify-between gap-2 text-sm">
              <span className="min-w-0">{t(`cl.file.${f.kind}` as DictKey)}{f.label ? ` · ${f.label}` : ''} · {f.created_at.slice(0, 10)}</span>
              <span className="flex gap-2">
                <button type="button" onClick={() => void viewFile(f.path)} className={`${ui.btnGhost} !py-1 text-xs`}>👁️ {t('cl.view')}</button>
                {edit && <button type="button" disabled={busy} onClick={() => { if (window.confirm(t('cl.fileRemoveAsk'))) void run(() => rpc('cl_file_remove', { p_id: f.id }), t('cl.removed')); }} className={`${ui.btnGhost} !py-1 text-xs`}>{t('pos.removeItem')}</button>}
              </span>
            </div>
          ))}
        </Section>
      )}

      {c.scores && (scales.length > 0 || q['clinic.scales']) && (
        <Section title={`📈 ${t('cl.scales')}`}>
          {scales.map((s) => {
            const pts = c.scores!.filter((x) => x.scale === s);
            const w = 240; const h = 60; const step = pts.length > 1 ? w / (pts.length - 1) : 0;
            return (
              <div key={s} className="space-y-1">
                <p className="text-sm font-bold">{s} <span className={`font-normal ${ui.muted}`}>· {pts.map((x) => `${x.value}`).join(' → ')}</span></p>
                <svg viewBox={`-4 -4 ${w + 8} ${h + 8}`} className="h-16 w-full max-w-xs" role="img" aria-label={`${s}: ${pts.map((x) => `${x.date} ${x.value}`).join(', ')}`}>
                  <polyline fill="none" stroke="currentColor" strokeWidth="2" className="text-blue-600" points={pts.map((x, k) => `${k * step},${h - (Number(x.value) / 10) * h}`).join(' ')} />
                  {pts.map((x, k) => <circle key={k} cx={k * step} cy={h - (Number(x.value) / 10) * h} r="3" className="fill-blue-600" />)}
                </svg>
              </div>
            );
          })}
          {edit && q['clinic.scales'] && (score ? (
            <div className="flex flex-wrap items-end gap-2">
              <div><label className={ui.label}>{t('cl.scale')}</label>
                <input value={score.scale} maxLength={40} list="cl-scales" onChange={(e) => setScore({ ...score, scale: e.target.value })} className={ui.input} />
                <datalist id="cl-scales">{[t('cl.scalePain'), t('cl.scaleFunction'), ...scales].map((x) => <option key={x} value={x} />)}</datalist></div>
              <div><label className={ui.label}>{t('cl.scaleValue')}</label><input value={score.value} inputMode="decimal" onChange={(e) => setScore({ ...score, value: e.target.value })} className={`${ui.input} !w-20`} /></div>
              <button type="button" disabled={busy || !score.scale.trim() || Number.isNaN(parseAmount(score.value))} className={ui.btnPrimary}
                onClick={() => void run(() => rpc('cl_score_add', { p_branch: branch.id, p_customer: c.customer.id, p_appointment: appointmentId, p_scale: score.scale.trim(), p_value: parseAmount(score.value) }), t('cl.saved'), () => setScore(null))}>{t('prod.save')}</button>
              <button type="button" onClick={() => setScore(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
            </div>
          ) : <button type="button" onClick={() => setScore({ scale: scales[0] ?? t('cl.scalePain'), value: '' })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('cl.addScore')}</button>)}
        </Section>
      )}

      {(c.plans.length > 0 || q['clinic.plans']) && setup.plans.length > 0 && (
        <Section title={`🛡️ ${t('cl.plans')}`}>
          {c.plans.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('cl.noPlans')}</p> : c.plans.map((x) => (
            <div key={x.plan_id} className="flex flex-wrap items-center justify-between gap-2 text-sm">
              <span><b>{x.name}</b>{x.member_no ? ` · ${x.member_no}` : ''}{x.valid_until ? ` · ${t('cl.validUntil', { date: x.valid_until })}` : ''}</span>
              {edit && q['clinic.plans'] && <button type="button" disabled={busy} onClick={() => void run(() => rpc('cl_patient_plan_remove', { p_branch: branch.id, p_customer: c.customer.id, p_plan: x.plan_id }), t('cl.removed'))} className={`${ui.btnGhost} !py-1 text-xs`}>{t('pos.removeItem')}</button>}
            </div>
          ))}
          {edit && q['clinic.plans'] && (planForm ? (
            <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
              <select value={planForm.plan} onChange={(e) => setPlanForm({ ...planForm, plan: e.target.value })} aria-label={t('cl.plans')} className={`${ui.input} col-span-2`}>
                <option value="">—</option>
                {setup.plans.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
              </select>
              <input value={planForm.member} maxLength={40} placeholder={t('cl.memberNo')} aria-label={t('cl.memberNo')} onChange={(e) => setPlanForm({ ...planForm, member: e.target.value })} className={ui.input} />
              <input type="date" value={planForm.until} aria-label={t('cl.validUntilLabel')} onChange={(e) => setPlanForm({ ...planForm, until: e.target.value })} className={ui.input} />
              <button type="button" disabled={busy || !planForm.plan} className={`${ui.btnPrimary} col-span-1`}
                onClick={() => void run(() => rpc('cl_patient_plan_save', { p_branch: branch.id, p_customer: c.customer.id, p_plan: planForm.plan, p_member_no: planForm.member.trim() || null, p_valid_until: planForm.until || null }), t('cl.saved'), () => setPlanForm(null))}>{t('prod.save')}</button>
              <button type="button" onClick={() => setPlanForm(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
            </div>
          ) : <button type="button" onClick={() => setPlanForm({ plan: '', member: '', until: '' })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('cl.addPlan')}</button>)}
        </Section>
      )}

      {(c.packages.length > 0 || (q['clinic.packages'] && setup.packages.length > 0)) && (
        <Section title={`🎟️ ${t('cl.packages')}`}>
          {c.packages.map((k) => (
            <div key={k.id} className="space-y-1 text-sm">
              <p><b>{k.name}</b> · {t('cl.sessionsLeft', { n: k.sessions_left, total: k.sessions_total })} · {t('cl.expires', { date: k.expires_on })}</p>
              {Number(k.balance) > 0.004 && <p className="text-amber-700 dark:text-amber-300">{t('cl.balanceDue', { amount: fmt(Number(k.balance)) })}</p>}
              {edit && q['clinic.packages'] && Number(k.balance) > 0.004 && (
                <CobroEnCaja errorText={clError} max={Number(k.balance)} suggested={Number(k.balance)} disabled={busy} fmt={fmt} flash={flash} onDone={load}
                  onPay={(method, amount, uuid) => rpc('cl_pay', { p_order: k.order_id, p_method: method, p_amount: amount, p_uuid: uuid })} />
              )}
            </div>
          ))}
          {edit && q['clinic.packages'] && setup.packages.length > 0 && (
            <div className="flex gap-2">
              <select value={sellPack} onChange={(e) => setSellPack(e.target.value)} aria-label={t('cl.sellPackage')} className={`${ui.input} min-w-0 flex-1`}>
                <option value="">{t('cl.sellPackage')}</option>
                {setup.packages.map((k) => <option key={k.id} value={k.id}>{k.name} · {fmt(k.price)}</option>)}
              </select>
              <button type="button" disabled={busy || !sellPack} className={ui.btnPrimary}
                onClick={() => void run(() => rpc('cl_package_sell', { p_package: sellPack, p_customer: c.customer.id, p_name: null, p_phone: null }),
                  t('cl.packageSold'), () => setSellPack(''))}>{t('cl.sell')}</button>
            </div>
          )}
        </Section>
      )}

      {(c.intake || q['clinic.intake']) && (
        <Section title={`✍️ ${t('cl.intake')}`}>
          {c.intake ? (
            <p className="text-sm">{t('cl.intakeSigned', { name: c.intake.signer, date: c.intake.signed_at.slice(0, 10) })}{c.intake.flag ? ` · ⚠️ ${t('cl.intakeFlag')}` : ''}</p>
          ) : <p className={`text-sm ${ui.muted}`}>{t('cl.noIntake')}</p>}
          <div className="flex flex-wrap gap-2">
            {c.intake && (q['clinic.intake'] || c.records) && <button type="button" onClick={() => void printIntake()} className={`${ui.btnGhost} !py-1.5 text-sm`}>🖨️ {t('cl.print')}</button>}
            {edit && q['clinic.intake'] && !signing && <button type="button" disabled={!setup.settings.intake_text} onClick={() => setSigning(true)} className={`${ui.btnGhost} !py-1.5 text-sm`}>✍️ {t('cl.intakeSign')}</button>}
          </div>
          {q['clinic.intake'] && !setup.settings.intake_text && <p className={`text-xs ${ui.muted}`}>{t('cl.intakeTextFirst')}</p>}
          {signing && <IntakeForm branch={branch} setup={setup} customerId={c.customer.id} name={c.customer.name} flash={flash}
            onDone={() => { setSigning(false); load(); }} onCancel={() => setSigning(false)} />}
        </Section>
      )}

      <Section title={`🕒 ${t('cl.visits')}`}>
        {c.history.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('cl.noVisits')}</p> : c.history.map((h) => (
          <div key={h.id} className="flex flex-wrap items-center justify-between gap-2 text-sm">
            <span className="min-w-0">{h.starts_at.slice(0, 10)} · {h.service} · {h.staff}</span>
            <span className={`rounded-full px-2 py-0.5 text-xs font-bold ${statusTone[h.status]}`}>{t(`cl.st.${h.status}` as DictKey)}</span>
          </div>
        ))}
      </Section>
    </div>
  );
}

function IntakeForm({ branch, setup, customerId, name, flash, onDone, onCancel }: {
  branch: ScreenProps['branch']; setup: Setup; customerId: string; name: string; flash: (ok: boolean, text: string) => void; onDone: () => void; onCancel: () => void;
}) {
  const { t } = useT();
  const [answers, setAnswers] = useState<Record<string, boolean>>({});
  const [note, setNote] = useState('');
  const [signer, setSigner] = useState(name);
  const [signature, setSignature] = useState<string | null>(null);
  const [accept, setAccept] = useState(false);
  const [busy, setBusy] = useState(false);
  const save = async () => {
    setBusy(true);
    try {
      await rpc('cl_intake_sign', { p_branch: branch.id, p_customer: customerId, p_signer: signer.trim(), p_answers: answers, p_note: note.trim() || null, p_signature: signature });
      flash(true, t('cl.intakeSaved')); onDone();
    } catch (e) { flash(false, clError((e as Error).message, t)); }
    finally { setBusy(false); }
  };
  return (
    <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
      {setup.settings.intake_questions.map((q) => (
        <div key={q.key} className="flex items-center justify-between gap-2 text-sm">
          <span className="min-w-0">{q.label}</span>
          <span className="flex shrink-0 gap-1">
            {[true, false].map((v) => (
              <button key={String(v)} type="button" onClick={() => setAnswers({ ...answers, [q.key]: v })}
                className={`rounded-lg border px-2 py-1 text-xs ${answers[q.key] === v ? 'border-blue-500 bg-blue-500/10' : 'border-slate-300 dark:border-slate-700'}`}>{t(v ? 'cl.yes' : 'cl.no')}</button>
            ))}
          </span>
        </div>
      ))}
      <input value={note} maxLength={500} placeholder={t('cl.intakeNote')} aria-label={t('cl.intakeNote')} onChange={(e) => setNote(e.target.value)} className={ui.input} />
      <p className={`whitespace-pre-line rounded-lg bg-slate-500/10 p-3 text-sm`}>{setup.settings.intake_text}</p>
      <div><label className={ui.label}>{t('cl.signer')}</label><input value={signer} maxLength={120} onChange={(e) => setSigner(e.target.value)} className={ui.input} /></div>
      <SignaturePad label={t('cl.signature')} clearLabel={t('cl.signatureClear')} onChange={setSignature} />
      <label className="flex items-start gap-2 text-sm"><input type="checkbox" className="mt-0.5" checked={accept} onChange={(e) => setAccept(e.target.checked)} /> {t('cl.intakeAccept')}</label>
      <div className="flex gap-2">
        <button type="button" disabled={busy || !accept || !signature || signer.trim().length < 3} onClick={() => void save()} className={`${ui.btnPrimary} flex-1`}>{busy ? t('common.wait') : t('cl.intakeSign')}</button>
        <button type="button" onClick={onCancel} className={ui.btnGhost}>{t('prod.cancel')}</button>
      </div>
    </div>
  );
}
