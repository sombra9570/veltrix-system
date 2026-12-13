'use client';
import { useState } from 'react';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { isoDay } from './sheet';

/** Período de una lista o reporte: hoy, últimos 7 días, este mes, el mes pasado o fechas a elección */
export type Periodo = 'today' | 'week' | 'month' | 'last_month' | 'custom';

const NOMBRE: Record<Periodo, DictKey> = {
  today: 'sales.p.today', week: 'sales.p.week', month: 'sales.p.month', last_month: 'rep.lastMonth', custom: 'sales.p.custom',
};

/** Desde y hasta (días locales) de un período; 'custom' no tiene: se usa el de este mes */
function rango(p: Periodo): [string, string] {
  const now = new Date();
  if (p === 'today') return [isoDay(now), isoDay(now)];
  if (p === 'week') return [isoDay(new Date(now.getTime() - 6 * 86_400_000)), isoDay(now)];
  if (p === 'last_month') return [isoDay(new Date(now.getFullYear(), now.getMonth() - 1, 1)), isoDay(new Date(now.getFullYear(), now.getMonth(), 0))];
  return [isoDay(new Date(now.getFullYear(), now.getMonth(), 1)), isoDay(now)];
}

export type EstadoPeriodo = { period: Periodo; from: string; to: string; pick: (p: Periodo) => void; setFrom: (v: string) => void; setTo: (v: string) => void };

/** Período elegido y sus fechas. Se calcula al abrir, en el navegador. Al elegir un período fijo, las fechas vuelven a las suyas. */
export function usePeriodo(inicial: Periodo): EstadoPeriodo {
  const [period, setPeriod] = useState<Periodo>(inicial);
  const [from, setFrom] = useState(() => rango(inicial)[0]);
  const [to, setTo] = useState(() => rango(inicial)[1]);
  const pick = (p: Periodo) => { setPeriod(p); if (p !== 'custom') { const [f, tt] = rango(p); setFrom(f); setTo(tt); } };
  return { period, from, to, pick, setFrom, setTo };
}

/** Botones de período y, con "Elegir fechas", los campos desde/hasta. `className`: la grilla de botones de cada pantalla. */
export function PeriodoPicker({ p, periods, className }: { p: EstadoPeriodo; periods: Periodo[]; className: string }) {
  const { t } = useT();
  return (
    <>
      <div className={className}>
        {periods.map((k) => (
          <button key={k} type="button" onClick={() => p.pick(k)}
            className={`rounded-xl px-2 py-2 text-xs font-semibold transition cursor-pointer sm:text-sm ${p.period === k ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
            {t(NOMBRE[k])}
          </button>
        ))}
      </div>
      {p.period === 'custom' && (
        <div className="grid grid-cols-2 gap-2">
          <div><label className={ui.label}>{t('sales.from')}</label><input type="date" value={p.from} max={p.to} onChange={(e) => p.setFrom(e.target.value)} className={ui.input} /></div>
          <div><label className={ui.label}>{t('sales.to')}</label><input type="date" value={p.to} min={p.from} onChange={(e) => p.setTo(e.target.value)} className={ui.input} /></div>
        </div>
      )}
    </>
  );
}
