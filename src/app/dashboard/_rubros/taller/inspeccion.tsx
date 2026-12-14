'use client';
// Taller: inspección por semáforo. El técnico revisa cada punto (verde bien, amarillo pronto, rojo urgente) con nota,
// precio estimado y foto. El cliente decide cada punto (aquí o desde su enlace): lo aprobado pasa a la orden como trabajo;
// lo que no aprueba queda como recomendado y aparece en su próxima visita.
import { useState } from 'react';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { parseAmount } from '../../_nucleo/datos/format';
import { compressImage } from '../../_nucleo/datos/image';
import { uploadSaleFile, useSignedUrls } from '../../_nucleo/ventas/sale-files';
import { photoErrorKey } from '../../_nucleo/interfaz/photo-picker';
import { useOrgId } from '../../_nucleo/datos/live';
import { INSPECTION, groupOf, light, woError, type Call, type Detail, type Inspection, type Light, type Perms } from './tipos';

const LIGHTS: Light[] = ['green', 'yellow', 'red'];

export function InspectionCard({ d, perms, open, editable, busy, fmt, call }: {
  d: Detail; perms: Perms; open: boolean; editable: boolean; busy: boolean; fmt: (n: number) => string; call: Call;
}) {
  const { t, lang } = useT();
  const [edit, setEdit] = useState<{ item: string; status: Light; note: string; estimate: string; photo: File | null } | null>(null);
  const [err, setErr] = useState('');
  const org = useOrgId();
  const kind = d.asset?.kind ?? 'other';
  const urls = useSignedUrls(d.inspection.map((i) => i.photo).filter((p): p is string => !!p));
  // Los puntos se guardan con su nombre (en el idioma de quien revisa); los ya revisados no se repiten en la lista
  const catalog = INSPECTION[groupOf(kind)].map((k) => t(`shop.in.${k}` as DictKey)).filter((n) => !d.inspection.some((i) => i.item === n));

  const save = async () => {
    if (!edit) return;
    setErr('');
    let photo: string | null = null;
    try {
      if (edit.photo && org) photo = await uploadSaleFile(org, d.branch_id, 'wo', await compressImage(edit.photo));
    } catch (e) { const m = (e as Error).message; setErr(m.startsWith('PHOTO') ? t(photoErrorKey(m)) : woError(m, t)); return; }
    const est = edit.estimate.trim() === '' ? null : parseAmount(edit.estimate);
    if (await call('wo_inspection_set', { p_wo: d.id, p_item: edit.item, p_status: edit.status, p_note: edit.note, p_estimate: est, p_photo: photo }, t('shop.saved'))) setEdit(null);
  };

  return (
    <Card className="space-y-3">
      <h3 className="font-bold">🚦 {t('shop.ins.title')}</h3>

      {d.recommended.length > 0 && (
        <div className="rounded-xl bg-amber-50 p-3 text-sm dark:bg-amber-500/10">
          <p className="font-semibold text-amber-800 dark:text-amber-300">💡 {t('shop.ins.recommended')}</p>
          <ul className="mt-1 space-y-0.5">
            {d.recommended.map((r, i) => (
              <li key={i} className="flex items-center gap-2">
                <span className={`h-2.5 w-2.5 shrink-0 rounded-full ${light[r.status]}`} />
                <span className="min-w-0 flex-1 truncate">{r.item}{r.note ? ` · ${r.note}` : ''}</span>
                <span className={`text-xs ${ui.muted}`}>{new Date(r.at).toLocaleDateString(lang)}{r.estimate ? ` · ${fmt(r.estimate)}` : ''}</span>
              </li>
            ))}
          </ul>
        </div>
      )}

      {d.inspection.length > 0 && (
        <ul className="divide-y divide-slate-100 text-sm dark:divide-slate-800">
          {d.inspection.map((i) => <Row key={i.id} i={i} url={i.photo ? urls[i.photo] : undefined} fmt={fmt}
            canDecide={perms.quote && editable && i.status !== 'green' && !i.decision} busy={busy}
            onDecide={(approve) => call('wo_inspection_decide', { p_id: i.id, p_approve: approve }, t(approve ? 'shop.ins.approvedOk' : 'shop.saved'))}
            onEdit={perms.diagnose && open && !i.decision ? () => setEdit({ item: i.item, status: i.status, note: i.note ?? '', estimate: i.estimate != null ? String(i.estimate) : '', photo: null }) : undefined} />)}
        </ul>
      )}

      {perms.diagnose && open && (edit ? (
        <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
          <p className="font-semibold">{edit.item}</p>
          <div className="grid grid-cols-3 gap-1.5">
            {LIGHTS.map((l) => (
              <button key={l} type="button" onClick={() => setEdit({ ...edit, status: l })}
                className={`flex items-center justify-center gap-1.5 rounded-lg py-2 text-xs font-bold cursor-pointer ${edit.status === l ? 'ring-2 ring-blue-600' : 'border border-slate-300 dark:border-slate-700'}`}>
                <span className={`h-3 w-3 rounded-full ${light[l]}`} /> {t(`shop.ins.${l}` as DictKey)}
              </button>
            ))}
          </div>
          <input value={edit.note} onChange={(e) => setEdit({ ...edit, note: e.target.value })} maxLength={300} placeholder={t('shop.ins.note')} className={ui.input} />
          {edit.status !== 'green' && (
            <input inputMode="decimal" value={edit.estimate} onChange={(e) => setEdit({ ...edit, estimate: e.target.value })} placeholder={t('shop.ins.estimate')} className={ui.input} />
          )}
          <label className={`${ui.btnGhost} block w-full text-center text-xs cursor-pointer`}>
            📷 {edit.photo ? edit.photo.name : t('shop.ins.photo')}
            <input type="file" accept="image/*" capture="environment" className="hidden" onChange={(e) => setEdit({ ...edit, photo: e.target.files?.[0] ?? null })} />
          </label>
          {err && <p className="text-xs font-semibold text-red-600 dark:text-red-400">{err}</p>}
          <div className="grid grid-cols-2 gap-2">
            <button type="button" onClick={() => setEdit(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
            <button type="button" disabled={busy} onClick={save} className={ui.btnPrimary}>{t('prod.save')}</button>
          </div>
        </div>
      ) : catalog.length > 0 && (
        <div className="flex flex-wrap gap-1.5">
          {catalog.map((n) => (
            <button key={n} type="button" onClick={() => setEdit({ item: n, status: 'green', note: '', estimate: '', photo: null })}
              className="rounded-full border border-slate-300 px-3 py-1.5 text-xs font-semibold cursor-pointer dark:border-slate-700">+ {n}</button>
          ))}
        </div>
      ))}
    </Card>
  );
}

function Row({ i, url, fmt, canDecide, busy, onDecide, onEdit }: {
  i: Inspection; url?: string; fmt: (n: number) => string; canDecide: boolean; busy: boolean;
  onDecide: (approve: boolean) => void; onEdit?: () => void;
}) {
  const { t } = useT();
  return (
    <li className="space-y-1.5 py-2">
      <div className="flex items-center gap-2">
        <span className={`h-3 w-3 shrink-0 rounded-full ${light[i.status]}`} aria-label={t(`shop.ins.${i.status}` as DictKey)} />
        <button type="button" disabled={!onEdit} onClick={onEdit} className="min-w-0 flex-1 truncate text-left font-semibold disabled:cursor-default cursor-pointer">
          {i.item}{i.note ? <span className={`font-normal ${ui.muted}`}> · {i.note}</span> : null}
        </button>
        {i.estimate != null && <span className="shrink-0 font-semibold">{fmt(i.estimate)}</span>}
        {i.decision && <span className="shrink-0 rounded-full bg-slate-100 px-2 py-0.5 text-[11px] font-bold dark:bg-slate-800">{t(`shop.ins.d.${i.decision}` as DictKey)}</span>}
      </div>
      {/* eslint-disable-next-line @next/next/no-img-element */}
      {url && <img src={url} alt={i.item} className="h-24 w-24 rounded-lg object-cover" />}
      {canDecide && (
        <div className="grid grid-cols-2 gap-2">
          <button type="button" disabled={busy} onClick={() => onDecide(false)} className={`${ui.btnGhost} !py-1.5 text-xs`}>{t('shop.ins.decline')}</button>
          <button type="button" disabled={busy} onClick={() => onDecide(true)} className={`${ui.btnPrimary} !py-1.5 text-xs`}>{t('shop.ins.approve')}</button>
        </div>
      )}
    </li>
  );
}
