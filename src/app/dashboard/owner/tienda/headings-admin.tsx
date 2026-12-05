'use client';
import { useCallback, useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import type { StoreHeading } from '../../../tienda/headings';

// Títulos y subtítulos de la tienda: separan los productos (ej. «Almuerzo completo» · «13 Bs + refresco»).
export type HeadingsData = { can: boolean; headings: StoreHeading[]; products: Record<string, string> };

export function useStoreHeadings(companyId: string) {
  const [data, setData] = useState<HeadingsData | null>(null);
  const load = useCallback(async () => {
    if (!companyId) return;
    try { setData(await rpc<HeadingsData>('store_headings_admin', { p_company: companyId })); } catch { setData(null); }
  }, [companyId]);
  useEffect(() => { load(); }, [load]);
  return { data, reload: load };
}

export function HeadingsCard({ companyId, data, onChanged, flash }: {
  companyId: string; data: HeadingsData; onChanged: () => Promise<void>; flash: (ok: boolean, text: string) => void;
}) {
  const { t } = useT();
  const [text, setText] = useState('');
  const [level, setLevel] = useState<1 | 2>(1);
  const [edit, setEdit] = useState<{ id: string; text: string; level: 1 | 2 } | null>(null);
  const [busy, setBusy] = useState(false);
  const run = async (fn: () => Promise<unknown>, ok?: string) => {
    setBusy(true);
    try { await fn(); await onChanged(); if (ok) flash(true, ok); }
    catch (e) { const m = (e as Error).message; flash(false, m.includes('HEADING_LIMIT') ? t('sh.limit') : m.includes('HEADING_INVALID') ? t('sh.invalid') : t('err.generic')); }
    finally { setBusy(false); }
  };
  const add = (e: React.FormEvent) => {
    e.preventDefault();
    if (!text.trim()) return;
    run(() => rpc('save_store_heading', { p_company: companyId, p_id: null, p_level: level, p_text: text.trim() }), t('sh.added')).then(() => setText(''));
  };
  const lv = (l: 1 | 2, on: boolean, set: (l: 1 | 2) => void) => (
    <button type="button" aria-pressed={on} onClick={() => set(l)}
      className={`rounded-full border px-3 py-1.5 text-xs font-bold cursor-pointer ${on ? 'border-blue-600 bg-blue-600 text-white' : 'border-slate-300 dark:border-slate-700'}`}>
      {l === 1 ? t('sh.title') : t('sh.subtitle')}
    </button>
  );
  return (
    <Card className="space-y-3">
      <div>
        <h2 className="font-bold">📑 {t('sh.cardTitle')}</h2>
        <p className={`text-xs ${ui.muted}`}>{t('sh.hint')}</p>
      </div>
      {data.headings.length > 0 && (
        <ul className="divide-y divide-slate-200 dark:divide-slate-800">
          {data.headings.map((h, i) => (
            <li key={h.id} className="flex items-center gap-2 py-2">
              {edit?.id === h.id ? (
                <form className="flex flex-1 flex-wrap items-center gap-2" onSubmit={(e) => { e.preventDefault(); run(() => rpc('save_store_heading', { p_company: companyId, p_id: h.id, p_level: edit.level, p_text: edit.text.trim() })).then(() => setEdit(null)); }}>
                  <input autoFocus maxLength={80} value={edit.text} onChange={(e) => setEdit({ ...edit, text: e.target.value })} className={`${ui.input} min-w-0 flex-1 !py-1.5 text-sm`} />
                  {lv(1, edit.level === 1, (l) => setEdit({ ...edit, level: l }))}{lv(2, edit.level === 2, (l) => setEdit({ ...edit, level: l }))}
                  <button type="submit" disabled={busy || !edit.text.trim()} className={`${ui.btnPrimary} !py-1.5 text-sm`}>{t('sh.save')}</button>
                  <button type="button" onClick={() => setEdit(null)} className={`${ui.btnGhost} !py-1.5 text-sm`}>{t('prod.cancel')}</button>
                </form>
              ) : (
                <>
                  <p className={`min-w-0 flex-1 truncate ${h.level === 1 ? 'font-extrabold' : `ps-4 text-sm font-semibold ${ui.muted}`}`}>{h.text}</p>
                  {data.can && (
                    <div className="flex shrink-0 items-center gap-1">
                      <button type="button" aria-label={t('sh.up')} disabled={busy || i === 0} onClick={() => run(() => rpc('move_store_heading', { p_id: h.id, p_dir: -1 }))} className="grid h-8 w-8 place-items-center rounded-lg cursor-pointer hover:bg-slate-100 disabled:opacity-30 dark:hover:bg-slate-800">↑</button>
                      <button type="button" aria-label={t('sh.down')} disabled={busy || i === data.headings.length - 1} onClick={() => run(() => rpc('move_store_heading', { p_id: h.id, p_dir: 1 }))} className="grid h-8 w-8 place-items-center rounded-lg cursor-pointer hover:bg-slate-100 disabled:opacity-30 dark:hover:bg-slate-800">↓</button>
                      <button type="button" aria-label={t('sh.edit')} disabled={busy} onClick={() => setEdit({ id: h.id, text: h.text, level: h.level })} className="grid h-8 w-8 place-items-center rounded-lg cursor-pointer hover:bg-slate-100 dark:hover:bg-slate-800">✏️</button>
                      <button type="button" aria-label={t('sh.remove')} disabled={busy} onClick={() => run(() => rpc('remove_store_heading', { p_id: h.id }), t('sh.removed'))} className="grid h-8 w-8 place-items-center rounded-lg cursor-pointer hover:bg-slate-100 dark:hover:bg-slate-800">🗑️</button>
                    </div>
                  )}
                </>
              )}
            </li>
          ))}
        </ul>
      )}
      {data.can && (
        <form onSubmit={add} className="flex flex-wrap items-center gap-2">
          <input maxLength={80} value={text} onChange={(e) => setText(e.target.value)} placeholder={t('sh.placeholder')} className={`${ui.input} min-w-0 flex-1 basis-48`} />
          {lv(1, level === 1, setLevel)}{lv(2, level === 2, setLevel)}
          <button type="submit" disabled={busy || !text.trim()} className={ui.btnPrimary}>+ {t('sh.add')}</button>
        </form>
      )}
    </Card>
  );
}

/** Elegir debajo de qué título o subtítulo va un producto de la tienda */
export function HeadingPicker({ productId, data, onChanged, flash }: {
  productId: string; data: HeadingsData; onChanged: () => Promise<void>; flash: (ok: boolean, text: string) => void;
}) {
  const { t } = useT();
  if (!data.headings.length) return null;
  return (
    <select value={data.products[productId] ?? ''} disabled={!data.can}
      onChange={async (e) => {
        try { await rpc('set_product_heading', { p_product: productId, p_heading: e.target.value || null }); await onChanged(); }
        catch { flash(false, t('err.generic')); }
      }}
      aria-label={t('sh.under')} className={`${ui.input} mt-1 !py-1.5 text-xs`}>
      <option value="">{t('sh.noHeading')}</option>
      {data.headings.map((h) => <option key={h.id} value={h.id}>{h.level === 2 ? '  · ' : ''}{h.text}</option>)}
    </select>
  );
}
