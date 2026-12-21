'use client';
// Equipos con IMEI (servicio técnico): cada celular que se vende es una unidad con su IMEI o serie.
// La base decide todo (pos_catalog trae los equipos disponibles; create_sale exige elegirlos; la garantía de venta la anota la base).
// Aquí viven lo común al punto de venta y a la pestaña Equipos: el tipo, los errores y el selector del equipo al vender.
import { useMemo, useState } from 'react';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { Sheet } from '../interfaz/sheet';
import type { ErrorRule } from '../datos/errores';
import type { DictKey } from '../../../i18n/es';

/** Estado de un equipo: nuevo, reacondicionado o usado con grado A/B/C (la base valida lo mismo: _unit_condition) */
export const CONDITIONS = ['new', 'refurbished', 'used_a', 'used_b', 'used_c'] as const;
export type Condition = typeof CONDITIONS[number];
export const conditionKey = (c: string) => `unit.cond.${c}` as DictKey;

/** Equipo disponible para vender (pos_catalog → units): IMEI (y segundo IMEI), estado y color */
export type Unit = { id: string; identifier: string; identifier2?: string | null; condition?: Condition; color?: string | null };

/** Errores de equipos con IMEI, en palabras */
export const UNITS_ERRORS: ErrorRule[] = [
  { match: /SALE_UNITS:(.+)/, key: 'units.e.pick', vars: (m) => ({ name: m[1].trim() }) },
  { match: /UNITS_REQUIRED:(.+)/, key: 'units.e.required', vars: (m) => ({ name: m[1].trim() }) },
  { match: 'UNIT_NOT_AVAILABLE', key: 'units.e.notAvailable' },
  { match: 'UNITS_NOT_SERIAL', key: 'units.e.notSerial' },
  { match: /UNIT_IMEI:(.+)/, key: 'units.e.imei', vars: (m) => ({ id: m[1].trim() }) },
  { match: /UNIT_DUP:(.+)/, key: 'units.e.dup', vars: (m) => ({ id: m[1].trim() }) },
  { match: /UNIT_EXISTS:(.+)/, key: 'units.e.exists', vars: (m) => ({ id: m[1].trim() }) },
  { match: 'UNITS_COUNT', key: 'units.e.count' },
  { match: 'UNITS_HAS_STOCK', key: 'units.e.hasStock' },
  { match: 'UNITS_IN_STOCK', key: 'units.e.inStock' },
  { match: 'UNITS_GOOD', key: 'units.e.good' },
  { match: 'UNITS_WARRANTY', key: 'units.e.warranty' },
  { match: 'UNIT_CONDITION', key: 'units.e.condition' },
];

/** Al vender: elegir cuál equipo sale (los que ya están en el pedido no se ofrecen) */
export function UnitPicker({ name, units, taken, warrantyDays, onPick, onClose }: {
  name: string; units: Unit[]; taken: string[]; warrantyDays: number | null | undefined;
  onPick: (u: Unit) => void; onClose: () => void;
}) {
  const { t } = useT();
  const [q, setQ] = useState('');
  const free = useMemo(() => {
    const clean = q.replace(/[\s\-./]/g, '').toUpperCase();
    return units.filter((u) => !taken.includes(u.id) && (!clean || u.identifier.includes(clean) || !!u.identifier2?.includes(clean)));
  }, [units, taken, q]);
  return (
    <Sheet onClose={onClose} label={t('pos.close')}>
      <h2 className="text-lg font-extrabold">{name}</h2>
      <p className={`text-sm ${ui.muted}`}>
        {t('units.pick')} · {warrantyDays ? t('units.warrantyN', { n: warrantyDays }) : t('units.noWarranty')}
      </p>
      {units.length > 6 && (
        <input type="search" inputMode="numeric" value={q} onChange={(e) => setQ(e.target.value)} placeholder={t('units.search')}
          aria-label={t('units.search')} className={`${ui.input} mt-3 w-full`} />
      )}
      {free.length === 0 ? <p className={`mt-3 text-sm ${ui.muted}`}>{t('units.none')}</p> : (
        <div className="mt-3 grid grid-cols-1 gap-2 sm:grid-cols-2">
          {free.map((u) => (
            <button key={u.id} type="button" onClick={() => onPick(u)}
              className="rounded-xl border border-slate-300 px-3 py-2.5 text-left cursor-pointer transition hover:border-blue-500 dark:border-slate-700">
              <span className="block font-mono text-sm font-semibold text-blue-700 dark:text-blue-300">{u.identifier}</span>
              {u.identifier2 && <span className="block font-mono text-xs text-blue-700/80 dark:text-blue-300/80">{u.identifier2}</span>}
              <span className={`block text-xs ${ui.muted}`}>{[u.condition && t(conditionKey(u.condition)), u.color].filter(Boolean).join(' · ')}</span>
            </button>
          ))}
        </div>
      )}
    </Sheet>
  );
}
