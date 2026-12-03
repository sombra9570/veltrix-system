'use client';
import { useLayoutEffect, useRef, useSyncExternalStore, type RefObject } from 'react';

/**
 * Desplazamiento de las pantallas internas (lista → cliente → cuenta…):
 * cada pantalla nueva empieza arriba y, al volver atrás, se regresa al mismo punto donde se estaba
 * (por ejemplo, a la altura del cliente en la lista). `key` identifica la pantalla visible; '' = ninguna.
 * Sin `box` se mueve la página; con `box` se mueve ese panel (por ejemplo la hoja del cliente).
 */
export function useScrollMemory(key: string, box?: RefObject<HTMLElement | null>) {
  const stack = useRef<{ key: string; y: number }[]>([]);
  useLayoutEffect(() => {
    const el = box ? box.current : null;
    if (!key || (box && !el)) { stack.current = []; return; }
    const get = () => (el ? el.scrollTop : window.scrollY);
    const set = (y: number) => { if (el) el.scrollTop = y; else window.scrollTo(0, y); };
    const s = stack.current;
    const i = s.findIndex((x) => x.key === key);
    if (i >= 0) {
      // Volvió a una pantalla anterior: a donde estaba
      s.length = i + 1;
      set(s[i].y);
    } else {
      s.push({ key, y: 0 });
      if (s.length > 1) set(0);
    }
    const target: HTMLElement | Window = el ?? window;
    const onScroll = () => { const top = stack.current[stack.current.length - 1]; if (top && top.key === key) top.y = get(); };
    target.addEventListener('scroll', onScroll, { passive: true });
    return () => target.removeEventListener('scroll', onScroll);
  }, [key, box]);
}

/**
 * true en pantalla ancha de computador (lista y detalle lado a lado). Ahí abrir un detalle no mueve la página;
 * en celular el detalle reemplaza a la lista y sí empieza arriba.
 */
export function useDesk() {
  const q = '(min-width: 900px) and (orientation: landscape)';
  return useSyncExternalStore(
    (cb) => { const m = window.matchMedia(q); m.addEventListener('change', cb); return () => m.removeEventListener('change', cb); },
    () => window.matchMedia(q).matches,
    () => false,
  );
}
