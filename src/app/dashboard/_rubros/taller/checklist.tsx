'use client';
// Taller: checklist de recepción. Lo que trae el vehículo o equipo al entrar (combustible, llanta de auxilio, gata, cargador…),
// los accesorios que deja y la clave o patrón de desbloqueo de un celular. Se usa al recibir y al corregir la orden.
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { CHECKS, FUEL, hasKm, type Checklist } from './tipos';

export type Reception = { checklist: Checklist; accessories: string; unlock: string };

export function ChecklistFields({ kind, value, onChange }: { kind: string; value: Reception; onChange: (v: Reception) => void }) {
  const { t } = useT();
  const items = CHECKS[kind] ?? [];
  const set = (k: string, v: boolean | string) => onChange({ ...value, checklist: { ...value.checklist, [k]: v } });
  return (
    <fieldset className="space-y-3">
      <legend className={ui.label}>📋 {t('shop.checklist')}</legend>
      {hasKm(kind) && (
        <div>
          <p className={`mb-1 text-xs ${ui.muted}`}>⛽ {t('shop.fuel')}</p>
          <div className="grid grid-cols-5 gap-1.5">
            {FUEL.map((f) => (
              <button key={f} type="button" onClick={() => set('fuel', f)}
                className={`rounded-lg py-2 text-xs font-bold transition cursor-pointer ${value.checklist.fuel === f ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
                {f === '0' ? t('shop.fuelEmpty') : f === '1' ? t('shop.fuelFull') : f}
              </button>
            ))}
          </div>
        </div>
      )}
      {items.length > 0 && (
        <div className="grid grid-cols-2 gap-2">
          {items.map((k) => (
            <label key={k} className="flex items-center gap-2 text-sm cursor-pointer">
              <input type="checkbox" checked={value.checklist[k] === true} onChange={(e) => set(k, e.target.checked)} className="h-4 w-4" />
              {t(`shop.ck.${k}` as DictKey)}
            </label>
          ))}
        </div>
      )}
      <input value={value.accessories} onChange={(e) => onChange({ ...value, accessories: e.target.value })} maxLength={500}
        placeholder={t('shop.accessories')} className={ui.input} />
      {kind === 'device' && (
        <input value={value.unlock} onChange={(e) => onChange({ ...value, unlock: e.target.value })} maxLength={100} autoComplete="off"
          placeholder={`🔒 ${t('shop.unlock')}`} className={ui.input} />
      )}
    </fieldset>
  );
}

/** Resumen de lo recibido, en una línea por grupo */
export function ChecklistSummary({ kind, checklist, accessories, unlock }: { kind: string; checklist: Checklist; accessories: string | null; unlock?: string | null }) {
  const { t } = useT();
  const items = (CHECKS[kind] ?? []).filter((k) => checklist[k] === true).map((k) => t(`shop.ck.${k}` as DictKey));
  const fuel = typeof checklist.fuel === 'string' ? checklist.fuel : null;
  if (!fuel && items.length === 0 && !accessories && !unlock) return null;
  return (
    <div className="space-y-1 text-sm">
      {fuel && <p>⛽ {t('shop.fuel')}: <b>{fuel === '0' ? t('shop.fuelEmpty') : fuel === '1' ? t('shop.fuelFull') : fuel}</b></p>}
      {items.length > 0 && <p>✔️ {items.join(' · ')}</p>}
      {accessories && <p>🎒 {accessories}</p>}
      {unlock && <p>🔒 {t('shop.unlock')}: <span className="font-mono">{unlock}</span></p>}
    </div>
  );
}
