'use client';
import { useEffect, useState } from 'react';

/** Cuánto dura en pantalla un aviso de acción lograda ("Guardado", "Listo"…) */
export const NOTICE_MS = 3000;
type Notice = { ok: boolean; text: string };

/**
 * Aviso de una pantalla. Los de éxito se van solos a los 3 segundos en todas las pantallas, rubros y roles;
 * los de error quedan hasta la siguiente acción (o lo que ya hiciera esa pantalla) para que se alcancen a leer.
 */
export function useNotice() {
  const [msg, setMsg] = useState<Notice | null>(null);
  useEffect(() => {
    if (!msg?.ok) return;
    const id = setTimeout(() => setMsg((cur) => (cur === msg ? null : cur)), NOTICE_MS);
    return () => clearTimeout(id);
  }, [msg]);
  return [msg, setMsg] as const;
}
