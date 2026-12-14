'use client';
import { supabase } from './supabase';

/* ------------------------------------------------------------------
 * Aviso automático de errores (pantalla y base).
 * Cada falla real se envía a la base (report_app_error), que la agrupa por tipo
 * y avisa en la campana de la plataforma. Nunca interrumpe a quien usa la app:
 * si el aviso falla, se descarta en silencio.
 * ------------------------------------------------------------------ */

type Origen = 'pantalla' | 'base';

const VERSION = process.env.NEXT_PUBLIC_VERSION ?? 'dev';
const MAX_POR_VISITA = 20;            // tope por pestaña abierta
const MISMO_ERROR_MS = 60_000;        // el mismo error no se envía dos veces en un minuto

const enviados = new Map<string, number>();
let total = 0;

// Fallas que no son de Veltrix: extensiones del navegador, scripts de otros sitios, avisos del propio navegador
const RUIDO = [
  /^Script error\.?$/i,
  /ResizeObserver loop/i,
  /^Load failed$/i,
  /chrome-extension:|moz-extension:|safari-extension:/i,
];

/** Envía el error a la base. Solo en el navegador, con señal y en la versión publicada. */
export function avisarError(origen: Origen, mensaje: string, detalle?: string) {
  if (typeof window === 'undefined' || VERSION === 'dev') return;
  if (typeof navigator !== 'undefined' && !navigator.onLine) return;
  const msg = (mensaje ?? '').trim();
  if (!msg || RUIDO.some((r) => r.test(msg) || (detalle ? r.test(detalle) : false))) return;
  const ahora = Date.now();
  const antes = enviados.get(msg);
  if ((antes && ahora - antes < MISMO_ERROR_MS) || total >= MAX_POR_VISITA) return;
  enviados.set(msg, ahora);
  total++;
  void supabase.rpc('report_app_error', {
    p_source: origen,
    p_message: msg.slice(0, 500),
    p_detail: detalle ? detalle.slice(0, 4000) : null,
    p_path: window.location.pathname,
    p_release: VERSION,
  }).then(() => undefined, () => undefined);
}

/** Error que ya se avisó o que no es una falla (rechazo de negocio, sin señal): no se vuelve a avisar */
export const ERROR_YA_VISTO = Symbol.for('veltrix.error-ya-visto');

export function marcarVisto(e: Error): Error {
  (e as Error & { [ERROR_YA_VISTO]?: boolean })[ERROR_YA_VISTO] = true;
  return e;
}

export function yaVisto(e: unknown): boolean {
  return typeof e === 'object' && e !== null && (e as { [ERROR_YA_VISTO]?: boolean })[ERROR_YA_VISTO] === true;
}

/** Fallas que la pantalla no atrapó: errores de dibujo, de código y promesas rechazadas */
export function vigilarPantalla() {
  window.addEventListener('error', (ev) => {
    if (yaVisto(ev.error)) return;
    const err = ev.error instanceof Error ? ev.error : null;
    avisarError('pantalla', err?.message || ev.message || 'Error sin mensaje', err?.stack ?? (ev.filename ? `${ev.filename}:${ev.lineno}:${ev.colno}` : undefined));
  });
  window.addEventListener('unhandledrejection', (ev) => {
    const r = ev.reason;
    if (yaVisto(r)) return;
    if (r instanceof Error) avisarError('pantalla', r.message, r.stack);
    else if (typeof r === 'string') avisarError('pantalla', r);
  });
}
