'use client';
import { Children, createContext, useContext, type CSSProperties, type ReactNode } from 'react';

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
const TileCtx = createContext<{ compact: boolean }>({ compact: false });

/** Botón grande de la pantalla principal: icono arriba a la izquierda, nombre abajo, esquinas redondeadas */
export function MenuTile({ icon, label, tone, onClick, disabled }: {
  icon: TileIcon; label: string; tone: keyof typeof TONE; onClick: () => void; disabled?: boolean;
}) {
  const { compact } = useContext(TileCtx);
  // En el celular el mosaico llena la celda del menú (su alto lo reparte el CSS); en computador mantiene su forma 5:4
  return (
    <button type="button" onClick={onClick} disabled={disabled}
      className={`flex h-full min-h-0 min-w-0 flex-col justify-between desk:aspect-[5/4] desk:h-auto desk:rounded-3xl desk:p-4 ${compact ? 'rounded-2xl p-3' : 'rounded-3xl p-4'} text-left transition active:scale-[0.98] cursor-pointer disabled:opacity-50 ${TONE[tone]}`}>
      <span className={`grid desk:h-12 desk:w-12 desk:rounded-2xl ${compact ? 'h-10 w-10 rounded-xl' : 'h-12 w-12 rounded-2xl'} shrink-0 place-items-center ${tone === 'plain' ? 'bg-blue-50 text-blue-600 dark:bg-blue-500/15 dark:text-blue-300' : 'bg-white/20'}`}>
        <Icon name={icon} />
      </span>
      {/* En celulares angostos la letra baja un punto para que ninguna palabra se parta; si aun así no cabe, se corta con guion */}
      <span className={`hyphens-auto break-words font-bold leading-tight desk:text-base ${compact ? 'text-sm' : 'text-base max-[359px]:text-sm'}`}>{label}</span>
    </button>
  );
}

/** Alto que ocupan, fuera del menú, la barra de arriba y los márgenes de la pantalla (en rem) */
const ALTO_FIJO_REM = 7;
/** Alto mínimo de un mosaico en el celular: por debajo se deja de achicar y la pantalla se desplaza */
const MOSAICO_MIN_PX = 104;
const HUECO_PX = 12;

/**
 * Menú principal de mosaicos. Todo el tamaño sale del CSS y de la cantidad de mosaicos, nunca de medidas
 * tomadas después de cargar: lo que se ve en el primer dibujo es lo definitivo, sin saltos ni mosaicos que se encojen.
 * - Celular: mosaicos de su tamaño normal (forma 5:4) en 2 columnas; con más de 8, 3 columnas compactas.
 *   Solo si la pantalla es baja se achican, parejos, para que el menú quepa sin bajar; si ni así llegan al mínimo, se puede bajar.
 *   `cols={3}`: siempre 3 columnas compactas (por ejemplo, 3 accesos en una fila).
 * - Computador: `deskCols` columnas de tamaño normal.
 * `debajoRem`: alto de lo que va debajo del menú y también debe verse sin bajar (por ejemplo, el botón del informe).
 * La burbuja de IA flota encima: no se le reserva espacio.
 */
export function TileGrid({ children, deskCols = 2, cols: fixedCols, debajoRem = 0 }: { children: ReactNode; deskCols?: 2 | 4; cols?: 3; debajoRem?: number }) {
  const n = Children.toArray(children).length;
  const cols = fixedCols ?? (n > 8 ? 3 : 2);
  const rows = Math.max(1, Math.ceil(n / cols));
  const colCls = `${cols === 3 ? 'grid-cols-3' : 'grid-cols-2'} ${deskCols === 4 ? 'desk:grid-cols-4' : 'desk:grid-cols-2'}`;
  // Alto normal: filas de mosaicos 5:4 (2 columnas) o cuadrados (3 columnas) más los huecos; el ancho sale del contenedor
  const ancho = cols === 3 ? `(100cqw - ${2 * HUECO_PX}px) / 3` : `0.4 * (100cqw - ${HUECO_PX}px)`;
  const normal = `calc(${rows} * ${ancho} + ${(rows - 1) * HUECO_PX}px)`;
  const tope = `max(calc(100svh - env(safe-area-inset-top) - env(safe-area-inset-bottom) - ${ALTO_FIJO_REM + debajoRem}rem), ${rows * MOSAICO_MIN_PX + (rows - 1) * HUECO_PX}px)`;
  const vars = { '--filas': rows, '--alto': `min(${normal}, ${tope})` } as CSSProperties;
  return (
    <TileCtx.Provider value={{ compact: cols === 3 }}>
      <div className={`w-full ${deskCols === 4 ? 'mx-auto max-w-xl desk:max-w-4xl' : 'max-w-xl'}`} style={{ containerType: 'inline-size' }}>
        <div className={`grid w-full gap-3 ${colCls} h-[var(--alto)] grid-rows-[repeat(var(--filas),minmax(0,1fr))] desk:h-auto desk:grid-rows-none`} style={vars}>
          {children}
        </div>
      </div>
    </TileCtx.Provider>
  );
}
