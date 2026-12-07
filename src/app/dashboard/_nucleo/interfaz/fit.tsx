'use client';
import { useLayoutEffect, useRef } from 'react';

/**
 * Cifra en una sola línea: si no cabe, la letra se achica hasta caber (nunca se parte a la mitad
 * ni se sale de su tarjeta). Se vuelve a ajustar si cambia el ancho de la pantalla o el valor.
 */
export function FitText({ children, className = '', min = 12 }: { children: React.ReactNode; className?: string; min?: number }) {
  const ref = useRef<HTMLSpanElement>(null);
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el) return;
    const fit = () => {
      el.style.fontSize = '';
      let size = parseFloat(getComputedStyle(el).fontSize);
      while (el.scrollWidth > el.clientWidth + 0.5 && size > min) {
        size -= 1;
        el.style.fontSize = `${size}px`;
      }
    };
    fit();
    const ro = new ResizeObserver(fit);
    ro.observe(el);
    return () => ro.disconnect();
  }, [children, min]);
  return <span ref={ref} className={`block overflow-hidden whitespace-nowrap ${className}`} style={{ overflowWrap: 'normal' }}>{children}</span>;
}

/** Hueco gris del mismo tamaño que lo que va a llegar: la pantalla no salta al cargar */
export function Skel({ className = '' }: { className?: string }) {
  return <span aria-hidden className={`block animate-pulse rounded-lg bg-slate-200 motion-reduce:animate-none dark:bg-slate-800 ${className}`} />;
}

/**
 * Carga de una pantalla o de una lista: bloques grises en vez de "Un momento…".
 * Todas las pantallas cargan igual y el contenido aparece en el mismo lugar.
 * Sin opciones: pantalla completa (título + bloques). `list` o `rows`: filas de una lista.
 */
export function Loading({ list = false, rows, className = '' }: { list?: boolean; rows?: number; className?: string }) {
  if (list || rows) {
    return (
      <div role="status" aria-busy="true" className={`vx-appear space-y-2 ${className}`}>
        {Array.from({ length: rows ?? 3 }, (_, i) => <Skel key={i} className="h-14 rounded-2xl" />)}
      </div>
    );
  }
  return (
    <div role="status" aria-busy="true" className={`vx-appear space-y-4 ${className}`}>
      <Skel className="h-12 w-2/3" />
      <Skel className="h-32 rounded-2xl" />
      <Skel className="h-32 rounded-2xl" />
    </div>
  );
}
