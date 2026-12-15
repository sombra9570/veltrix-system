'use client';
// Taller: catálogo de trabajos. Un trabajo frecuente (cambio de aceite, cambio de pantalla…) armado una vez con sus repuestos,
// su mano de obra y su tiempo estándar; puede ser para todas las marcas, para una marca o para un modelo.
// En la orden se agrega con un toque y solo aparecen los que sirven para ese equipo (la base decide: wo_packages_for).
// Los arma quien tiene el permiso.
import { useCallback, useEffect, useMemo, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { parseAmount } from '../../_nucleo/datos/format';
import { useLoadOnOpen } from '../../_nucleo/datos/sync';
import { Loading } from '../../_nucleo/interfaz/fit';
import { IconClose } from '../../../icons';
import { woError } from './tipos';
import { useCatalog, goodsOf } from './catalogo';
import type { PerfilTaller } from './perfil';

type Package = {
  id: string; name: string; brand: string | null; model: string | null; labor_desc: string | null; labor_price: number; std_hours: number | null; total: number;
  items: { product_id: string; name: string; qty: number; price: number }[];
};

/** Para quién es el trabajo: "Samsung · Galaxy A52", "Samsung" o "Todas las marcas" */
function forWhom(p: Pick<Package, 'brand' | 'model'>, all: string) {
  return [p.brand, p.model].filter(Boolean).join(' · ') || all;
}

/** En la orden: agregar un trabajo del catálogo (solo los que sirven para el equipo, primero los de su modelo) */
export function PackagePicker({ woId, assetKey, perfil, busy, fmt, onPick }: {
  woId: string; assetKey: string; perfil: PerfilTaller; busy: boolean; fmt: (n: number) => string; onPick: (id: string) => void;
}) {
  const { t } = useT();
  const [list, setList] = useState<Package[]>([]);
  const [pick, setPick] = useState('');
  // Se vuelve a pedir si cambia la orden o la marca y el modelo de su equipo
  useEffect(() => { rpc<Package[]>('wo_packages_for', { p_wo: woId }).then((r) => setList(r ?? [])).catch(() => setList([])); }, [woId, assetKey]);
  if (list.length === 0) return null;
  return (
    <div className="flex gap-2">
      <select value={pick} onChange={(e) => setPick(e.target.value)} className={`${ui.input} min-w-0 flex-1`}>
        <option value="">{perfil.catalogo.icono} {t(perfil.catalogo.agregar)}</option>
        {list.map((p) => (
          <option key={p.id} value={p.id}>
            {[p.name, p.brand && forWhom(p, ''), fmt(p.total), p.std_hours ? `${Number(p.std_hours)} h` : ''].filter(Boolean).join(' · ')}
          </option>
        ))}
      </select>
      <button type="button" disabled={!pick || busy} onClick={() => { onPick(pick); setPick(''); }} className={`${ui.btnGhost} !px-3`}>+</button>
    </div>
  );
}

type Form = { id: string | null; name: string; brand: string; model: string; labor_desc: string; labor_price: string; std_hours: string; items: { product_id: string; qty: string }[] };
const EMPTY: Form = { id: null, name: '', brand: '', model: '', labor_desc: '', labor_price: '', std_hours: '', items: [] };

/** Pestaña del catálogo: crear, cambiar, buscar y quitar trabajos */
export function WorkshopPackages({ branchId, perfil, fmt, flash }: { branchId: string; perfil: PerfilTaller; fmt: (n: number) => string; flash: (ok: boolean, text: string) => void }) {
  const { t } = useT();
  const [list, setList] = useState<Package[] | null>(null);
  const [f, setF] = useState<Form | null>(null);
  const [q, setQ] = useState('');
  const goods = goodsOf(useCatalog(branchId, f !== null));
  const [busy, setBusy] = useState(false);
  const load = useCallback(async () => {
    try { setList(await rpc<Package[]>('wo_packages', { p_branch: branchId })); }
    catch (e) { flash(false, woError((e as Error).message, t)); }
  }, [branchId, flash, t]);
  useLoadOnOpen(load);

  // Marcas y modelos ya usados: se sugieren al escribir para que el catálogo no tenga la misma marca escrita de dos formas
  const brands = useMemo(() => [...new Set((list ?? []).map((p) => p.brand).filter(Boolean) as string[])].sort(), [list]);
  const models = useMemo(() => [...new Set((list ?? []).filter((p) => f && p.brand && p.brand.toLowerCase() === f.brand.trim().toLowerCase())
    .map((p) => p.model).filter(Boolean) as string[])].sort(), [list, f]);
  const shown = useMemo(() => {
    const words = q.trim().toLowerCase().split(/\s+/).filter(Boolean);
    if (!list || words.length === 0) return list;
    return list.filter((p) => { const text = [p.name, p.brand, p.model, p.labor_desc].join(' ').toLowerCase(); return words.every((w) => text.includes(w)); });
  }, [list, q]);

  const save = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!f) return;
    setBusy(true);
    try {
      await rpc('wo_package_save', {
        p_id: f.id, p_branch: branchId, p_name: f.name, p_brand: f.brand, p_model: f.brand.trim() ? f.model : '',
        p_labor_desc: f.labor_desc, p_labor_price: parseAmount(f.labor_price) || 0,
        p_std_hours: f.std_hours.trim() === '' ? null : parseAmount(f.std_hours),
        p_items: f.items.filter((i) => i.product_id).map((i) => ({ product_id: i.product_id, qty: parseAmount(i.qty) || 1 })),
      });
      setF(null); flash(true, t('shop.saved')); await load();
    } catch (err) { flash(false, woError((err as Error).message, t)); } finally { setBusy(false); }
  };
  const remove = async (id: string) => {
    try { await rpc('wo_package_remove', { p_id: id, p_branch: branchId }); await load(); }
    catch (e) { flash(false, woError((e as Error).message, t)); }
  };

  return (
    <div className="space-y-4">
      {f ? (
        <Card>
          <form onSubmit={save} className="grid gap-2 sm:grid-cols-2">
            <input required value={f.name} onChange={(e) => setF({ ...f, name: e.target.value })} maxLength={120} placeholder={t(perfil.catalogo.nombre)} className={`${ui.input} sm:col-span-2`} />
            <input value={f.brand} onChange={(e) => setF({ ...f, brand: e.target.value })} maxLength={60} list="wo-pk-brands" placeholder={t('shop.pk.brandAll')} aria-label={t('shop.brand')} className={ui.input} />
            <input value={f.model} onChange={(e) => setF({ ...f, model: e.target.value })} maxLength={80} list="wo-pk-models" disabled={!f.brand.trim()} placeholder={t('shop.pk.modelAll')} aria-label={t('shop.model')} className={ui.input} />
            <datalist id="wo-pk-brands">{brands.map((b) => <option key={b} value={b} />)}</datalist>
            <datalist id="wo-pk-models">{models.map((m) => <option key={m} value={m} />)}</datalist>
            <input value={f.labor_desc} onChange={(e) => setF({ ...f, labor_desc: e.target.value })} maxLength={200} placeholder={`🛠️ ${t('shop.labor')}`} className={`${ui.input} sm:col-span-2`} />
            <input inputMode="decimal" value={f.labor_price} onChange={(e) => setF({ ...f, labor_price: e.target.value })} placeholder={t('shop.pk.laborPrice')} className={ui.input} />
            <input inputMode="decimal" value={f.std_hours} onChange={(e) => setF({ ...f, std_hours: e.target.value })} placeholder={t('shop.pk.hours')} className={ui.input} />
            <p className={`${ui.label} pt-2 sm:col-span-2`}>🔩 {t('shop.r.parts')}</p>
            {f.items.map((it, i) => (
              <div key={i} className="flex gap-2 sm:col-span-2">
                <select value={it.product_id} onChange={(e) => setF({ ...f, items: f.items.map((x, j) => (j === i ? { ...x, product_id: e.target.value } : x)) })} className={`${ui.input} min-w-0 flex-1`}>
                  <option value="">{t('shop.pr.product')}</option>
                  {goods.map((g) => <option key={g.id} value={g.id}>{g.name} · {fmt(g.price)}</option>)}
                </select>
                <input inputMode="decimal" value={it.qty} onChange={(e) => setF({ ...f, items: f.items.map((x, j) => (j === i ? { ...x, qty: e.target.value } : x)) })} aria-label={t('shop.qty')} className={`${ui.input} !w-16`} />
                <button type="button" onClick={() => setF({ ...f, items: f.items.filter((_, j) => j !== i) })} aria-label={t('shop.removeLine')} className={`px-1 ${ui.muted} cursor-pointer`}><IconClose /></button>
              </div>
            ))}
            <button type="button" onClick={() => setF({ ...f, items: [...f.items, { product_id: '', qty: '1' }] })} className={`${ui.btnGhost} text-xs sm:col-span-2`}>+ {t('shop.addPart')}</button>
            <div className="grid grid-cols-2 gap-2 pt-2 sm:col-span-2">
              <button type="button" onClick={() => setF(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
              <button type="submit" disabled={busy} className={ui.btnPrimary}>{busy ? t('common.wait') : t('prod.save')}</button>
            </div>
          </form>
        </Card>
      ) : <button type="button" onClick={() => setF(EMPTY)} className={`${ui.btnPrimary} w-full`}>+ {t(perfil.catalogo.nuevo)}</button>}

      {list && list.length > 0 && (
        <input type="search" value={q} onChange={(e) => setQ(e.target.value)} placeholder={t('prod.search')} aria-label={t('prod.search')} className={`${ui.input} w-full`} />
      )}

      {shown === null ? <Loading /> : list && list.length === 0 ? <Card><p className={`text-sm ${ui.muted}`}>{t(perfil.catalogo.vacio)}</p></Card> : (
        <ul className="space-y-2">
          {shown.map((p) => (
            <li key={p.id}>
              <Card className="space-y-1 !p-4">
                <div className="flex items-baseline justify-between gap-2">
                  <p className="min-w-0 truncate font-bold">{perfil.catalogo.icono} {p.name}</p>
                  <span className="shrink-0 font-extrabold">{fmt(p.total)}</span>
                </div>
                <p className="text-xs font-semibold">{forWhom(p, t('shop.pk.allBrands'))}</p>
                <p className={`text-xs ${ui.muted}`}>
                  {[...p.items.map((i) => `${Number(i.qty)} × ${i.name}`), p.labor_desc && `🛠️ ${p.labor_desc} ${fmt(p.labor_price)}`, p.std_hours && `⏱️ ${Number(p.std_hours)} h`].filter(Boolean).join(' · ')}
                </p>
                <div className="flex gap-3 pt-1 text-xs font-semibold">
                  <button type="button" onClick={() => setF({ id: p.id, name: p.name, brand: p.brand ?? '', model: p.model ?? '', labor_desc: p.labor_desc ?? '', labor_price: String(Number(p.labor_price)),
                    std_hours: p.std_hours != null ? String(Number(p.std_hours)) : '', items: p.items.map((i) => ({ product_id: i.product_id, qty: String(Number(i.qty)) })) })}
                    className="text-blue-700 cursor-pointer dark:text-blue-300">✏️ {t('prod.edit')}</button>
                  <button type="button" onClick={() => remove(p.id)} className="text-red-600 cursor-pointer dark:text-red-400">{t('shop.pk.remove')}</button>
                </div>
              </Card>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
