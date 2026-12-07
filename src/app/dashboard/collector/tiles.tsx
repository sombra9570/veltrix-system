'use client';
import { Children, createContext, useContext, useLayoutEffect, useRef, useState, type ReactNode } from 'react';
import { useDesk } from '../_nucleo/datos/scroll-memory';

export type TileIcon = 'pin' | 'clock' | 'users' | 'userPlus' | 'wallet' | 'receipt' | 'refresh' | 'sliders';

const P: Record<TileIcon, ReactNode> = {
  pin: <><path d="M20 10c0 6-8 12-8 12S4 16 4 10a8 8 0 0116 0z" /><circle cx="12" cy="10" r="3" /></>,
  clock: <><circle cx="12" cy="12" r="10" /><path d="M12 6v6l4 2" /></>,
  users: <><path d="M16 21v-2a4 4 0 00-4-4H6a4 4 0 00-4 4v2" /><circle cx="9" cy="7" r="4" /><path d="M22 21v-2a4 4 0 00-3-3.87M16 3.13a4 4 0 010 7.75" /></>,
  userPlus: <><path d="M16 21v-2a4 4 0 00-4-4H6a4 4 0 00-4 4v2" /><circle cx="9" cy="7" r="4" /><path d="M19 8v6M22 11h-6" /></>,
  wallet: <><path d="M20 12V8H6a2 2 0 010-4h12v4" /><path d="M4 6v12a2 2 0 002 2h14v-4" /><path d="M18 12a2 2 0 000 4h4v-4z" /></>,
  receipt: <><path d="M4 2v20l2-1 2 1 2-1 2 1 2-1 2 1 2-1 2 1V2l-2 1-2-1-2 1-2-1-2 1-2-1-2 1z" /><path d="M16 8h-6a2 2 0 100 4h4a2 2 0 010 4H8M12 6v2m0 8v2" /></>,
  refresh: <><path d="M3 12a9 9 0 019-9 9.75 9.75 0 016.74 2.74L21 8M21 3v5h-5M21 12a9 9 0 01-9 9 9.75 9.75 0 01-6.74-2.74L3 16M8 16H3v5" /></>,
  sliders: <><path d="M4 6h8M18 6h2M4 12h2M12 12h8M4 18h10M20 18h0" /><circle cx="15" cy="6" r="2" /><circle cx="9" cy="12" r="2" /><circle cx="17" cy="18" r="2" /></>,
};

export function Icon({ name }: { name: TileIcon }) {
  return (
    <svg viewBox="0 0 24 24" width="26" height="26" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden>
      {P[name]}
    </svg>
  );
}

const TONE = {
  blue: 'bg-blue-600 text-white shadow-sm hover:bg-blue-700',
  amber: 'bg-amber-600 text-white shadow-sm hover:bg-amber-700',
  plain: 'border border-slate-200 bg-white text-blue-900 shadow-sm dark:border-slate-700 dark:bg-slate-900 dark:text-slate-100',
} as const;

/** Cómo se dibujan los mosaicos dentro de su menú (ver TileGrid) */
const TileCtx = createContext<{ fill: boolean; compact: boolean }>({ fill: false, compact: false });

/** Botón grande de la pantalla principal: icono arriba a la izquierda, nombre abajo, esquinas redondeadas */
export function MenuTile({ icon, label, tone, onClick, disabled }: {
  icon: TileIcon; label: string; tone: keyof typeof TONE; onClick: () => void; disabled?: boolean;
}) {
  const { fill, compact } = useContext(TileCtx);
  const size = fill ? 'h-full min-h-0' : compact ? 'aspect-square' : 'aspect-[5/4]';
  return (
    <button type="button" onClick={onClick} disabled={disabled}
      className={`flex ${size} min-w-0 flex-col justify-between ${compact ? 'rounded-2xl p-3' : 'rounded-3xl p-4'} text-left transition active:scale-[0.98] cursor-pointer disabled:opacity-50 ${TONE[tone]}`}>
      <span className={`grid ${compact ? 'h-10 w-10 rounded-xl' : 'h-12 w-12 rounded-2xl'} shrink-0 place-items-center ${tone === 'plain' ? 'bg-blue-50 text-blue-600 dark:bg-blue-500/15 dark:text-blue-300' : 'bg-white/20'}`}>
        <Icon name={icon} />
      </span>
      {/* En celulares angostos la letra baja un punto para que ninguna palabra se parta; si aun así no cabe, se corta con guion */}
      <span className={`hyphens-auto break-words font-bold leading-tight ${compact ? 'text-sm' : 'text-base max-[359px]:text-sm'}`}>{label}</span>
    </button>
  );
}

/**
 * Menú principal de mosaicos: en el celular todo el menú cabe en la pantalla, sin bajar.
 * Si con su tamaño normal ya cabe, queda así. Si no cabe, los mosaicos se reparten el alto disponible;
 * con más de 8 que no quepan en 2 columnas, pasan a 3 columnas más compactas. Si la pantalla es tan baja que
 * quedarían demasiado chicos, se dejan de su tamaño normal y se puede bajar (nunca se aplastan).
 * `cols={3}`: siempre 3 columnas compactas (por ejemplo, 3 accesos en una sola fila).
 * En computador: `deskCols` columnas de tamaño normal.
 */
export function TileGrid({ children, deskCols = 2, cols: fixedCols }: { children: ReactNode; deskCols?: 2 | 4; cols?: 3 }) {
  const ref = useRef<HTMLDivElement>(null);
  const desk = useDesk();
  const n = Children.toArray(children).length;
  const [lay, setLay] = useState<{ cols: number; h: number | null }>({ cols: fixedCols ?? 2, h: null });
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el || desk) { setLay({ cols: deskCols, h: null }); return; }
    const GAP = 12;
    const fit = () => {
      const main = el.closest('main');
      const pb = main ? parseFloat(getComputedStyle(main).paddingBottom) : 16;
      const r = el.getBoundingClientRect();
      const top = r.top + window.scrollY;
      // Lo que va debajo del menú en la misma pantalla (por ejemplo el botón del informe) también debe verse sin bajar
      const last = el.parentElement?.lastElementChild;
      const below = last && last !== el ? Math.max(0, last.getBoundingClientRect().bottom - r.bottom) : 0;
      const avail = Math.floor(window.innerHeight - top - pb - below);
      const W = el.clientWidth;
      const natural = (c: number) => {
        const w = (W - GAP * (c - 1)) / c;
        const rows = Math.ceil(n / c);
        return { rows, total: rows * (c === 3 ? w : w * 0.8) + GAP * (rows - 1) };
      };
      const cols = fixedCols ?? (n > 8 && natural(2).total > avail ? 3 : 2);
      const { rows, total } = natural(cols);
      const fits = total <= avail;
      const squeeze = !fits && (avail - GAP * (rows - 1)) / rows >= (cols === 3 ? 92 : 104);
      setLay((x) => {
        const next = { cols, h: squeeze ? avail : null };
        return x.cols === next.cols && x.h === next.h ? x : next;
      });
    };
    fit();
    // Si aparece o se va algo arriba o abajo (un aviso, el candado) o cambia el alto de la pantalla, se vuelve a calcular
    const ro = new ResizeObserver(fit);
    ro.observe(document.body);
    window.addEventListener('resize', fit);
    return () => { ro.disconnect(); window.removeEventListener('resize', fit); };
  }, [desk, deskCols, n, fixedCols]);
  const cols = desk ? deskCols : lay.cols;
  const rows = Math.max(1, Math.ceil(n / cols));
  const colCls = cols === 4 ? 'grid-cols-4' : cols === 3 ? 'grid-cols-3' : 'grid-cols-2';
  const h = desk ? null : lay.h;
  return (
    <TileCtx.Provider value={{ fill: h !== null, compact: cols === 3 }}>
      <div ref={ref} className={`grid w-full gap-3 ${colCls} ${deskCols === 4 ? 'mx-auto max-w-xl desk:max-w-4xl' : 'max-w-xl'}`}
        style={h !== null ? { height: h, gridTemplateRows: `repeat(${rows}, minmax(0, 1fr))` } : undefined}>
        {children}
      </div>
    </TileCtx.Provider>
  );
}
