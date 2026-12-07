'use client';
import { useEffect, useMemo, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { Sheet } from '../../_nucleo/interfaz/sheet';
import { parseAmount } from '../../_nucleo/datos/format';

type Ing = { id: string; name: string; unit: string; cost: number };
type Row = { ingredient_id: string; qty: string };

/** Receta de un plato: qué insumos lleva y cuánto de cada uno. Al venderse los descuenta del inventario. */
export function RecipeEditor({ product, ingredients, fmt, onClose, onSaved }: {
  product: { id: string; name: string; price: number };
  ingredients: Ing[]; fmt: (n: number) => string;
  onClose: () => void; onSaved: () => void;
}) {
  const { t } = useT();
  const [rows, setRows] = useState<Row[] | null>(null);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');
  const byId = useMemo(() => new Map(ingredients.map((i) => [i.id, i])), [ingredients]);

  useEffect(() => {
    rpc<{ items: { ingredient_id: string; qty: number }[] }>('product_recipe', { p_product: product.id })
      .then((r) => setRows((r?.items ?? []).map((x) => ({ ingredient_id: x.ingredient_id, qty: String(Number(x.qty)) }))))
      .catch(() => setRows([]));
  }, [product.id]);

  const cost = (rows ?? []).reduce((s, r) => {
    const q = parseAmount(r.qty || '0');
    return s + (Number.isNaN(q) ? 0 : q * Number(byId.get(r.ingredient_id)?.cost ?? 0));
  }, 0);
  const margin = Number(product.price) > 0 ? Math.round(((Number(product.price) - cost) / Number(product.price)) * 100) : null;
  const used = new Set((rows ?? []).map((r) => r.ingredient_id));

  const save = async () => {
    if (!rows) return;
    const items = rows.filter((r) => r.ingredient_id).map((r) => ({ ingredient_id: r.ingredient_id, qty: parseAmount(r.qty || '0') }));
    if (items.some((x) => Number.isNaN(x.qty) || x.qty <= 0)) return setErr(t('rec.e.qty'));
    setBusy(true); setErr('');
    try { await rpc('save_product_recipe', { p_product: product.id, p_items: items }); onSaved(); }
    catch { setErr(t('err.generic')); }
    finally { setBusy(false); }
  };

  return (
    <Sheet onClose={onClose} label={t('pos.close')}>
      <h2 className="text-lg font-extrabold">🧾 {t('rec.title', { name: product.name })}</h2>
      <p className={`text-sm ${ui.muted}`}>{t('rec.hint')}</p>
      {ingredients.length === 0 ? (
        <p className="mt-4 rounded-xl border border-amber-300 bg-amber-50 p-3 text-sm font-semibold text-amber-800 dark:border-amber-500/30 dark:bg-amber-500/10 dark:text-amber-300">{t('rec.noIngredients')}</p>
      ) : rows === null ? (
        <div className="mt-4 h-24 animate-pulse rounded-xl bg-slate-100 dark:bg-slate-800" />
      ) : (
        <div className="mt-4 space-y-2">
          {rows.map((r, k) => {
            const ing = byId.get(r.ingredient_id);
            const q = parseAmount(r.qty || '0');
            return (
              <div key={k} className="grid grid-cols-[1fr_5.5rem_2rem] items-center gap-2">
                <select value={r.ingredient_id} onChange={(e) => setRows(rows.map((x, j) => (j === k ? { ...x, ingredient_id: e.target.value } : x)))} className={ui.input} aria-label={t('rec.ingredient')}>
                  <option value="">{t('rec.pick')}</option>
                  {ingredients.filter((i) => i.id === r.ingredient_id || !used.has(i.id)).map((i) => <option key={i.id} value={i.id}>{i.name}</option>)}
                </select>
                <div className="relative">
                  <input inputMode="decimal" value={r.qty} placeholder="0" onChange={(e) => setRows(rows.map((x, j) => (j === k ? { ...x, qty: e.target.value } : x)))}
                    className={`${ui.input} pe-9 text-right`} aria-label={t('rec.qty')} />
                  <span className={`pointer-events-none absolute end-2 top-1/2 -translate-y-1/2 text-xs ${ui.muted}`}>{ing?.unit ?? ''}</span>
                </div>
                <button type="button" aria-label={t('rest.remove')} onClick={() => setRows(rows.filter((_, j) => j !== k))}
                  className={`h-9 rounded-lg text-lg font-bold cursor-pointer ${ui.muted} hover:text-red-600`}>×</button>
                {ing && !Number.isNaN(q) && q > 0 && Number(ing.cost) > 0 && (
                  <p className={`col-span-3 -mt-1 text-end text-xs ${ui.muted}`}>{fmt(q * Number(ing.cost))}</p>
                )}
              </div>
            );
          })}
          <button type="button" onClick={() => setRows([...rows, { ingredient_id: '', qty: '' }])} className={`${ui.btnGhost} w-full !py-2 text-sm`}>+ {t('rec.add')}</button>

          <div className="grid grid-cols-3 gap-2 pt-2 text-center">
            <div className="rounded-xl bg-slate-50 p-2 dark:bg-slate-800/50">
              <p className={`text-[11px] font-semibold uppercase ${ui.muted}`}>{t('rec.cost')}</p>
              <p className="font-extrabold text-blue-700 dark:text-blue-300">{cost > 0 ? fmt(cost) : '—'}</p>
            </div>
            <div className="rounded-xl bg-slate-50 p-2 dark:bg-slate-800/50">
              <p className={`text-[11px] font-semibold uppercase ${ui.muted}`}>{t('rec.price')}</p>
              <p className="font-extrabold">{fmt(Number(product.price))}</p>
            </div>
            <div className="rounded-xl bg-slate-50 p-2 dark:bg-slate-800/50">
              <p className={`text-[11px] font-semibold uppercase ${ui.muted}`}>{t('rec.margin')}</p>
              <p className={`font-extrabold ${margin !== null && margin < 0 ? 'text-red-600 dark:text-red-400' : 'text-emerald-600 dark:text-emerald-400'}`}>{cost > 0 && margin !== null ? `${margin}%` : '—'}</p>
            </div>
          </div>
          {cost === 0 && rows.length > 0 && <p className={`text-xs ${ui.muted}`}>{t('rec.noCost')}</p>}
          {err && <p className="text-sm font-semibold text-red-600 dark:text-red-400">{err}</p>}
          <div className="grid grid-cols-2 gap-2 pt-2">
            <button type="button" onClick={onClose} className={ui.btnGhost}>{t('prod.cancel')}</button>
            <button type="button" disabled={busy} onClick={save} className={ui.btnPrimary}>{t('prod.save')}</button>
          </div>
        </div>
      )}
    </Sheet>
  );
}
