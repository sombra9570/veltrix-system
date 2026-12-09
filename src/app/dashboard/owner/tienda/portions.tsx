'use client';
import { useCallback, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { Sheet } from '../../_nucleo/interfaz/sheet';
import { useLoadOnOpen } from '../../_nucleo/datos/sync';
import { useAlCambiar } from '../../../../lib/hooks';

// Platos disponibles (restaurante): por día o por horario de atención (desayuno, almuerzo, cena).
// Todas las ventas descuentan del mismo cupo; al llegar a 0 el plato sale agotado.

export const MEALS = ['breakfast', 'lunch', 'dinner'] as const;
type Meal = typeof MEALS[number];
type Win = { on: boolean; from: string; to: string };
export type Windows = Partial<Record<Meal, Win>>;
export type Portions = { mode: 'day'; day: number } | ({ mode: 'window' } & Partial<Record<Meal, number>>);
export type PortionsData = { can: boolean; windows: Windows; portions: Record<string, Portions> };

const DEFAULTS: Record<Meal, Win> = {
  breakfast: { on: false, from: '07:00', to: '11:00' },
  lunch: { on: false, from: '12:00', to: '16:00' },
  dinner: { on: false, from: '19:00', to: '23:00' },
};

export function usePortions(companyId: string, enabled: boolean) {
  const [data, setData] = useState<PortionsData | null>(null);
  const load = useCallback(async () => {
    if (!companyId || !enabled) return;
    try { setData(await rpc<PortionsData>('portions_admin', { p_company: companyId })); } catch { setData(null); }
  }, [companyId, enabled]);
  useLoadOnOpen(load);
  return { data, reload: load };
}

/** Resumen corto del cupo de un plato */
export function portionsLabel(p: Portions | undefined, t: (k: DictKey, v?: Record<string, string | number>) => string) {
  if (!p) return t('por.none');
  if (p.mode === 'day') return t('por.perDay', { n: p.day });
  const parts = MEALS.filter((m) => (p[m] ?? 0) > 0).map((m) => `${t(`por.${m}Short` as DictKey)} ${p[m]}`);
  return parts.length ? parts.join(' · ') : t('por.none');
}

/** Horarios de atención: el administrador enciende los que usa y pone las horas */
export function MealWindowsCard({ companyId, data, onSaved, flash }: {
  companyId: string; data: PortionsData; onSaved: () => Promise<void>; flash: (ok: boolean, text: string) => void;
}) {
  const { t } = useT();
  const [w, setW] = useState<Record<Meal, Win>>(() => ({ ...DEFAULTS, ...(data.windows ?? {}) } as Record<Meal, Win>));
  const [busy, setBusy] = useState(false);
  // Llegan horarios nuevos del servidor (p. ej. tras guardar): se muestran esos
  useAlCambiar([data.windows], () => setW({ ...DEFAULTS, ...(data.windows ?? {}) } as Record<Meal, Win>));
  const dirty = JSON.stringify(w) !== JSON.stringify({ ...DEFAULTS, ...(data.windows ?? {}) });
  const save = async () => {
    setBusy(true);
    try { await rpc('set_meal_windows', { p_company: companyId, p_windows: w }); await onSaved(); flash(true, t('por.windowsSaved')); }
    catch (e) { flash(false, (e as Error).message.includes('WINDOW_INVALID') ? t('por.windowInvalid') : t('err.generic')); }
    finally { setBusy(false); }
  };
  return (
    <Card className="space-y-3">
      <div>
        <h2 className="font-bold">🕒 {t('por.windowsTitle')}</h2>
        <p className={`text-xs ${ui.muted}`}>{t('por.windowsHint')}</p>
      </div>
      <ul className="space-y-2">
        {MEALS.map((m) => (
          <li key={m} className="flex flex-wrap items-center gap-x-3 gap-y-1.5">
            <button type="button" role="switch" aria-checked={w[m].on} disabled={!data.can} onClick={() => setW({ ...w, [m]: { ...w[m], on: !w[m].on } })}
              className={`relative h-7 w-12 shrink-0 rounded-full transition cursor-pointer disabled:opacity-50 ${w[m].on ? 'bg-blue-600' : 'bg-slate-300 dark:bg-slate-700'}`} aria-label={t(`por.${m}` as DictKey)}>
              <span className={`absolute top-0.5 h-6 w-6 rounded-full bg-white shadow transition-all ${w[m].on ? 'start-[1.375rem]' : 'start-0.5'}`} />
            </button>
            <span className="min-w-24 flex-1 text-sm font-semibold sm:flex-none">{t(`por.${m}` as DictKey)}</span>
            <div className="flex items-center gap-2 max-sm:w-full max-sm:ps-[3.75rem]">
              <input type="time" value={w[m].from} disabled={!data.can || !w[m].on} onChange={(e) => setW({ ...w, [m]: { ...w[m], from: e.target.value } })}
                className={`${ui.input} !w-28 !py-1.5 text-sm`} aria-label={`${t(`por.${m}` as DictKey)} ${t('por.from')}`} />
              <span className={`text-sm ${ui.muted}`}>–</span>
              <input type="time" value={w[m].to} disabled={!data.can || !w[m].on} onChange={(e) => setW({ ...w, [m]: { ...w[m], to: e.target.value } })}
                className={`${ui.input} !w-28 !py-1.5 text-sm`} aria-label={`${t(`por.${m}` as DictKey)} ${t('por.to')}`} />
            </div>
          </li>
        ))}
      </ul>
      {data.can && dirty && <button type="button" disabled={busy} onClick={save} className={`${ui.btnPrimary} w-full`}>{busy ? t('common.wait') : t('por.windowsSave')}</button>}
    </Card>
  );
}

/** Cupo de un plato: sin límite, por día o por horario */
export function PortionsSheet({ product, data, onClose, onSaved, flash }: {
  product: { id: string; name: string }; data: PortionsData; onClose: () => void; onSaved: () => Promise<void>; flash: (ok: boolean, text: string) => void;
}) {
  const { t } = useT();
  const cur = data.portions[product.id];
  const [mode, setMode] = useState<'none' | 'day' | 'window'>(cur?.mode ?? 'none');
  const [day, setDay] = useState(cur?.mode === 'day' ? String(cur.day) : '');
  const [win, setWin] = useState<Record<Meal, string>>(() => {
    const c = cur?.mode === 'window' ? cur : undefined;
    return { breakfast: c?.breakfast ? String(c.breakfast) : '', lunch: c?.lunch ? String(c.lunch) : '', dinner: c?.dinner ? String(c.dinner) : '' };
  });
  const [busy, setBusy] = useState(false);
  const on = MEALS.filter((m) => data.windows?.[m]?.on);
  const int = (v: string) => (v.trim() === '' ? 0 : Number.parseInt(v, 10));
  const save = async () => {
    const body = mode === 'none' ? { mode: 'none' } : mode === 'day' ? { mode: 'day', day: int(day) }
      : { mode: 'window', breakfast: int(win.breakfast), lunch: int(win.lunch), dinner: int(win.dinner) };
    if ((mode === 'day' && (Number.isNaN(int(day)) || day.trim() === '')) || (mode === 'window' && MEALS.some((m) => Number.isNaN(int(win[m]))))) return flash(false, t('cash.invalidAmount'));
    setBusy(true);
    try { await rpc('set_product_portions', { p_product: product.id, p_portions: body }); await onSaved(); onClose(); flash(true, t('por.saved', { name: product.name })); }
    catch { flash(false, t('err.generic')); }
    finally { setBusy(false); }
  };
  const opt = (k: 'none' | 'day' | 'window', label: string) => (
    <button key={k} type="button" aria-pressed={mode === k} onClick={() => setMode(k)} disabled={k === 'window' && on.length === 0}
      className={`rounded-full border px-3 py-1.5 text-sm font-bold cursor-pointer disabled:cursor-not-allowed disabled:opacity-40 ${mode === k ? 'border-blue-600 bg-blue-600 text-white' : 'border-slate-300 dark:border-slate-600'}`}>{label}</button>
  );
  return (
    <Sheet onClose={onClose} label={t('pos.close')}>
      <div className="space-y-4">
        <div>
          <h2 className="text-lg font-extrabold">🍽️ {product.name}</h2>
          <p className={`text-sm ${ui.muted}`}>{t('por.hint')}</p>
        </div>
        <div className="flex flex-wrap gap-2">
          {opt('none', t('por.none'))}{opt('day', t('por.modeDay'))}{opt('window', t('por.modeWindow'))}
        </div>
        {on.length === 0 && <p className={`text-xs ${ui.muted}`}>{t('por.noWindows')}</p>}
        {mode === 'day' && (
          <div>
            <label className={ui.label}>{t('por.dayQty')}</label>
            <input inputMode="numeric" autoFocus value={day} onChange={(e) => setDay(e.target.value.replace(/\D/g, ''))} className={ui.input} placeholder="0" />
          </div>
        )}
        {mode === 'window' && (
          <div className="space-y-2">
            {on.map((m) => (
              <div key={m} className="flex items-center justify-between gap-3">
                <label className={`${ui.label} !mb-0`} htmlFor={`por-${m}`}>{t(`por.${m}` as DictKey)} <span className={ui.muted}>{data.windows?.[m]?.from}–{data.windows?.[m]?.to}</span></label>
                <input id={`por-${m}`} inputMode="numeric" value={win[m]} onChange={(e) => setWin({ ...win, [m]: e.target.value.replace(/\D/g, '') })} className={`${ui.input} !w-24 text-right`} placeholder="0" />
              </div>
            ))}
            <p className={`text-xs ${ui.muted}`}>{t('por.zeroHint')}</p>
          </div>
        )}
        <div className="grid grid-cols-2 gap-2">
          <button type="button" onClick={onClose} className={ui.btnGhost}>{t('prod.cancel')}</button>
          <button type="button" disabled={busy} onClick={save} className={ui.btnPrimary}>{busy ? t('common.wait') : t('por.save')}</button>
        </div>
      </div>
    </Sheet>
  );
}
