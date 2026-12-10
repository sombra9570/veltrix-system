'use client';
import { useCallback, useMemo, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { Sheet } from '../../_nucleo/interfaz/sheet';
import { parseAmount } from '../../_nucleo/datos/format';
import { useNotice } from '../../_nucleo/datos/notice';
import { NoticeBox } from '../../_nucleo/interfaz/aviso';
import { matchError, type ErrorRule, type Translate } from '../../_nucleo/datos/errores';
import { useLoadOnOpen } from '../../../../lib/hooks';
import { IconCheck, EN_LINEA } from '../../../icons';

/** Grupo de opciones de un producto (Término, Tamaño, Extras…) */
export type ModOption = { id: string; name: string; price: number };
export type Mod = { id: string; name: string; min: number; max: number; options: ModOption[] };
/** Lo que se eligió para un ítem */
export type Picked = { ids: string[]; label: string; delta: number };

/** Firma para juntar renglones iguales (mismo producto y mismas opciones) */
export const pickedKey = (p?: Picked | null) => (p?.ids.length ? [...p.ids].sort().join(',') : '');

/** Error del servidor sobre opciones, en palabras */
/** Errores de las opciones del plato (obligatorias, inválidas, mal configuradas) */
export const MODS_ERRORS: ErrorRule[] = [
  { match: /OPTIONS_REQUIRED:(.+)/, key: 'mods.e.required', vars: (m) => ({ name: m[1].trim() }) },
  { match: /OPTIONS_INVALID:(.+)/, key: 'mods.e.invalid', vars: (m) => ({ name: m[1].trim() }) },
  { match: 'MODS_NAME', key: 'mods.e.name' },
  { match: 'MODS_OPTIONS', key: 'mods.e.options' },
  { match: 'MODS_RANGE', key: 'mods.e.range' },
];
/** Mensaje de un error de opciones, o null si el error es de otro tipo */
export const modsError = (msg: string, t: Translate): string | null => matchError(msg, t, MODS_ERRORS);

/* ---------- Elegir opciones al pedir ---------- */
export function ModsPicker({ name, price, mods, fmt, onPick, onClose }: {
  name: string; price: number; mods: Mod[]; fmt: (n: number) => string;
  onPick: (p: Picked) => void; onClose: () => void;
}) {
  const { t } = useT();
  const [sel, setSel] = useState<Record<string, string[]>>({});
  const toggle = (g: Mod, id: string) => setSel((s) => {
    const cur = s[g.id] ?? [];
    if (cur.includes(id)) return { ...s, [g.id]: cur.filter((x) => x !== id) };
    if (g.max === 1) return { ...s, [g.id]: [id] };
    if (g.max > 0 && cur.length >= g.max) return s;
    return { ...s, [g.id]: [...cur, id] };
  });
  const ok = mods.every((g) => (sel[g.id]?.length ?? 0) >= g.min);
  const chosen = mods.flatMap((g) => g.options.filter((o) => sel[g.id]?.includes(o.id)));
  const delta = chosen.reduce((s, o) => s + Number(o.price), 0);
  const done = () => onPick({ ids: chosen.map((o) => o.id), label: chosen.map((o) => o.name).join(', '), delta });

  return (
    <Sheet onClose={onClose} label={t('pos.close')}>
      <h2 className="text-lg font-extrabold">{name}</h2>
      <p className={`text-sm ${ui.muted}`}>{t('mods.pick')}</p>
      <div className="mt-3 space-y-4">
        {mods.map((g) => (
          <div key={g.id}>
            <div className="flex items-baseline justify-between gap-2">
              <h3 className="font-bold">{g.name}</h3>
              <span className={`shrink-0 text-xs font-semibold ${g.min > 0 ? 'text-blue-600 dark:text-blue-400' : ui.muted}`}>
                {g.min > 0 ? t('mods.required') : g.max > 1 ? t('mods.upTo', { n: g.max }) : t('mods.optional')}
              </span>
            </div>
            <div className="mt-2 grid grid-cols-2 gap-2">
              {g.options.map((o) => {
                const on = !!sel[g.id]?.includes(o.id);
                return (
                  <button key={o.id} type="button" aria-pressed={on} onClick={() => toggle(g, o.id)}
                    className={`rounded-xl border px-3 py-2.5 text-left text-sm font-semibold cursor-pointer transition ${on ? 'border-blue-600 bg-blue-600 text-white' : 'border-slate-300 hover:border-blue-400 dark:border-slate-700'}`}>
                    <span className="block">{on ? <><IconCheck className={EN_LINEA} /> </> : ''}{o.name}</span>
                    {Number(o.price) > 0 && <span className={`text-xs ${on ? 'text-blue-100' : ui.muted}`}>+ {fmt(Number(o.price))}</span>}
                  </button>
                );
              })}
            </div>
          </div>
        ))}
      </div>
      {/* El botón queda siempre a la vista aunque haya muchas opciones */}
      <div className="sticky -bottom-5 -mx-5 mt-4 bg-white px-5 pb-5 pt-3 dark:bg-slate-900">
        <button type="button" disabled={!ok} onClick={done} className={`${ui.btnPrimary} w-full py-3`}>
          {t('mods.add', { amount: fmt(Number(price) + delta) })}
        </button>
      </div>
    </Sheet>
  );
}

/* ---------- Administrar los grupos de opciones (Productos) ---------- */
type AdminGroup = Mod & { products: string[] };
type Kind = 'oneReq' | 'oneOpt' | 'many';
type Draft = { id: string | null; name: string; kind: Kind; max: string; options: { id?: string; name: string; price: string }[]; products: string[] };

const kindOf = (g: Mod): Kind => (g.max === 1 ? (g.min > 0 ? 'oneReq' : 'oneOpt') : 'many');
const blank: Draft = { id: null, name: '', kind: 'oneReq', max: '', options: [{ name: '', price: '' }, { name: '', price: '' }], products: [] };

export function ModsManager({ companyId, products, currency, onClose }: {
  companyId: string; products: { id: string; name: string }[]; currency: string; onClose: () => void;
}) {
  const { t } = useT();
  const [groups, setGroups] = useState<AdminGroup[] | null>(null);
  const [draft, setDraft] = useState<Draft | null>(null);
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useNotice();
  const [delAsk, setDelAsk] = useState(false);
  const [pq, setPq] = useState('');

  const load = useCallback(async () => {
    try { setGroups(await rpc<AdminGroup[]>('modifier_groups_admin', { p_company: companyId }) ?? []); }
    catch (e) { setGroups([]); setMsg({ ok: false, text: modsError((e as Error).message, t) ?? t('err.generic') }); }
  }, [companyId, t, setMsg]);
  useLoadOnOpen(load);

  const prodName = useMemo(() => new Map(products.map((p) => [p.id, p.name])), [products]);
  const shownProducts = useMemo(() => {
    const s = pq.trim().toLowerCase();
    return s ? products.filter((p) => p.name.toLowerCase().includes(s)) : products;
  }, [products, pq]);

  const edit = (g: AdminGroup) => {
    setDelAsk(false); setMsg(null);
    setDraft({ id: g.id, name: g.name, kind: kindOf(g), max: g.max > 1 ? String(g.max) : '',
      options: g.options.map((o) => ({ id: o.id, name: o.name, price: Number(o.price) ? String(o.price) : '' })), products: g.products });
  };

  const save = async () => {
    if (!draft) return;
    const options = draft.options.filter((o) => o.name.trim()).map((o) => ({ id: o.id, name: o.name.trim(), price: parseAmount(o.price || '0') || 0 }));
    const min = draft.kind === 'oneReq' ? 1 : 0;
    const max = draft.kind === 'many' ? Math.max(0, parseInt(draft.max || '0', 10) || 0) : 1;
    setBusy(true); setMsg(null);
    try {
      await rpc('save_modifier_group', { p_company: companyId, p_id: draft.id, p_name: draft.name, p_min: min, p_max: max, p_options: options, p_products: draft.products });
      setDraft(null);
      setMsg({ ok: true, text: t('mods.saved') });
      await load();
    } catch (e) { setMsg({ ok: false, text: modsError((e as Error).message, t) ?? t('err.generic') }); }
    finally { setBusy(false); }
  };

  const remove = async () => {
    if (!draft?.id) return;
    setBusy(true);
    try { await rpc('delete_modifier_group', { p_id: draft.id }); setDraft(null); setDelAsk(false); await load(); }
    catch (e) { setMsg({ ok: false, text: modsError((e as Error).message, t) ?? t('err.generic') }); }
    finally { setBusy(false); }
  };

  return (
    <Sheet onClose={onClose} label={t('pos.close')}>
      <h2 className="text-lg font-extrabold">🧩 {t('mods.title')}</h2>
      <p className={`text-sm ${ui.muted}`}>{t('mods.hint')}</p>
      <NoticeBox msg={msg} className="mt-3" />

      {!draft ? (
        <div className="mt-4 space-y-2">
          {groups === null ? <div className="h-24 animate-pulse rounded-xl bg-slate-100 dark:bg-slate-800" /> : groups.length === 0 ? (
            <p className={`text-sm ${ui.muted}`}>{t('mods.empty')}</p>
          ) : groups.map((g) => (
            <button key={g.id} type="button" onClick={() => edit(g)}
              className="block w-full rounded-xl border border-slate-200 p-3 text-left cursor-pointer hover:border-blue-400 dark:border-slate-700">
              <span className="flex items-baseline justify-between gap-2">
                <span className="font-bold text-blue-700 dark:text-blue-300">{g.name}</span>
                <span className={`shrink-0 text-xs ${ui.muted}`}>{t(`mods.kind.${kindOf(g)}` as DictKey)}</span>
              </span>
              <span className={`block truncate text-sm ${ui.muted}`}>{g.options.map((o) => o.name).join(' · ')}</span>
              <span className={`block truncate text-xs ${ui.muted}`}>{g.products.length ? g.products.map((id) => prodName.get(id) ?? '').filter(Boolean).join(', ') : t('mods.noProducts')}</span>
            </button>
          ))}
          <button type="button" onClick={() => { setDraft({ ...blank, options: blank.options.map((o) => ({ ...o })) }); setMsg(null); }} className={`${ui.btnPrimary} w-full`}>+ {t('mods.new')}</button>
        </div>
      ) : (
        <div className="mt-4 space-y-4">
          <div>
            <label className={ui.label}>{t('mods.name')}</label>
            <input value={draft.name} maxLength={60} onChange={(e) => setDraft({ ...draft, name: e.target.value })} className={ui.input} />
          </div>
          <div>
            <p className={ui.label}>{t('mods.kind')}</p>
            <div className="grid grid-cols-3 gap-2">
              {(['oneReq', 'oneOpt', 'many'] as const).map((k) => (
                <button key={k} type="button" aria-pressed={draft.kind === k} onClick={() => setDraft({ ...draft, kind: k })}
                  className={`rounded-xl border px-2 py-2 text-xs font-semibold leading-tight cursor-pointer ${draft.kind === k ? 'border-blue-600 bg-blue-600 text-white' : 'border-slate-300 dark:border-slate-700'}`}>
                  {t(`mods.kind.${k}` as DictKey)}
                </button>
              ))}
            </div>
            {draft.kind === 'many' && (
              <div className="mt-2 flex items-center justify-between gap-3">
                <label className={`${ui.label} !mb-0`} htmlFor="mods-max">{t('mods.max')}</label>
                <input id="mods-max" inputMode="numeric" value={draft.max} placeholder="—" onChange={(e) => setDraft({ ...draft, max: e.target.value.replace(/\D/g, '') })} className={`${ui.input} !w-20 text-right`} />
              </div>
            )}
          </div>
          <div className="space-y-2">
            <div className="grid grid-cols-[1fr_6.5rem_2rem] gap-2 text-xs font-semibold">
              <span className={ui.muted}>{t('mods.option')}</span><span className={ui.muted}>{t('mods.price')} ({currency})</span><span />
            </div>
            {draft.options.map((o, k) => (
              <div key={k} className="grid grid-cols-[1fr_6.5rem_2rem] items-center gap-2">
                <input value={o.name} maxLength={60} onChange={(e) => setDraft({ ...draft, options: draft.options.map((x, j) => (j === k ? { ...x, name: e.target.value } : x)) })} className={ui.input} />
                <input value={o.price} inputMode="decimal" placeholder="0" onChange={(e) => setDraft({ ...draft, options: draft.options.map((x, j) => (j === k ? { ...x, price: e.target.value } : x)) })} className={`${ui.input} text-right`} />
                <button type="button" aria-label={t('rest.remove')} disabled={draft.options.length <= 1}
                  onClick={() => setDraft({ ...draft, options: draft.options.filter((_, j) => j !== k) })}
                  className={`h-9 rounded-lg text-lg font-bold cursor-pointer disabled:opacity-30 ${ui.muted} hover:text-red-600`}>×</button>
              </div>
            ))}
            <button type="button" onClick={() => setDraft({ ...draft, options: [...draft.options, { name: '', price: '' }] })} className={`${ui.btnGhost} w-full !py-2 text-sm`}>+ {t('mods.addOption')}</button>
          </div>
          <div>
            <p className={ui.label}>{t('mods.products')}</p>
            {products.length > 8 && <input type="search" value={pq} onChange={(e) => setPq(e.target.value)} placeholder={t('pos.search')} className={`${ui.input} mb-2`} />}
            <div className="grid max-h-48 grid-cols-2 gap-2 overflow-y-auto">
              {shownProducts.map((p) => {
                const on = draft.products.includes(p.id);
                return (
                  <button key={p.id} type="button" aria-pressed={on}
                    onClick={() => setDraft({ ...draft, products: on ? draft.products.filter((x) => x !== p.id) : [...draft.products, p.id] })}
                    className={`truncate rounded-xl border px-3 py-2 text-left text-sm font-semibold cursor-pointer ${on ? 'border-blue-600 bg-blue-50 text-blue-700 dark:bg-blue-500/10 dark:text-blue-300' : 'border-slate-300 dark:border-slate-700'}`}>
                    {on ? <><IconCheck className={EN_LINEA} /> </> : ''}{p.name}
                  </button>
                );
              })}
            </div>
          </div>
          {delAsk ? (
            <div className="space-y-2 rounded-xl bg-red-50 p-3 text-sm dark:bg-red-500/10">
              <p className="font-semibold text-red-700 dark:text-red-300">{t('mods.deleteAsk', { name: draft.name })}</p>
              <div className="grid grid-cols-2 gap-2">
                <button type="button" onClick={() => setDelAsk(false)} className={ui.btnGhost}>{t('prod.cancel')}</button>
                <button type="button" disabled={busy} onClick={remove} className={ui.btnDanger}>{t('mods.delete')}</button>
              </div>
            </div>
          ) : (
            <div className="grid grid-cols-2 gap-2">
              <button type="button" onClick={() => { setDraft(null); setMsg(null); }} className={ui.btnGhost}>{t('prod.cancel')}</button>
              <button type="button" disabled={busy} onClick={save} className={ui.btnPrimary}>{t('mods.save')}</button>
              {draft.id && <button type="button" onClick={() => setDelAsk(true)} className={`col-span-2 text-sm font-semibold text-red-600 cursor-pointer dark:text-red-400`}>{t('mods.delete')}</button>}
            </div>
          )}
        </div>
      )}
    </Sheet>
  );
}
