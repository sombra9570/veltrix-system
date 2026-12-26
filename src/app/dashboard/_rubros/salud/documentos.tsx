'use client';
// Salud: recetas, órdenes de exámenes, informes y certificados del paciente. Cada tipo con su permiso; se imprimen con los
// datos del profesional (especialidad y matrícula), del paciente y de la sucursal. No se editan: quien la hizo puede
// anularla el mismo día y queda marcada en la historia.
import { useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { escHtml, openPrintWindow, writePrintWindow } from '../../_nucleo/interfaz/imprimir';
import { clError, DOC_KINDS, DOC_PERM, type Doc, type DocItem, type DocKind, type Perms, type PrintDoc, type ScreenProps } from './tipos';

type Form = { kind: DocKind; items: DocItem[]; body: string };
const emptyItem = (k: DocKind): DocItem => (k === 'prescription' ? { drug: '', dose: '', frequency: '', duration: '', note: '' } : { exam: '', note: '' });

export function Documentos({ branch, perms, customerId, appointmentId, docs, edit, flash, reload }: {
  branch: ScreenProps['branch']; perms: Perms; customerId: string; appointmentId: string | null; docs: Doc[]; edit: boolean;
  flash: (ok: boolean, text: string) => void; reload: () => void;
}) {
  const { t } = useT();
  const kinds = DOC_KINDS.filter((k) => perms[DOC_PERM[k]]);
  const [form, setForm] = useState<Form | null>(null);
  const [busy, setBusy] = useState(false);
  const listed = form?.kind === 'prescription' || form?.kind === 'exam_order';

  // La ventana se abre con el toque (antes de esperar nada) y después se llena
  const print = (id: string) => { const w = openPrintWindow(800, 900); if (w) void fill(w, id); };
  const fill = async (w: Window, id: string) => {
    try {
      const d = await rpc<PrintDoc>('cl_document_get', { p_id: id });
      const items = d.kind === 'prescription'
        ? `<ol>${d.items.map((i) => `<li><b>${escHtml(i.drug ?? '')}</b>${[i.dose, i.frequency, i.duration].filter(Boolean).map((x) => ` · ${escHtml(String(x))}`).join('')}${i.note ? `<br><i>${escHtml(i.note)}</i>` : ''}</li>`).join('')}</ol>`
        : d.kind === 'exam_order' ? `<ul>${d.items.map((i) => `<li>${escHtml(i.exam ?? '')}${i.note ? ` · <i>${escHtml(i.note)}</i>` : ''}</li>`).join('')}</ul>` : '';
      writePrintWindow(w, {
        title: escHtml(t(`cl.doc.${d.kind}` as DictKey)),
        css: 'body{font-family:system-ui,sans-serif;padding:32px;max-width:720px;margin:auto} header{border-bottom:1px solid #000;padding-bottom:8px;margin-bottom:16px} p.t{white-space:pre-line} .sig{margin-top:64px;border-top:1px solid #000;width:280px;padding-top:4px} .void{color:#b91c1c;font-weight:bold}',
        body: `<header><h2 style="margin:0">${escHtml(d.company)}</h2>${d.header ? `<div>${escHtml(d.header)}</div>` : ''}</header>
          ${d.voided ? `<p class="void">${escHtml(t('cl.voided'))}</p>` : ''}
          <h3>${escHtml(t(`cl.doc.${d.kind}` as DictKey))}</h3>
          <p>${escHtml(t('cl.patient'))}: <b>${escHtml(d.patient)}</b>${d.doc ? ` · ${escHtml(d.doc)}` : ''}${d.age !== null ? ` · ${escHtml(t('cl.ageYears', { n: d.age }))}` : ''}<br>${escHtml(t('cl.date'))}: ${escHtml(d.date)}</p>
          ${items}${d.body ? `<p class="t">${escHtml(d.body)}</p>` : ''}
          <div class="sig">${escHtml(d.staff)}${d.specialty ? `<br>${escHtml(d.specialty)}` : ''}${d.license ? `<br>${escHtml(t('cl.license'))}: ${escHtml(d.license)}` : ''}</div>`,
      });
    } catch (e) { w.close(); flash(false, clError((e as Error).message, t)); }
  };

  const save = async () => {
    if (!form) return;
    const w = openPrintWindow(800, 900);
    setBusy(true);
    try {
      const id = await rpc<string>('cl_document_add', {
        p_branch: branch.id, p_customer: customerId, p_appointment: appointmentId, p_kind: form.kind,
        p_items: listed ? form.items : [], p_body: form.body.trim() || null,
      });
      flash(true, t('cl.docSaved')); setForm(null); reload();
      if (w) void fill(w, id);
    } catch (e) { w?.close(); flash(false, clError((e as Error).message, t)); }
    finally { setBusy(false); }
  };
  const voidDoc = async (id: string) => {
    if (!window.confirm(t('cl.voidAsk'))) return;
    setBusy(true);
    try { await rpc('cl_document_void', { p_id: id }); flash(true, t('cl.voidedOk')); reload(); }
    catch (e) { flash(false, clError((e as Error).message, t)); }
    finally { setBusy(false); }
  };
  const setItem = (k: number, v: Partial<DocItem>) => form && setForm({ ...form, items: form.items.map((x, j) => (j === k ? { ...x, ...v } : x)) });

  return (
    <div className="space-y-2">
      {edit && kinds.length > 0 && !form && (
        <div className="flex flex-wrap gap-2">
          {kinds.map((k) => <button key={k} type="button" onClick={() => setForm({ kind: k, items: [emptyItem(k)], body: '' })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t(`cl.doc.${k}` as DictKey)}</button>)}
        </div>
      )}
      {form && (
        <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
          <p className="font-bold">{t(`cl.doc.${form.kind}` as DictKey)}</p>
          {listed && form.items.map((i, k) => (
            <div key={k} className="grid grid-cols-2 gap-2 sm:grid-cols-6">
              {form.kind === 'prescription' ? (
                <>
                  <input value={i.drug ?? ''} maxLength={120} placeholder={t('cl.drug')} aria-label={t('cl.drug')} onChange={(e) => setItem(k, { drug: e.target.value })} className={`${ui.input} col-span-2`} />
                  <input value={i.dose ?? ''} maxLength={60} placeholder={t('cl.dose')} aria-label={t('cl.dose')} onChange={(e) => setItem(k, { dose: e.target.value })} className={ui.input} />
                  <input value={i.frequency ?? ''} maxLength={60} placeholder={t('cl.frequency')} aria-label={t('cl.frequency')} onChange={(e) => setItem(k, { frequency: e.target.value })} className={ui.input} />
                  <input value={i.duration ?? ''} maxLength={60} placeholder={t('cl.duration')} aria-label={t('cl.duration')} onChange={(e) => setItem(k, { duration: e.target.value })} className={ui.input} />
                </>
              ) : (
                <input value={i.exam ?? ''} maxLength={120} placeholder={t('cl.exam')} aria-label={t('cl.exam')} onChange={(e) => setItem(k, { exam: e.target.value })} className={`${ui.input} col-span-2 sm:col-span-3`} />
              )}
              <div className={`flex gap-1 ${form.kind === 'prescription' ? '' : 'sm:col-span-3'}`}>
                <input value={i.note ?? ''} maxLength={200} placeholder={t('cl.itemNote')} aria-label={t('cl.itemNote')} onChange={(e) => setItem(k, { note: e.target.value })} className={`${ui.input} min-w-0 flex-1`} />
                {form.items.length > 1 && <button type="button" onClick={() => setForm({ ...form, items: form.items.filter((_, j) => j !== k) })} aria-label={t('pos.removeItem')} className={`${ui.btnGhost} !px-2`}>✕</button>}
              </div>
            </div>
          ))}
          {listed && form.items.length < 30 && <button type="button" onClick={() => setForm({ ...form, items: [...form.items, emptyItem(form.kind)] })} className={`${ui.btnGhost} !py-1 text-sm`}>➕ {t('cl.addLine')}</button>}
          <textarea value={form.body} maxLength={6000} rows={listed ? 2 : 6} placeholder={listed ? t('cl.docNotes') : t('cl.docBody')} aria-label={t('cl.docBody')}
            onChange={(e) => setForm({ ...form, body: e.target.value })} className={ui.input} />
          <div className="flex gap-2">
            <button type="button" disabled={busy} onClick={() => void save()} className={`${ui.btnPrimary} flex-1`}>{busy ? t('common.wait') : t('cl.docSavePrint')}</button>
            <button type="button" onClick={() => setForm(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
          </div>
        </div>
      )}
      {docs.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('cl.noDocs')}</p> : docs.map((d) => (
        <div key={d.id} className={`flex flex-wrap items-center justify-between gap-2 text-sm ${d.voided ? 'opacity-60' : ''}`}>
          <span className="min-w-0">
            <b>{t(`cl.doc.${d.kind}` as DictKey)}</b> · {d.created_at.slice(0, 10)} · {d.staff}
            {d.items.length > 0 && <span className={ui.muted}> · {d.items.map((i) => i.drug ?? i.exam).filter(Boolean).join(', ')}</span>}
            {d.voided && <span className="ml-1 text-red-600 dark:text-red-400">· {t('cl.voided')}</span>}
          </span>
          <span className="flex gap-2">
            <button type="button" onClick={() => print(d.id)} className={`${ui.btnGhost} !py-1 text-xs`}>🖨️ {t('cl.print')}</button>
            {edit && d.mine && d.today && !d.voided && <button type="button" disabled={busy} onClick={() => void voidDoc(d.id)} className={`${ui.btnGhost} !py-1 text-xs`}>{t('cl.void')}</button>}
          </span>
        </div>
      ))}
    </div>
  );
}
