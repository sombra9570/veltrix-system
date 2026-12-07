'use client';
import { useCallback, useSyncExternalStore } from 'react';

/* ------------------------------------------------------------------
 * Perfil anclado del administrador: el panel (de sus perfiles propios) al que entra directo al
 * ingresar, sin pasar por administrador. Se guarda en este dispositivo, una vez por usuario.
 * Quitar el ancla (o que el perfil deje de estar activo) devuelve la entrada al panel de administrador.
 * ------------------------------------------------------------------ */
const KEY = (userId: string) => `veltrix.perfil-anclado.${userId}`;
const EVENT = 'veltrix:perfil-anclado';
/** Únicos paneles que se pueden anclar: los perfiles propios del administrador */
export const ANCHORABLE = ['/dashboard/collector', '/dashboard/supervisor'];

export function readPinned(userId?: string | null): string | null {
  if (!userId || typeof window === 'undefined') return null;
  try {
    const v = window.localStorage.getItem(KEY(userId));
    return v && ANCHORABLE.includes(v) ? v : null;
  } catch { return null; }
}

function writePinned(userId: string, path: string | null) {
  try {
    if (path) window.localStorage.setItem(KEY(userId), path); else window.localStorage.removeItem(KEY(userId));
  } catch { /* sin almacenamiento: no se ancla */ }
  window.dispatchEvent(new Event(EVENT));
}

const subscribe = (cb: () => void) => {
  window.addEventListener(EVENT, cb);
  window.addEventListener('storage', cb);
  return () => { window.removeEventListener(EVENT, cb); window.removeEventListener('storage', cb); };
};

/** Perfil anclado de este usuario y la acción de anclar o quitar el ancla de un panel */
export function usePinnedProfile(userId?: string | null) {
  const pinned = useSyncExternalStore(subscribe, () => readPinned(userId), () => null);
  const toggle = useCallback((path: string) => {
    if (userId) writePinned(userId, readPinned(userId) === path ? null : path);
  }, [userId]);
  return [pinned, toggle] as const;
}
