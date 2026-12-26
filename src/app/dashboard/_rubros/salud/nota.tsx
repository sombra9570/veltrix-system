'use client';
// Salud: nota de historia clínica. Se escribe sobre la plantilla del servicio de la cita (o la que se elija): motivo, signos
// vitales, los campos de la plantilla, diagnóstico y plan. Se guarda como borrador y se cierra; cerrada ya no se edita y
// solo admite correcciones con fecha y autor (permiso aparte).
import { useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { clError, VITALS, type Field, type Note, type ScreenProps, type Setup, type Vitals } from './tipos';

type Value = string | number | boolean;

/** Editor de la nota (nueva o borrador propio) */
export function NoteEditor({ branch, setup, customerId, appointmentId, serviceTemplate, note, onSaved, onCancel, flash }: {
  branch: ScreenProps['branch']; setup: Setup; customerId: string; appointmentId: string | null; serviceTemplate: string | null;
  note: Note | null; onSaved: () => void; onCancel: () => void; flash: (ok: boolean, text: string) => void;
}) {
  const { t } = useT();
  const [tpl, setTpl] = useState(note ? '' : serviceTemplate ?? '');
  const fields: Field[] = note ? note.fields : setup.templates.find((x) => x.id === tpl)?.fields ?? [];
  const showVitals = note ? true : setup.templates.find((x) => x.id === tpl)?.vitals ?? true;
  const [reason, setReason] = useState(note?.reason ?? '');
  const [vitals, setVitals] = useState<Record<string, string>>(Object.fromEntries(Object.entries(note?.vitals ?? {}).map(([k, v]) => [k, String(v)])));
  const [data, setData] = useState<Record<string, Value>>(note?.data ?? {});
  const [diagnosis, setDiagnosis] = useState(note?.diagnosis ?? '');
  const [plan, setPlan] = useState(note?.plan ?? '');
  const [busy, setBusy] = useState(false);

  const save = async (close: boolean) => {
    if (close && !window.confirm(t('cl.closeAsk'))) return;
    setBusy(true);
    try {
      const id = await rpc<string>('cl_note_save', {
        p_id: note?.id ?? null, p_branch: branch.id, p_customer: customerId, p_appointment: note ? null : appointmentId, p_template: note ? null : tpl || null,
        p_reason: reason.trim() || null, p_vitals: Object.fromEntries(Object.entries(vitals).filter(([, v]) => v.trim() !== '').map(([k, v]) => [k, Number(v.replace(',', '.'))])),
        p_data: data, p_diagnosis: diagnosis.trim() || null, p_plan: plan.trim() || null,
      });
      if (close) {
        // Si no se puede cerrar (falta un campo obligatorio), el borrador ya quedó guardado
        try { await rpc('cl_note_close', { p_id: id }); flash(true, t('cl.noteClosedOk')); }
        catch (e) { flash(false, clError((e as Error).message, t)); }
      } else flash(true, t('cl.noteSaved'));
      onSaved();
    } catch (e) { flash(false, clError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  return (
    <Card className="space-y-3">
      <h3 className="font-bold">📋 {note ? t('cl.editNote') : t('cl.newNote')}</h3>
      {!note && setup.templates.length > 0 && (
        <div><label className={ui.label}>{t('cl.template')}</label>
          <select value={tpl} onChange={(e) => { setTpl(e.target.value); setData({}); }} className={ui.input}>
            <option value="">{t('cl.noTemplate')}</option>
            {setup.templates.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
          </select></div>
      )}
      <div><label className={ui.label}>{t('cl.reason')}</label><textarea value={reason} maxLength={500} rows={2} onChange={(e) => setReason(e.target.value)} className={ui.input} /></div>
      {showVitals && (
        <div>
          <p className={ui.label}>{t('cl.vitals')}</p>
          <div className="grid grid-cols-3 gap-2 sm:grid-cols-5">
            {VITALS.map((k) => (
              <div key={k}><label className={`text-xs ${ui.muted}`}>{t(`cl.v.${k}` as DictKey)}</label>
                <input value={vitals[k] ?? ''} inputMode="decimal" onChange={(e) => setVitals({ ...vitals, [k]: e.target.value })} className={ui.input} /></div>
            ))}
          </div>
        </div>
      )}
      {fields.map((f) => <FieldInput key={f.key} f={f} value={data[f.key]} onChange={(v) => setData({ ...data, [f.key]: v })} />)}
      <div><label className={ui.label}>{t('cl.diagnosis')}</label><textarea value={diagnosis} maxLength={1000} rows={2} onChange={(e) => setDiagnosis(e.target.value)} className={ui.input} /></div>
      <div><label className={ui.label}>{t('cl.plan')}</label><textarea value={plan} maxLength={2000} rows={3} onChange={(e) => setPlan(e.target.value)} className={ui.input} /></div>
      <div className="flex flex-wrap gap-2">
        <button type="button" disabled={busy} onClick={() => void save(false)} className={`${ui.btnGhost} flex-1`}>{busy ? t('common.wait') : t('cl.saveDraft')}</button>
        <button type="button" disabled={busy} onClick={() => void save(true)} className={`${ui.btnPrimary} flex-1`}>{t('cl.closeNote')}</button>
        <button type="button" onClick={onCancel} className={ui.btnGhost}>{t('prod.cancel')}</button>
      </div>
    </Card>
  );
}

function FieldInput({ f, value, onChange }: { f: Field; value: Value | undefined; onChange: (v: Value) => void }) {
  const label = `${f.label}${f.required ? ' *' : ''}`;
  if (f.type === 'check') {
    return <label className="flex items-center gap-2 text-sm"><input type="checkbox" checked={!!value} onChange={(e) => onChange(e.target.checked)} /> {label}</label>;
  }
  if (f.type === 'select') {
    return (
      <div><label className={ui.label}>{label}</label>
        <select value={String(value ?? '')} onChange={(e) => onChange(e.target.value)} className={ui.input}>
          <option value="">—</option>
          {f.options.map((o) => <option key={o} value={o}>{o}</option>)}
        </select></div>
    );
  }
  if (f.type === 'long') {
    return <div><label className={ui.label}>{label}</label><textarea value={String(value ?? '')} maxLength={4000} rows={3} onChange={(e) => onChange(e.target.value)} className={ui.input} /></div>;
  }
  return (
    <div><label className={ui.label}>{label}</label>
      <input type={f.type === 'date' ? 'date' : 'text'} inputMode={f.type === 'number' ? 'decimal' : undefined} value={String(value ?? '')} maxLength={300}
        onChange={(e) => onChange(f.type === 'number' && e.target.value.trim() !== '' && !Number.isNaN(Number(e.target.value.replace(',', '.'))) ? Number(e.target.value.replace(',', '.')) : e.target.value)} className={ui.input} /></div>
  );
}

/** Una nota ya escrita, con sus correcciones */
export function NoteView({ n, canAmend, busy, onEdit, onAmend }: {
  n: Note; canAmend: boolean; busy: boolean; onEdit: () => void; onAmend: (text: string) => void;
}) {
  const { t } = useT();
  const [amend, setAmend] = useState<string | null>(null);
  const vit = Object.entries(n.vitals as Vitals).filter(([, v]) => v !== undefined && v !== null);
  const fieldText = (f: Field) => {
    const v = n.data[f.key];
    if (v === undefined || v === '') return null;
    return f.type === 'check' ? (v ? t('cl.yes') : t('cl.no')) : String(v);
  };
  return (
    <div className="space-y-2 rounded-xl border border-slate-200 p-3 text-sm dark:border-slate-800">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <b>{n.created_at.slice(0, 10)} · {n.staff}{n.template ? ` · ${n.template}` : ''}</b>
        <span className={`rounded-full px-2 py-0.5 text-xs font-bold ${n.status === 'closed' ? 'bg-emerald-500/10 text-emerald-700 dark:text-emerald-300' : 'bg-amber-500/10 text-amber-700 dark:text-amber-300'}`}>
          {t(n.status === 'closed' ? 'cl.noteClosed' : 'cl.noteDraft')}
        </span>
      </div>
      {n.reason && <p><span className={ui.muted}>{t('cl.reason')}:</span> {n.reason}</p>}
      {vit.length > 0 && <p className={ui.muted}>{vit.map(([k, v]) => `${t(`cl.v.${k}` as DictKey)} ${v}`).join(' · ')}</p>}
      {n.fields.map((f) => { const x = fieldText(f); return x ? <p key={f.key} className="whitespace-pre-line"><span className={ui.muted}>{f.label}:</span> {x}</p> : null; })}
      {n.diagnosis && <p className="whitespace-pre-line"><span className={ui.muted}>{t('cl.diagnosis')}:</span> {n.diagnosis}</p>}
      {n.plan && <p className="whitespace-pre-line"><span className={ui.muted}>{t('cl.plan')}:</span> {n.plan}</p>}
      {n.amendments.map((m, k) => (
        <p key={k} className="rounded-lg bg-slate-500/10 px-2 py-1 whitespace-pre-line">✏️ {m.text} <span className={`text-xs ${ui.muted}`}>· {m.staff} · {m.created_at.slice(0, 16).replace('T', ' ')}</span></p>
      ))}
      <div className="flex flex-wrap gap-2">
        {n.status === 'draft' && n.mine && <button type="button" onClick={onEdit} className={`${ui.btnGhost} !py-1 text-xs`}>✏️ {t('cl.editNote')}</button>}
        {n.status === 'closed' && canAmend && amend === null && <button type="button" onClick={() => setAmend('')} className={`${ui.btnGhost} !py-1 text-xs`}>✏️ {t('cl.amend')}</button>}
      </div>
      {amend !== null && (
        <div className="space-y-2">
          <textarea value={amend} maxLength={2000} rows={2} placeholder={t('cl.amendHint')} aria-label={t('cl.amend')} onChange={(e) => setAmend(e.target.value)} className={ui.input} />
          <div className="flex gap-2">
            <button type="button" disabled={busy || !amend.trim()} onClick={() => { onAmend(amend.trim()); setAmend(null); }} className={`${ui.btnPrimary} flex-1`}>{t('cl.amendSave')}</button>
            <button type="button" onClick={() => setAmend(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
          </div>
        </div>
      )}
    </div>
  );
}
