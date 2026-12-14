'use client';
// Taller: paquetes de servicio. Un trabajo frecuente (cambio de aceite, afinado…) armado una vez con sus repuestos,
// su mano de obra y su tiempo estándar; en la orden se agrega con un toque. Los arma quien tiene el permiso.
import { useCallback, useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { parseAmount } from '../../_nucleo/datos/format';
import { useLoadOnOpen } from '../../_nucleo/datos/sync';
import { Loading } from '../../_nucleo/interfaz/fit';
import { IconClose } from '../../../icons';
import { woError, type CatalogItem } from './tipos';

type Package = {
  id: string; name: string; labor_desc: string | null; labor_price: number; std_hours: number | null; total: number;
  items: { product_id: string; name: string; qty: number; price: number }[];
};

/** En la orden: agregar un paquete completo */
export function PackagePicker({ branchId, busy, fmt, onPick }: { branchId: string; busy: boolean; fmt: (n: number) => string; onPick: (id: string) => void }) {
  const { t } = useT();
  const [list, setList] = useState<Package[]>([]);
  const [pick, setPick] = useState('');
  useEffect(() => { rpc<Package[]>('wo_packages', { p_branch: branchId }).then((r) => setList(r ?? [])).catch(() => setList([])); }, [branchId]);
  if (list.length === 0) return null;
  return (
    <div className="flex gap-2">
      <select value={pick} onChange={(e) => setPick(e.target.value)} className={`${ui.input} min-w-0 flex-1`}>
        <option value="">🧰 {t('shop.pk.add')}</option>
        {list.map((p) => <option key={p.id} value={p.id}>{p.name} · {fmt(p.total)}{p.std_hours ? ` · ${Number(p.std_hours)} h` : ''}</option>)}
      </select>
      <button type="button" disabled={!pick || busy} onClick={() => { onPick(pick); setPick(''); }} className={`${ui.btnGhost} !px-3`}>+</button>
    </div>
  );
}

type Form = { id: string | null; name: string; labor_desc: string; labor_price: string; std_hours: string; items: { product_id: string; qty: string }[] };
const EMPTY: Form = { id: null, name: '', labor_desc: '', labor_price: '', std_hours: '', items: [] };

/** Pestaña Paquetes: crear, cambiar y quitar paquetes de servicio */
export function WorkshopPackages({ branchId, fmt, flash }: { branchId: string; fmt: (n: number) => string; flash: (ok: boolean, text: string) => void }) {
  const { t } = useT();
  const [list, setList] = useState<Package[] | null>(null);
  const [goods, setGoods] = useState<CatalogItem[]>([]);
  const [f, setF] = useState<Form | null>(null);
  const [busy, setBusy] = useState(false);
  const load = useCallback(async () => {
    try { setList(await rpc<Package[]>('wo_packages', { p_branch: branchId })); }
    catch (e) { flash(false, woError((e as Error).message, t)); }
  }, [branchId, flash, t]);
  useLoadOnOpen(load);
  useEffect(() => {
    if (!f) return;
    rpc<CatalogItem[]>('pos_catalog', { p_branch: branchId }).then((c) => setGoods((c ?? []).filter((x) => x.type === 'good'))).catch(() => setGoods([]));
  }, [branchId, f]);

  const save = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!f) return;
    setBusy(true);
    try {
      await rpc('wo_package_save', {
        p_id: f.id, p_branch: branchId, p_name: f.name, p_labor_desc: f.labor_desc, p_labor_price: parseAmount(f.labor_price) || 0,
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
            <input required value={f.name} onChange={(e) => setF({ ...f, name: e.target.value })} maxLength={120} placeholder={t('shop.pk.name')} className={`${ui.input} sm:col-span-2`} />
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
      ) : <button type="button" onClick={() => setF(EMPTY)} className={`${ui.btnPrimary} w-full`}>+ {t('shop.pk.new')}</button>}

      {list === null ? <Loading /> : list.length === 0 ? <Card><p className={`text-sm ${ui.muted}`}>{t('shop.pk.empty')}</p></Card> : (
        <ul className="space-y-2">
          {list.map((p) => (
            <li key={p.id}>
              <Card className="space-y-1 !p-4">
                <div className="flex items-baseline justify-between gap-2">
                  <p className="min-w-0 truncate font-bold">🧰 {p.name}</p>
                  <span className="shrink-0 font-extrabold">{fmt(p.total)}</span>
                </div>
                <p className={`text-xs ${ui.muted}`}>
                  {[...p.items.map((i) => `${Number(i.qty)} × ${i.name}`), p.labor_desc && `🛠️ ${p.labor_desc} ${fmt(p.labor_price)}`, p.std_hours && `⏱️ ${Number(p.std_hours)} h`].filter(Boolean).join(' · ')}
                </p>
                <div className="flex gap-3 pt-1 text-xs font-semibold">
                  <button type="button" onClick={() => setF({ id: p.id, name: p.name, labor_desc: p.labor_desc ?? '', labor_price: String(Number(p.labor_price)),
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
