'use client';
// Taller: checklist de recepción. Lo que trae el vehículo o equipo al entrar (combustible, llanta de auxilio, gata, cargador…),
// los golpes y rayones marcados en el diagrama, los accesorios que deja y la clave o patrón de desbloqueo de un celular.
// Se usa al recibir, al corregir la orden y en el enlace del cliente.
import { useState } from 'react';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { CHECKS, DAMAGES, FUEL, groupOf, hasDamageMap, hasKm, type Checklist, type Damage } from './tipos';

export type Reception = { checklist: Checklist; accessories: string; unlock: string };

export function ChecklistFields({ kind, value, onChange }: { kind: string; value: Reception; onChange: (v: Reception) => void }) {
  const { t } = useT();
  const items = CHECKS[groupOf(kind)];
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
      {hasDamageMap(kind) && (
        <DamageMap damages={damagesOf(value.checklist)} onChange={(d) => onChange({ ...value, checklist: { ...value.checklist, damages: d } })} />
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
  const items = (CHECKS[groupOf(kind)]).filter((k) => checklist[k] === true).map((k) => t(`shop.ck.${k}` as DictKey));
  const fuel = typeof checklist.fuel === 'string' ? checklist.fuel : null;
  const damages = damagesOf(checklist);
  if (!fuel && items.length === 0 && !accessories && !unlock && damages.length === 0) return null;
  return (
    <div className="space-y-1 text-sm">
      {damages.length > 0 && <DamageMap damages={damages} />}
      {fuel && <p>⛽ {t('shop.fuel')}: <b>{fuel === '0' ? t('shop.fuelEmpty') : fuel === '1' ? t('shop.fuelFull') : fuel}</b></p>}
      {items.length > 0 && <p>✔️ {items.join(' · ')}</p>}
      {accessories && <p>🎒 {accessories}</p>}
      {unlock && <p>🔒 {t('shop.unlock')}: <span className="font-mono">{unlock}</span></p>}
    </div>
  );
}

/** Daños guardados en el checklist (lista vacía si no hay) */
export const damagesOf = (c: Checklist): Damage[] => (Array.isArray(c.damages) ? c.damages : []);

const MARK: Record<Damage['t'], { label: string; cls: string }> = {
  dent: { label: 'G', cls: 'fill-red-600' },
  scratch: { label: 'R', cls: 'fill-amber-500' },
  broken: { label: 'X', cls: 'fill-slate-900 dark:fill-slate-100' },
};

/** Diagrama del vehículo visto desde arriba: se toca donde hay un golpe, rayón o pieza rota (tocar una marca la quita) */
export function DamageMap({ damages, onChange }: { damages: Damage[]; onChange?: (d: Damage[]) => void }) {
  const { t } = useT();
  const [type, setType] = useState<Damage['t']>('dent');
  const add = (e: React.MouseEvent<SVGSVGElement>) => {
    if (!onChange) return;
    const r = e.currentTarget.getBoundingClientRect();
    const x = Math.round(((e.clientX - r.left) / r.width) * 100);
    const y = Math.round(((e.clientY - r.top) / r.height) * 100);
    if (damages.length < 30) onChange([...damages, { x, y, t: type }]);
  };
  return (
    <div className="space-y-2">
      {onChange && <p className={ui.label}>🚗 {t('shop.dmg.title')}</p>}
      <div className="flex items-start gap-3">
        <svg viewBox="0 0 100 160" onClick={add} role={onChange ? 'button' : 'img'} aria-label={t('shop.dmg.title')}
          className={`h-44 w-28 shrink-0 ${onChange ? 'cursor-crosshair' : ''}`}>
          {/* Carrocería, parabrisas, luneta y ruedas: dibujo simple propio */}
          <rect x="18" y="6" width="64" height="148" rx="22" className="fill-slate-100 stroke-slate-400 dark:fill-slate-800 dark:stroke-slate-500" strokeWidth="1.5" />
          <path d="M26 42 Q50 30 74 42 L70 58 Q50 52 30 58 Z" className="fill-sky-200 dark:fill-sky-900" />
          <path d="M30 112 Q50 118 70 112 L74 126 Q50 136 26 126 Z" className="fill-sky-200 dark:fill-sky-900" />
          <rect x="30" y="60" width="40" height="50" rx="6" className="fill-none stroke-slate-300 dark:stroke-slate-600" strokeWidth="1" />
          {[[10, 30], [82, 30], [10, 112], [82, 112]].map(([x, y], i) => <rect key={i} x={x} y={y} width="8" height="20" rx="3" className="fill-slate-500" />)}
          {damages.map((d, i) => (
            <g key={i} onClick={(e) => { if (!onChange) return; e.stopPropagation(); onChange(damages.filter((_, j) => j !== i)); }}>
              <circle cx={d.x} cy={d.y * 1.6} r="5.5" className={MARK[d.t].cls} />
              <text x={d.x} y={d.y * 1.6 + 2.6} textAnchor="middle" className="fill-white text-[7px] font-bold dark:fill-slate-900">{MARK[d.t].label}</text>
            </g>
          ))}
        </svg>
        <div className="space-y-1.5 text-xs">
          {DAMAGES.map((k) => onChange ? (
            <button key={k} type="button" onClick={() => setType(k)}
              className={`flex w-full items-center gap-2 rounded-lg px-2 py-1.5 font-semibold cursor-pointer ${type === k ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
              <b>{MARK[k].label}</b> {t(`shop.dmg.${k}` as DictKey)}
            </button>
          ) : (
            <p key={k}><b>{MARK[k].label}</b> {t(`shop.dmg.${k}` as DictKey)} · {damages.filter((d) => d.t === k).length}</p>
          ))}
          {onChange && <p className={ui.muted}>{t('shop.dmg.hint')}</p>}
        </div>
      </div>
    </div>
  );
}
