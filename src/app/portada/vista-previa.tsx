'use client';
import { useState } from 'react';
import { VISTA_PREVIA } from './textos';
import { IconoP } from './iconos';
import { FitText } from '../dashboard/_nucleo/interfaz/fit';

/**
 * Vista previa de la portada: una pestaña por rubro con cifras de ejemplo que cuadran entre sí.
 * Todas las pestañas tienen la misma forma (3 indicadores + 3 líneas de desglose): al cambiar, la tarjeta no salta.
 */
export function VistaPrevia() {
  const [activa, setActiva] = useState(0);
  const p = VISTA_PREVIA.pestanas[activa];
  return (
    <div className="rounded-3xl border border-slate-200 bg-white p-4 shadow-xl shadow-blue-900/5 sm:p-6 dark:border-slate-800 dark:bg-slate-900/80 dark:shadow-none">
      <p className="text-sm font-bold text-blue-900 dark:text-white">{VISTA_PREVIA.titulo}</p>

      <div role="tablist" aria-label={VISTA_PREVIA.titulo} className="mt-3 grid grid-cols-4 gap-1.5 rounded-2xl bg-slate-100 p-1 dark:bg-slate-950">
        {VISTA_PREVIA.pestanas.map((x, i) => (
          <button key={x.id} type="button" role="tab" aria-selected={i === activa} onClick={() => setActiva(i)}
            className={`flex min-h-14 min-w-0 cursor-pointer flex-col items-center justify-center gap-1 rounded-xl px-0.5 text-[11px] font-bold transition sm:text-xs ${
              i === activa ? 'bg-blue-600 text-white shadow-sm' : 'text-slate-600 hover:text-blue-700 dark:text-slate-300 dark:hover:text-blue-400'}`}>
            <IconoP nombre={x.icono} size={18} />
            <FitText min={9} className="block max-w-full">{x.nombre}</FitText>
          </button>
        ))}
      </div>

      <div role="tabpanel" className="mt-4 grid gap-2 sm:grid-cols-3">
        {p.indicadores.map((k) => (
          <div key={k.label} className="flex min-w-0 items-center justify-between gap-3 rounded-2xl border border-slate-200 p-3 sm:block dark:border-slate-800">
            <p className="text-xs font-semibold text-slate-500 dark:text-slate-400">{k.label}</p>
            <FitText className="block text-lg font-extrabold text-blue-700 sm:mt-1 sm:text-xl dark:text-blue-400">{k.valor}</FitText>
          </div>
        ))}
      </div>

      <div className="mt-4 rounded-2xl bg-slate-50 p-3 sm:p-4 dark:bg-slate-950/60">
        <p className="text-xs font-bold uppercase tracking-wide text-slate-500 dark:text-slate-400">{VISTA_PREVIA.desglose}</p>
        <ul className="mt-2 divide-y divide-slate-200 dark:divide-slate-800">
          {p.desglose.map((d) => (
            <li key={d.label} className="flex items-center justify-between gap-3 py-2 text-sm">
              <span className="text-slate-600 dark:text-slate-300">{d.label}</span>
              <span className="font-bold text-blue-700 dark:text-blue-400">{d.valor}</span>
            </li>
          ))}
        </ul>
      </div>
    </div>
  );
}
