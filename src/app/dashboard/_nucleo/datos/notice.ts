'use client';
import { useCallback, useEffect, useState } from 'react';

/** Cuánto dura en pantalla un aviso de acción lograda ("Guardado", "Listo"…) */
export const NOTICE_MS = 3000;
/** Cuánto dura un aviso de error: más que uno de éxito, para alcanzar a leerlo */
export const ERROR_MS = 6000;

export type Notice = { ok: boolean; text: string };

/**
 * Aviso de una pantalla, igual en todas las pantallas, rubros y roles.
 * - Éxito: se va solo a los 3 segundos. Error: a los 6.
 * - Un aviso nuevo reemplaza al anterior y reinicia su tiempo (un aviso viejo nunca borra uno nuevo).
 *
 * Devuelve [aviso, cambiarAviso, flash]; flash(ok, texto) es la forma corta de mostrar uno.
 * Para dibujarlo se usa <NoticeBox msg={aviso} /> de _nucleo/interfaz/aviso.
 */
export function useNotice() {
  const [msg, setMsg] = useState<Notice | null>(null);
  useEffect(() => {
    if (!msg) return;
    const id = setTimeout(() => setMsg((cur) => (cur === msg ? null : cur)), msg.ok ? NOTICE_MS : ERROR_MS);
    return () => clearTimeout(id);
  }, [msg]);
  const flash = useCallback((ok: boolean, text: string) => setMsg({ ok, text }), []);
  return [msg, setMsg, flash] as const;
}
