'use client';
import { useCallback, useEffect, useMemo, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { money, parseAmount } from '../../_nucleo/datos/format';
import { Sheet } from '../../_nucleo/interfaz/sheet';
import { Loading } from '../../_nucleo/interfaz/fit';
import { friendlyError } from '../../owner/owner-context';
import { useNotice } from '../../_nucleo/datos/notice';

// Insumos del restaurante: lo que se usa para preparar los platos.
// Cada acción pide su propio permiso (ver, agregar, ingreso, merma); el administrador los tiene todos.

type SItem = { id: string; name: string; unit: string; min: number; qty: number; cost: number | null };
type SData = { currency: string; can: { create: boolean; receive: boolean; waste: boolean; delete?: boolean; cost: boolean }; items: SItem[] };

export const SUPPLY_UNITS = ['kg', 'g', 'L', 'ml', 'unid'];

const num = (v: string): number | null => {
  if (!v || !v.trim()) return null;
  const n = parseAmount(v);
  return Number.isNaN(n) ? null : n;
};

function supplyError(m: string, t: (k: DictKey) => string) {
  if (m.includes('SUPPLY_EXISTS')) return t('supl.exists');
  if (m.includes('HAS_STOCK')) return t('prod.hasStock');
  if (m.includes('No hay suficiente stock')) return t('supl.notEnough');
  return friendlyError(m, t);
}

/** Negocio solo de comida (restaurante sin tienda, distribución ni taller): Inventario se llama Insumos */
let modsCache: string[] | null = null;
/** El negocio tiene restaurante (null mientras carga) */
export function useRestaurant(): boolean | null {
  const [mods, setMods] = useState<string[] | null>(modsCache);
  useEffect(() => {
    if (modsCache) return;
    rpc<string[]>('my_modules').then((m) => { modsCache = m ?? []; setMods(modsCache); }).catch(() => setMods([]));
  }, []);
  return mods ? mods.includes('restaurant') : null;
}
/** null mientras se sabe el rubro (para no mostrar un título y cambiarlo después) */
export function useFoodOnly(): boolean | null {
  const [mods, setMods] = useState<string[] | null>(modsCache);
  useEffect(() => {
    if (modsCache) return;
    rpc<string[]>('my_modules').then((m) => { modsCache = m ?? []; setMods(modsCache); }).catch(() => setMods([]));
  }, []);
  if (!mods) return null;
  return mods.includes('restaurant') && !mods.some((m) => ['retail', 'distribution', 'workshop'].includes(m));
}

/** Formulario para agregar un insumo (lo usan Cocina y el administrador) */
export function SupplyForm({ branchId, showCost, onClose, onSaved }: {
  branchId: string; showCost: boolean; onClose: () => void; onSaved: () => void | Promise<void>;
}) {
  const { t } = useT();
  const [f, setF] = useState({ name: '', unit: 'kg', cost: '', min: '' });
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');
  const save = async (e: React.FormEvent) => {
    e.preventDefault();
    const cost = num(f.cost); const min = num(f.min);
    if ((f.cost && cost === null) || (f.min && min === null) || (cost ?? 0) < 0 || (min ?? 0) < 0) return setErr(t('cash.invalidAmount'));
    setBusy(true); setErr('');
    try {
      await rpc('supplies_create', { p_branch: branchId, p_name: f.name.trim(), p_unit: f.unit, p_cost: cost ?? 0, p_min: min ?? 0 });
      await onSaved();
      onClose();
    } catch (e2) { setErr(supplyError((e2 as Error).message, t)); }
    finally { setBusy(false); }
  };
  return (
    <Sheet onClose={onClose} label={t('pos.close')}>
      <form onSubmit={save} className="space-y-3">
        <h2 className="text-lg font-extrabold">🥕 {t('supl.add')}</h2>
        <div>
          <label className={ui.label}>{t('supl.name')}</label>
          <input required autoFocus maxLength={80} className={ui.input} value={f.name} onChange={(e) => setF({ ...f, name: e.target.value })} placeholder={t('supl.namePh')} />
        </div>
        <div>
          <label className={ui.label}>{t('supl.unit')}</label>
          <div className="flex flex-wrap gap-2">
            {SUPPLY_UNITS.map((u) => (
              <button key={u} type="button" aria-pressed={f.unit === u} onClick={() => setF({ ...f, unit: u })}
                className={`rounded-full border px-3 py-1.5 text-sm font-bold cursor-pointer ${f.unit === u ? 'border-blue-600 bg-blue-600 text-white' : 'border-slate-300 dark:border-slate-600'}`}>{u}</button>
            ))}
          </div>
        </div>
        <div className={`grid gap-3 ${showCost ? 'grid-cols-2' : 'grid-cols-1'}`}>
          {showCost && <div>
            <label className={ui.label}>{t('supl.cost', { unit: f.unit })}</label>
            <input inputMode="decimal" className={ui.input} value={f.cost} onChange={(e) => setF({ ...f, cost: e.target.value })} placeholder="0" />
          </div>}
          <div>
            <label className={ui.label}>{t('supl.min', { unit: f.unit })}</label>
            <input inputMode="decimal" className={ui.input} value={f.min} onChange={(e) => setF({ ...f, min: e.target.value })} placeholder="0" />
          </div>
        </div>
        {err && <p className="text-sm font-semibold text-red-600 dark:text-red-400">⚠️ {err}</p>}
        <div className="grid grid-cols-2 gap-2">
          <button type="button" onClick={onClose} className={ui.btnGhost}>{t('prod.cancel')}</button>
          <button type="submit" disabled={busy || f.name.trim().length < 2} className={ui.btnPrimary}>{busy ? t('common.wait') : t('supl.save')}</button>
        </div>
      </form>
    </Sheet>
  );
}

/** Pantalla de Insumos para Cocina */
export function SuppliesScreen() {
  const { t, lang } = useT();
  const [branches, setBranches] = useState<{ id: string; name: string }[] | null>(null);
  const [branchId, setBranchId] = useState('');
  const [data, setData] = useState<SData | null>(null);
  const [q, setQ] = useState('');
  const [adding, setAdding] = useState(false);
  const [act, setAct] = useState<{ item: SItem; kind: 'in' | 'out' } | null>(null);
  const [form, setForm] = useState({ qty: '', cost: '', reason: '' });
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useNotice();

  useEffect(() => {
    rpc<{ id: string; name: string }[]>('my_supplies_branches')
      .then((b) => { setBranches(b ?? []); if (b?.length) setBranchId(b[0].id); }).catch(() => setBranches([]));
  }, []);
  const load = useCallback(async () => {
    if (!branchId) return;
    try { setData(await rpc<SData>('supplies_list', { p_branch: branchId })); }
    catch (e) { setMsg({ ok: false, text: supplyError((e as Error).message, t) }); }
  }, [branchId, t]);
  useEffect(() => { load(); }, [load]);

  const list = useMemo(() => {
    const s = q.trim().toLowerCase();
    const all = data?.items ?? [];
    return s ? all.filter((i) => i.name.toLowerCase().includes(s)) : all;
  }, [data, q]);
  const fmtQ = (n: number) => Number(n).toLocaleString(lang, { maximumFractionDigits: 3 });

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!act) return;
    const qty = num(form.qty); const cost = num(form.cost);
    if (qty === null || qty <= 0 || (form.cost && (cost === null || cost < 0))) return setMsg({ ok: false, text: t('cash.invalidAmount') });
    setBusy(true); setMsg(null);
    try {
      if (act.kind === 'in') await rpc('supplies_receive', { p_branch: branchId, p_product: act.item.id, p_qty: qty, p_cost: cost ?? 0 });
      else await rpc('supplies_waste', { p_branch: branchId, p_product: act.item.id, p_qty: qty, p_reason: form.reason.trim() });
      setMsg({ ok: true, text: t(act.kind === 'in' ? 'supl.inDone' : 'supl.outDone', { name: act.item.name }) });
      setAct(null); setForm({ qty: '', cost: '', reason: '' });
      await load();
    } catch (e2) { setMsg({ ok: false, text: supplyError((e2 as Error).message, t) }); }
    finally { setBusy(false); }
  };

  if (branches === null) return <Loading list />;
  if (branches.length === 0) return <p className={`text-sm ${ui.muted}`}>{t('err.permDenied')}</p>;

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div className="min-w-0">
          <h1 className="text-xl font-extrabold sm:text-2xl">🥕 {t('nav.supplies')}</h1>
          <p className={`text-sm ${ui.muted}`}>{t('supl.subtitle')}</p>
        </div>
        {data?.can.create && <button type="button" onClick={() => setAdding(true)} className={ui.btnPrimary}>+ {t('supl.add')}</button>}
      </div>
      {branches.length > 1 && (
        <select className={`${ui.input} max-w-xs`} value={branchId} onChange={(e) => setBranchId(e.target.value)} aria-label={t('nav.branches')}>
          {branches.map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}
        </select>
      )}
      {msg && (
        <p className={`rounded-xl border p-3 text-sm font-semibold ${msg.ok
          ? 'border-emerald-300 bg-emerald-50 text-emerald-700 dark:border-emerald-500/30 dark:bg-emerald-500/10 dark:text-emerald-300'
          : 'border-red-300 bg-red-50 text-red-700 dark:border-red-500/30 dark:bg-red-500/10 dark:text-red-400'}`}>{msg.ok ? '✅' : '⚠️'} {msg.text}</p>
      )}
      <Card>
        {!data ? <Loading list /> : data.items.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('supl.empty')}</p> : (
          <div className="space-y-3">
            {data.items.length > 8 && <input className={ui.input} value={q} onChange={(e) => setQ(e.target.value)} placeholder={t('supl.search')} />}
            <ul className="divide-y divide-slate-200 dark:divide-slate-800">
              {list.map((i) => {
                const low = Number(i.qty) <= Number(i.min);
                return (
                  <li key={i.id} className="flex flex-wrap items-center justify-between gap-2 py-2.5">
                    <div className="min-w-0 flex-1">
                      <p className="truncate font-semibold">{i.name}</p>
                      <p className={`text-xs ${ui.muted}`}>
                        {t('supl.minShort', { n: fmtQ(i.min), unit: i.unit })}
                        {data.can.cost && i.cost !== null ? ` · ${money(Number(i.cost), data.currency, lang)}/${i.unit}` : ''}
                      </p>
                    </div>
                    <span className={`shrink-0 rounded-full px-2.5 py-0.5 text-sm font-bold ${Number(i.qty) <= 0 ? 'bg-red-100 text-red-700 dark:bg-red-500/15 dark:text-red-300' : low ? 'bg-amber-100 text-amber-800 dark:bg-amber-500/15 dark:text-amber-300' : 'bg-emerald-100 text-emerald-700 dark:bg-emerald-500/15 dark:text-emerald-300'}`}>
                      {fmtQ(i.qty)} {i.unit}
                    </span>
                    {(data.can.receive || data.can.waste || (data.can.delete && Number(i.qty) <= 0)) && (
                      <div className="flex shrink-0 gap-2">
                        {data.can.receive && <button type="button" onClick={() => { setAct({ item: i, kind: 'in' }); setForm({ qty: '', cost: '', reason: '' }); }} className={`${ui.btnGhost} !min-h-9 !px-3 !py-1 text-xs`}>➕ {t('supl.in')}</button>}
                        {data.can.waste && <button type="button" disabled={Number(i.qty) <= 0} onClick={() => { setAct({ item: i, kind: 'out' }); setForm({ qty: '', cost: '', reason: '' }); }} className={`${ui.btnGhost} !min-h-9 !px-3 !py-1 text-xs`}>➖ {t('supl.out')}</button>}
                        {data.can.delete && Number(i.qty) <= 0 && (
                          <button type="button" disabled={busy} aria-label={t('prod.delete')} title={t('prod.delete')} onClick={async () => {
                            if (!window.confirm(t('inv.deleteZeroConfirm', { name: i.name }))) return;
                            setBusy(true); setMsg(null);
                            try { await rpc('supplies_delete', { p_branch: branchId, p_product: i.id }); setMsg({ ok: true, text: t('prod.deleted', { name: i.name }) }); await load(); }
                            catch (e) { setMsg({ ok: false, text: supplyError((e as Error).message, t) }); }
                            finally { setBusy(false); }
                          }} className={`${ui.btnGhost} !min-h-9 !px-3 !py-1 text-xs hover:!border-red-400 hover:!text-red-600`}>🗑️</button>
                        )}
                      </div>
                    )}
                  </li>
                );
              })}
            </ul>
          </div>
        )}
      </Card>

      {adding && <SupplyForm branchId={branchId} showCost={!!data?.can.cost} onClose={() => setAdding(false)} onSaved={async () => { setMsg({ ok: true, text: t('supl.added') }); await load(); }} />}

      {act && (
        <Sheet onClose={() => setAct(null)} label={t('pos.close')}>
          <form onSubmit={submit} className="space-y-3">
            <h2 className="text-lg font-extrabold">{act.kind === 'in' ? '➕' : '➖'} {act.item.name}</h2>
            <p className={`text-sm ${ui.muted}`}>{t('supl.have', { n: fmtQ(act.item.qty), unit: act.item.unit })}</p>
            <div className={`grid gap-3 ${act.kind === 'in' && data?.can.cost ? 'grid-cols-2' : 'grid-cols-1'}`}>
              <div>
                <label className={ui.label}>{t('supl.qty', { unit: act.item.unit })}</label>
                <input required autoFocus inputMode="decimal" className={ui.input} value={form.qty} onChange={(e) => setForm({ ...form, qty: e.target.value })} />
              </div>
              {act.kind === 'in' && data?.can.cost && (
                <div>
                  <label className={ui.label}>{t('supl.cost', { unit: act.item.unit })}</label>
                  <input inputMode="decimal" className={ui.input} value={form.cost} onChange={(e) => setForm({ ...form, cost: e.target.value })} placeholder="0" />
                </div>
              )}
            </div>
            {act.kind === 'out' && (
              <div>
                <label className={ui.label}>{t('supl.reason')}</label>
                <input required maxLength={120} className={ui.input} value={form.reason} onChange={(e) => setForm({ ...form, reason: e.target.value })} placeholder={t('supl.reasonPh')} />
              </div>
            )}
            <div className="grid grid-cols-2 gap-2">
              <button type="button" onClick={() => setAct(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
              <button type="submit" disabled={busy} className={ui.btnPrimary}>{busy ? t('common.wait') : t(act.kind === 'in' ? 'supl.inSave' : 'supl.outSave')}</button>
            </div>
          </form>
        </Sheet>
      )}
    </div>
  );
}
