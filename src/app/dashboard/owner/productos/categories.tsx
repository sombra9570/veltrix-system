'use client';
// Categorías de productos: se crean en Productos y agrupan los productos en el Punto de venta (cuadros por categoría).
import { useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';

export type Cat = { id: string; name: string; n: number };

export function CategoryBar({ companyId, cats, selected, onSelect, total, without, onChanged, flash }: {
  companyId: string; cats: Cat[]; selected: string; onSelect: (id: string) => void; total: number; without: number;
  onChanged: () => Promise<void>; flash: (ok: boolean, text: string) => void;
}) {
  const { t } = useT();
  const [adding, setAdding] = useState(false);
  const [name, setName] = useState('');
  const [editing, setEditing] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const cur = cats.find((c) => c.id === selected) ?? null;

  const run = async (fn: () => Promise<unknown>, ok?: string) => {
    setBusy(true);
    try { await fn(); await onChanged(); if (ok) flash(true, ok); }
    catch (e) {
      const m = (e as Error).message;
      flash(false, /CATEGORY_EXISTS/.test(m) ? t('pcat.exists') : /CATEGORY_LIMIT/.test(m) ? t('pcat.limit') : /PERM_DENIED/.test(m) ? t('err.permDenied') : t('err.generic'));
    } finally { setBusy(false); }
  };
  const save = () => {
    const n = name.trim();
    if (!n) return;
    run(() => rpc('save_product_category', { p_company: companyId, p_id: editing, p_name: n }), t('pcat.saved'))
      .then(() => { setName(''); setAdding(false); setEditing(null); });
  };

  const chip = (id: string, label: string, n: number) => (
    <button key={id || 'all'} type="button" aria-pressed={selected === id} onClick={() => onSelect(id)}
      className={`shrink-0 whitespace-nowrap rounded-full px-3.5 py-2 text-sm font-bold cursor-pointer ${selected === id ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
      {label} <span className={`text-xs font-semibold ${selected === id ? 'text-white/80' : ui.muted}`}>{n}</span>
    </button>
  );

  return (
    <div className="space-y-2">
      <div className="-mx-1 flex gap-2 overflow-x-auto px-1 pb-1 [scrollbar-width:none]" role="group" aria-label={t('pcat.title')}>
        {chip('', t('pcat.all'), total)}
        {cats.map((c) => chip(c.id, c.name, c.n))}
        {cats.length > 0 && without > 0 && chip('none', t('pcat.none'), without)}
        <button type="button" onClick={() => { setAdding(true); setEditing(null); setName(''); }}
          className="shrink-0 whitespace-nowrap rounded-full border border-dashed border-slate-400 px-3.5 py-2 text-sm font-bold cursor-pointer dark:border-slate-600">
          + {t('pcat.add')}
        </button>
      </div>

      {(adding || editing) && (
        <div className="flex gap-2">
          <input autoFocus value={name} maxLength={40} onChange={(e) => setName(e.target.value)} onKeyDown={(e) => { if (e.key === 'Enter') { e.preventDefault(); save(); } }}
            placeholder={t('pcat.placeholder')} className={ui.input} aria-label={t('pcat.name')} />
          <button type="button" disabled={busy || !name.trim()} onClick={save} className={`${ui.btnPrimary} shrink-0`}>{t('prod.save')}</button>
          <button type="button" onClick={() => { setAdding(false); setEditing(null); }} className={`${ui.btnGhost} shrink-0`}>{t('prod.cancel')}</button>
        </div>
      )}

      {/* Categoría elegida: renombrar, mover o quitar */}
      {cur && !adding && !editing && (
        <div className="flex flex-wrap items-center gap-2 text-sm">
          <button type="button" disabled={busy} onClick={() => { setEditing(cur.id); setName(cur.name); }} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold cursor-pointer dark:border-slate-700">✏️ {t('pcat.rename')}</button>
          <button type="button" disabled={busy} aria-label={t('pcat.left')} onClick={() => run(() => rpc('move_product_category', { p_id: cur.id, p_dir: -1 }))} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold cursor-pointer dark:border-slate-700">←</button>
          <button type="button" disabled={busy} aria-label={t('pcat.right')} onClick={() => run(() => rpc('move_product_category', { p_id: cur.id, p_dir: 1 }))} className="rounded-lg border border-slate-300 px-3 py-1.5 font-semibold cursor-pointer dark:border-slate-700">→</button>
          <button type="button" disabled={busy}
            onClick={() => { if (window.confirm(t('pcat.confirmDelete', { name: cur.name }))) run(() => rpc('delete_product_category', { p_id: cur.id }), t('pcat.deleted')).then(() => onSelect('')); }}
            className="rounded-lg border border-red-300 px-3 py-1.5 font-semibold text-red-600 cursor-pointer dark:border-red-500/40 dark:text-red-400">🗑️ {t('pcat.delete')}</button>
        </div>
      )}
    </div>
  );
}
