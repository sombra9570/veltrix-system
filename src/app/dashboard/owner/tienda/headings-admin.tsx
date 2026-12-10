'use client';
import { useCallback, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { sectionBg, type StoreHeading } from '../../../tienda/headings';
import { supabase } from '../../../../lib/supabase';
import { compressImage, extFor, storeImageUrl } from '../../_nucleo/datos/image';
import { COLOR_GRID } from '../../../store-theme';
import { Sheet } from '../../_nucleo/interfaz/sheet';
import { useLoadOnOpen } from '../../_nucleo/datos/sync';
import { IconClose } from '../../../icons';

type Lv = 0 | 1 | 2;

// Secciones, títulos y subtítulos de la tienda: la sección es una pantalla de la carta (ej. «Almuerzos») con su fondo;
// los títulos y subtítulos separan los productos dentro (ej. «Almuerzo completo» · «13 Bs + refresco»).
export type HeadingsData = { can: boolean; headings: StoreHeading[]; products: Record<string, string>; from_categories?: boolean };

export function useStoreHeadings(companyId: string) {
  const [data, setData] = useState<HeadingsData | null>(null);
  const load = useCallback(async () => {
    if (!companyId) return;
    try { setData(await rpc<HeadingsData>('store_headings_admin', { p_company: companyId })); } catch { setData(null); }
  }, [companyId]);
  useLoadOnOpen(load);
  return { data, reload: load };
}

export function HeadingsCard({ companyId, orgId, data, onChanged, flash }: {
  companyId: string; orgId: string; data: HeadingsData; onChanged: () => Promise<void>; flash: (ok: boolean, text: string) => void;
}) {
  const { t } = useT();
  const [text, setText] = useState('');
  const [level, setLevel] = useState<Lv>(1);
  const [edit, setEdit] = useState<{ id: string; text: string; level: Lv } | null>(null);
  const [bgOf, setBgOf] = useState<string | null>(null); // sección cuyo fondo se está eligiendo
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
  const lv = (l: Lv, on: boolean, set: (l: Lv) => void) => (
    <button type="button" aria-pressed={on} onClick={() => set(l)}
      className={`rounded-full border px-3 py-1.5 text-xs font-bold cursor-pointer ${on ? 'border-blue-600 bg-blue-600 text-white' : 'border-slate-300 dark:border-slate-700'}`}>
      {l === 0 ? t('sh.section') : l === 1 ? t('sh.title') : t('sh.subtitle')}
    </button>
  );
  return (
    <Card className="space-y-3">
      <div>
        <h2 className="font-bold">📑 {data.from_categories ? t('sh.sectionsTitle') : t('sh.cardTitle')}</h2>
        <p className={`text-xs ${ui.muted}`}>{data.from_categories ? t('sh.fromCatsOrder') : t('sh.hint')}</p>
      </div>
      {data.headings.length > 0 && (
        <ul className="divide-y divide-slate-200 dark:divide-slate-800">
          {data.headings.map((h, i) => (
            <li key={h.id} className="flex flex-wrap items-center gap-2 py-2">
              {edit?.id === h.id ? (
                <form className="flex flex-1 flex-wrap items-center gap-2" onSubmit={(e) => { e.preventDefault(); run(() => rpc('save_store_heading', { p_company: companyId, p_id: h.id, p_level: edit.level, p_text: edit.text.trim() })).then(() => setEdit(null)); }}>
                  <input autoFocus maxLength={80} value={edit.text} onChange={(e) => setEdit({ ...edit, text: e.target.value })} className={`${ui.input} min-w-0 flex-1 !py-1.5 text-sm`} />
                  {([0, 1, 2] as const).map((l) => <span key={l}>{lv(l, edit.level === l, (x) => setEdit({ ...edit, level: x }))}</span>)}
                  <button type="submit" disabled={busy || !edit.text.trim()} className={`${ui.btnPrimary} !py-1.5 text-sm`}>{t('sh.save')}</button>
                  <button type="button" onClick={() => setEdit(null)} className={`${ui.btnGhost} !py-1.5 text-sm`}>{t('prod.cancel')}</button>
                </form>
              ) : (
                <>
                  {h.level === 0 ? (
                    <p className="flex min-w-0 flex-1 items-center gap-2">
                      <span className="shrink-0 rounded-md bg-blue-600 px-1.5 py-0.5 text-[10px] font-bold uppercase text-white">{t('sh.section')}</span>
                      <span className="truncate font-extrabold">{h.text}</span>
                    </p>
                  ) : <p className={`min-w-0 flex-1 truncate ${h.level === 1 ? 'ps-2 font-extrabold' : `ps-6 text-sm font-semibold ${ui.muted}`}`}>{h.text}</p>}
                  {data.can && (
                    <div className="flex shrink-0 items-center gap-1">
                      {h.level === 0 && (
                        <button type="button" aria-label={t('sh.bg')} aria-expanded={bgOf === h.id} disabled={busy} onClick={() => setBgOf(bgOf === h.id ? null : h.id)}
                          style={sectionBg(h.bg, storeImageUrl)?.style} className="grid h-8 w-8 place-items-center rounded-lg border border-slate-300 text-sm cursor-pointer dark:border-slate-700">
                          {h.bg ? '' : '🎨'}
                        </button>
                      )}
                      {data.from_categories && <>
                      <button type="button" aria-label={t('sh.up')} disabled={busy || i === 0} onClick={() => run(() => rpc('move_store_section', { p_id: h.id, p_dir: -1 }))} className="grid h-8 w-8 place-items-center rounded-lg cursor-pointer hover:bg-slate-100 disabled:opacity-30 dark:hover:bg-slate-800">↑</button>
                      <button type="button" aria-label={t('sh.down')} disabled={busy || i === data.headings.length - 1} onClick={() => run(() => rpc('move_store_section', { p_id: h.id, p_dir: 1 }))} className="grid h-8 w-8 place-items-center rounded-lg cursor-pointer hover:bg-slate-100 disabled:opacity-30 dark:hover:bg-slate-800">↓</button>
                      </>}
                      {!data.from_categories && <>
                      <button type="button" aria-label={t('sh.up')} disabled={busy || i === 0} onClick={() => run(() => rpc('move_store_heading', { p_id: h.id, p_dir: -1 }))} className="grid h-8 w-8 place-items-center rounded-lg cursor-pointer hover:bg-slate-100 disabled:opacity-30 dark:hover:bg-slate-800">↑</button>
                      <button type="button" aria-label={t('sh.down')} disabled={busy || i === data.headings.length - 1} onClick={() => run(() => rpc('move_store_heading', { p_id: h.id, p_dir: 1 }))} className="grid h-8 w-8 place-items-center rounded-lg cursor-pointer hover:bg-slate-100 disabled:opacity-30 dark:hover:bg-slate-800">↓</button>
                      <button type="button" aria-label={t('sh.edit')} disabled={busy} onClick={() => setEdit({ id: h.id, text: h.text, level: h.level })} className="grid h-8 w-8 place-items-center rounded-lg cursor-pointer hover:bg-slate-100 dark:hover:bg-slate-800">✏️</button>
                      <button type="button" aria-label={t('sh.remove')} disabled={busy} onClick={() => run(() => rpc('remove_store_heading', { p_id: h.id }), t('sh.removed'))} className="grid h-8 w-8 place-items-center rounded-lg cursor-pointer hover:bg-slate-100 dark:hover:bg-slate-800">🗑️</button>
                      </>}
                    </div>
                  )}
                </>
              )}
              {bgOf === h.id && h.level === 0 && data.can && (
                <div className="basis-full">
                  <BgEditor value={h.bg ?? null} label={h.text} fileTag={`sec-${h.id}`} companyId={companyId} orgId={orgId} busy={busy}
                    onSave={(bg) => run(() => rpc('set_store_heading_bg', { p_id: h.id, p_bg: bg }), t('sh.bgSaved'))}
                    onError={() => flash(false, t('err.generic'))} />
                </div>
              )}
            </li>
          ))}
        </ul>
      )}
      {data.can && !data.from_categories && (
        <form onSubmit={add} className="flex flex-wrap items-center gap-2">
          <input maxLength={80} value={text} onChange={(e) => setText(e.target.value)} placeholder={t('sh.placeholder')} className={`${ui.input} min-w-0 flex-1 basis-48`} />
          {lv(0, level === 0, setLevel)}{lv(1, level === 1, setLevel)}{lv(2, level === 2, setLevel)}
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
  // Con categorías, la sección del producto se elige en Productos
  if (!data.headings.length || data.from_categories) return null;
  return (
    <select value={data.products[productId] ?? ''} disabled={!data.can}
      onChange={async (e) => {
        try { await rpc('set_product_heading', { p_product: productId, p_heading: e.target.value || null }); await onChanged(); }
        catch { flash(false, t('err.generic')); }
      }}
      aria-label={t('sh.under')} className={`${ui.input} mt-1 !py-1.5 text-xs`}>
      <option value="">{t('sh.noHeading')}</option>
      {data.headings.map((h) => <option key={h.id} value={h.id}>{h.level === 0 ? '→ ' : h.level === 2 ? '\u00a0\u00a0\u00a0· ' : '\u00a0\u00a0'}{h.text}</option>)}
    </select>
  );
}

/** Fondo de la tienda o de una sección de la carta: un color, dos colores mezclados o una foto que cubre la pantalla */
export function BgEditor({ value, label, fileTag, companyId, orgId, busy, onSave, onError }: {
  value: string | null; label: string; fileTag: string; companyId: string; orgId: string; busy: boolean;
  onSave: (bg: string | null) => Promise<unknown>; onError: () => void;
}) {
  const { t } = useT();
  const cur = value ?? '';
  const [mode, setMode] = useState<'color' | 'mix' | 'img'>(cur.startsWith('img:') ? 'img' : cur.includes(',') ? 'mix' : 'color');
  const [a, setA] = useState(/^#/.test(cur) ? cur.split(',')[0] : '#fde68a');
  const [b, setB] = useState(cur.includes(',') ? cur.split(',')[1] : '#f97316');
  const [up, setUp] = useState(false);
  const oldImg = cur.startsWith('img:') ? cur.slice(4) : null;
  const dropOld = async () => { if (oldImg) await supabase.storage.from('store-images').remove([oldImg]); };
  const save = async (bg: string | null) => { await onSave(bg); if (bg !== cur) await dropOld(); };
  const pickFile = async (file: File | undefined) => {
    if (!file || !orgId) return;
    setUp(true);
    try {
      // Comprimida para que ocupe poco: lado mayor 1280 px y ~250 KB como máximo
      const blob = await compressImage(file, 1280, 0.7);
      const path = `${orgId}/${companyId}/${fileTag}-${Date.now()}.${extFor(blob)}`;
      const { error } = await supabase.storage.from('store-images').upload(path, blob, { contentType: blob.type, cacheControl: '31536000', upsert: false });
      if (error) throw new Error(error.message);
      await save(`img:${path}`);
    } catch { onError(); } finally { setUp(false); }
  };
  const chip = (m: typeof mode, label: string) => (
    <button type="button" aria-pressed={mode === m} onClick={() => setMode(m)}
      className={`rounded-full border px-3 py-1.5 text-xs font-bold cursor-pointer ${mode === m ? 'border-blue-600 bg-blue-600 text-white' : 'border-slate-300 dark:border-slate-700'}`}>{label}</button>
  );
  const prev = sectionBg(mode === 'mix' ? `${a},${b}` : mode === 'color' ? a : cur.startsWith('img:') ? cur : null, storeImageUrl);
  return (
    <div className="space-y-3 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
      <div className="flex flex-wrap gap-2">
        {chip('color', t('sh.bgColor'))}{chip('mix', t('sh.bgMix'))}{chip('img', t('sh.bgImage'))}
        {cur && <button type="button" disabled={busy} onClick={() => save(null)} className="rounded-full border border-slate-300 px-3 py-1.5 text-xs font-bold cursor-pointer dark:border-slate-700"><IconClose className="inline-block h-4 w-4 align-[-3px]" /> {t('sh.bgNone')}</button>}
      </div>
      {mode === 'color' && (
        <div className="flex flex-wrap items-center gap-3">
          <div className="inline-grid gap-1" style={{ gridTemplateColumns: `repeat(${COLOR_GRID[0].length}, minmax(0, 1fr))` }}>
            {COLOR_GRID.flat().map((c) => (
              <button key={c} type="button" aria-label={c} aria-pressed={a === c} onClick={() => setA(c)} style={{ backgroundColor: c }}
                className={`h-6 w-6 rounded-md cursor-pointer ${a === c ? 'ring-2 ring-blue-600 ring-offset-1' : ''}`} />
            ))}
          </div>
          <input type="color" value={a} onChange={(e) => setA(e.target.value)} aria-label={t('sh.bgColor')} className="h-9 w-12 cursor-pointer rounded-lg border border-slate-300 dark:border-slate-700" />
        </div>
      )}
      {mode === 'mix' && (
        <div className="flex items-center gap-3">
          <input type="color" value={a} onChange={(e) => setA(e.target.value)} aria-label={`${t('sh.bgColor')} 1`} className="h-9 w-12 cursor-pointer rounded-lg border border-slate-300 dark:border-slate-700" />
          <span className="text-lg">+</span>
          <input type="color" value={b} onChange={(e) => setB(e.target.value)} aria-label={`${t('sh.bgColor')} 2`} className="h-9 w-12 cursor-pointer rounded-lg border border-slate-300 dark:border-slate-700" />
        </div>
      )}
      {mode === 'img' && (
        <label className={`${ui.btnGhost} inline-flex cursor-pointer`}>
          {up ? '…' : `🖼️ ${t('sh.bgPick')}`}
          <input type="file" accept="image/*" className="hidden" disabled={up || busy} onChange={(e) => { pickFile(e.target.files?.[0]); e.target.value = ''; }} />
        </label>
      )}
      {prev && (
        <div style={prev.style} className="grid h-16 place-items-center rounded-xl border border-slate-200 dark:border-slate-800">
          <span className={`text-sm font-extrabold ${prev.light ? 'text-white' : 'text-slate-900'}`}>{label}</span>
        </div>
      )}
      {mode !== 'img' && (
        <button type="button" disabled={busy} onClick={() => save(mode === 'mix' ? `${a},${b}` : a)} className={`${ui.btnPrimary} !py-2 text-sm`}>{t('sh.save')}</button>
      )}
    </div>
  );
}

type PickProduct = { id: string; name: string; price: number; in_store: boolean; photo: string | null; active: boolean; description: string | null };

/** Elegir desde una categoría (sección, título o subtítulo) qué productos van dentro de ella */
export function CategoryProducts({ heading, products, data, fmt, onChanged, flash, errText }: {
  heading: StoreHeading; products: PickProduct[]; data: HeadingsData; fmt: (n: number) => string;
  onChanged: () => Promise<void>; flash: (ok: boolean, text: string) => void; errText: (message: string) => string;
}) {
  const { t } = useT();
  const [open, setOpen] = useState(false);
  const [q, setQ] = useState('');
  const [busy, setBusy] = useState<string | null>(null);
  if (!data.can) return null;
  const nameOf = (id: string | undefined) => data.headings.find((h) => h.id === id)?.text;
  const list = products.filter((p) => p.active && (!q.trim() || p.name.toLowerCase().includes(q.trim().toLowerCase())))
    .sort((a, b) => Number(data.products[b.id] === heading.id) - Number(data.products[a.id] === heading.id) || a.name.localeCompare(b.name));
  const flip = async (p: PickProduct) => {
    const inHere = data.products[p.id] === heading.id;
    setBusy(p.id);
    try {
      // Al ponerlo en la categoría también queda en la tienda
      if (!inHere && !p.in_store) await rpc('set_product_store', { p_product: p.id, p_in_store: true, p_description: p.description });
      await rpc('set_product_heading', { p_product: p.id, p_heading: inHere ? null : heading.id });
      await onChanged();
    } catch (e) { flash(false, errText((e as Error).message)); } finally { setBusy(null); }
  };
  return (
    <>
      <button type="button" onClick={() => setOpen(true)} className="mt-2 rounded-full border border-dashed border-slate-400 px-3 py-1.5 text-xs font-bold cursor-pointer dark:border-slate-600">
        ➕ {t('sh.pickProducts')}
      </button>
      {open && (
        <Sheet label={heading.text} onClose={() => { setOpen(false); setQ(''); }}>
          <div className="space-y-3">
            <div>
              <h2 className="text-lg font-extrabold">{heading.text}</h2>
              <p className={`text-xs ${ui.muted}`}>{t('sh.pickHint')}</p>
            </div>
            <input type="search" value={q} onChange={(e) => setQ(e.target.value)} placeholder={t('prod.search')} className={ui.input} />
            <ul className="max-h-[60dvh] divide-y divide-slate-200 overflow-y-auto dark:divide-slate-800">
              {list.map((p) => {
                const here = data.products[p.id] === heading.id;
                const other = !here ? nameOf(data.products[p.id]) : undefined;
                return (
                  <li key={p.id}>
                    <label className="flex cursor-pointer items-center gap-3 py-2.5">
                      <input type="checkbox" checked={here} disabled={busy === p.id} onChange={() => flip(p)} className="h-5 w-5 shrink-0" />
                      <span className="min-w-0 flex-1">
                        <span className="block truncate text-sm font-semibold">{p.name}</span>
                        <span className={`block truncate text-xs ${ui.muted}`}>
                          {Number(p.price) > 0 ? fmt(Number(p.price)) : ''}{other ? `${Number(p.price) > 0 ? ' · ' : ''}${other}` : ''}{!p.photo ? ` · 📷 ${t('store.needsPhoto')}` : ''}
                        </span>
                      </span>
                    </label>
                  </li>
                );
              })}
              {list.length === 0 && <li className={`py-3 text-sm ${ui.muted}`}>{t('prod.empty')}</li>}
            </ul>
            <button type="button" onClick={() => { setOpen(false); setQ(''); }} className={`${ui.btnPrimary} w-full`}>{t('sh.done')}</button>
          </div>
        </Sheet>
      )}
    </>
  );
}
