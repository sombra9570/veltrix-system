'use client';
import { ui } from '../../../../site-header';
import { useT } from '../../../../i18n';
import { IconClose } from '../../../../icons';
import { storeThumbUrl } from '../../datos/image';
import type { PosCat, Product } from './tipos';

/** Fila de categorías para filtrar los productos (Todas, cada categoría y Otros) */
export function CategoryChips({ cats, total, count, selected, onSelect }: {
  cats: PosCat[]; total: number; count: (id: string) => number; selected: string; onSelect: (id: string) => void;
}) {
  const { t } = useT();
  const chips = [
    { id: '', name: t('pcat.all'), n: total },
    ...cats.map((c) => ({ id: c.id, name: c.name, n: count(c.id) })),
    ...(count('none') > 0 ? [{ id: 'none', name: t('pcat.others'), n: count('none') }] : []),
  ].filter((c) => c.id === '' || c.n > 0);
  return (
    <div className="flex flex-wrap gap-1.5" role="group" aria-label={t('pcat.title')}>
      {chips.map((c) => (
        <button key={c.id || 'all'} type="button" aria-pressed={selected === c.id} onClick={() => onSelect(c.id)}
          className={`shrink-0 whitespace-nowrap rounded-full px-3.5 py-2 text-sm font-bold cursor-pointer ${selected === c.id ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
          {c.name}
        </button>
      ))}
    </div>
  );
}

/** Cuadros de productos agrupados por categoría. Tocar agrega; − y el botón de quitar lo sacan. */
export function ProductGrid({ groups, compact, inCart, onAdd, onChange, onSubstitutes, fmt }: {
  groups: { id: string; name: string; items: Product[] }[];
  /** Cuadros más pequeños (venta rápida de comida) */
  compact: boolean;
  /** Unidades del producto en el pedido (la caja cuenta sus unidades) */
  inCart: (productId: string) => number;
  onAdd: (p: Product) => void;
  onChange: (productId: string, delta: number) => void;
  /** Farmacia: sin stock, buscar los que tienen el mismo principio activo */
  onSubstitutes: (ingredient: string) => void;
  fmt: (n: number) => string;
}) {
  const { t } = useT();
  return (
    <div className="space-y-4">
      {groups.map((g) => (
        <section key={g.id}>
          {g.name && <h2 className="mb-2 text-sm font-extrabold">{g.name}</h2>}
          <div className={compact ? 'grid grid-cols-3 gap-2 sm:grid-cols-4 lg:grid-cols-5 xl:grid-cols-6' : 'grid grid-cols-3 gap-2 sm:grid-cols-4 xl:grid-cols-5'}>
            {g.items.map((p) => {
              const out = p.stock !== null && Number(p.stock) - inCart(p.id) <= 0;
              const qty = inCart(p.id);
              return (
                <div key={p.id} className="relative">
                  <button
                    type="button"
                    disabled={out && qty === 0}
                    onClick={() => { if (!out) onAdd(p); }}
                    onContextMenu={(e) => { if (qty > 0) { e.preventDefault(); onChange(p.id, -1); } }}
                    className={`relative flex w-full flex-col justify-between overflow-hidden text-left transition cursor-pointer disabled:cursor-not-allowed disabled:opacity-50 ${ui.card} min-h-20 rounded-xl !p-2 ${
                      qty > 0 ? 'ring-2 ring-blue-500 pb-10' : 'hover:border-blue-400'
                    }${out && qty === 0 && p.ingredient ? ' pb-10' : ''}`}
                  >
                    {qty > 0 && (
                      <span className="absolute end-2 top-2 grid h-6 min-w-6 place-items-center rounded-full bg-blue-600 px-1.5 text-xs font-bold text-white">{qty}</span>
                    )}
                    {/* eslint-disable-next-line @next/next/no-img-element -- foto ya comprimida al subirla (AGENTS.md) */}
                    {p.photo && <img src={storeThumbUrl(p.photo) ?? ''} alt="" loading="lazy" className="-mx-2 -mt-2 mb-1.5 aspect-[4/3] w-[calc(100%+1rem)] max-w-none object-cover" />}
                    <span className="line-clamp-2 pe-5 text-xs font-semibold leading-tight">
                      {(p.rx || p.controlled) && <b className={p.controlled ? 'text-red-600 dark:text-red-400' : 'text-blue-700 dark:text-blue-300'} title={p.controlled ? t('prod.controlled') : t('prod.rx')}>℞ </b>}
                      {p.name}
                    </span>
                    {p.ingredient && <span className={`line-clamp-1 text-[11px] ${ui.muted}`}>{p.ingredient}{p.lab ? ` · ${p.lab}` : ''}</span>}
                    <span>
                      <span className="block text-sm font-extrabold">{fmt(p.price)}</span>
                      {(!compact || out) && <span className={`block text-[11px] ${ui.muted}`}>
                        {p.type === 'service'
                          ? t('pos.service')
                          : p.stock === null
                            ? p.sku
                            : out
                              ? t('pos.out')
                              : t('pos.stock', { n: Number(p.stock) - qty })}
                      </span>}
                    </span>
                  </button>
                  {out && qty === 0 && p.ingredient && (
                    <button type="button" onClick={() => onSubstitutes(p.ingredient ?? '')}
                      className="absolute inset-x-2 bottom-2 z-10 rounded-lg border border-blue-400 bg-white px-1 py-1 text-[11px] font-bold text-blue-700 cursor-pointer dark:bg-slate-800 dark:text-blue-300">
                      ⇄ {t('pos.substitutes')}
                    </button>
                  )}
                  {qty > 0 && (
                    <>
                      {/* Quitar del todo */}
                      <button type="button" onClick={() => onChange(p.id, -qty)} aria-label={t('pos.removeItem')}
                        className="absolute start-1.5 top-1.5 z-10 grid h-6 w-6 place-items-center rounded-full bg-slate-200 text-xs font-bold text-slate-700 cursor-pointer hover:bg-red-100 hover:text-red-700 dark:bg-slate-700 dark:text-slate-200"><IconClose /></button>
                      {/* − a la izquierda (quita uno), + a la derecha (agrega uno) */}
                      <div className="absolute inset-x-2 bottom-2 z-10 flex items-center justify-between gap-1">
                        <button type="button" onClick={() => onChange(p.id, -1)} aria-label="−"
                          className={`h-7 text-base flex-1 rounded-lg border border-slate-300 bg-white font-bold text-slate-700 cursor-pointer hover:bg-red-50 dark:border-slate-600 dark:bg-slate-800 dark:text-slate-200`}>−</button>
                        <span className={`w-5 text-xs text-center font-extrabold tabular-nums`}>{qty}</span>
                        <button type="button" disabled={out} onClick={() => onAdd(p)} aria-label="+"
                          className={`h-7 text-base flex-1 rounded-lg bg-blue-600 font-bold text-white cursor-pointer hover:bg-blue-700 disabled:opacity-40`}>+</button>
                      </div>
                    </>
                  )}
                </div>
              );
            })}
          </div>
        </section>
      ))}
    </div>
  );
}
