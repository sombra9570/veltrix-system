/* Iconos propios (SVG): los símbolos de texto que no son emoji (☰ ✕ ⏻ ✓ ↻ ➤ ▾ ★…) se ven como un cuadro con rayas
   en algunos Android. Los emoji (✅ ⚠️ 📍…) sí se ven en todos: esos pueden ir como texto. */
type P = { className?: string };
const base = { width: 20, height: 20, viewBox: '0 0 24 24', fill: 'none', stroke: 'currentColor', strokeWidth: 2.2, strokeLinecap: 'round', strokeLinejoin: 'round', 'aria-hidden': true, focusable: false } as const;
export const IconMenu = ({ className }: P) => (<svg {...base} className={className}><path d="M4 7h16M4 12h16M4 17h16" /></svg>);
export const IconClose = ({ className }: P) => (<svg {...base} className={className}><path d="M6 6l12 12M18 6L6 18" /></svg>);
export const IconBack = ({ className }: P) => (<svg {...base} className={`${className ?? ''} rtl:rotate-180`}><path d="M19 12H5M11 6l-6 6 6 6" /></svg>);
export const IconLogout = ({ className }: P) => (<svg {...base} className={`${className ?? ''} rtl:rotate-180`}><path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4" /><path d="m16 17 5-5-5-5" /><path d="M21 12H9" /></svg>);
/** Para usar un ícono dentro de un texto o botón: mide lo mismo que la letra que lo rodea */
export const EN_LINEA = 'inline-block h-[1.1em] w-[1.1em] align-[-0.2em]';
export const IconCheck = ({ className }: P) => (<svg {...base} className={className}><path d="M20 6 9 17l-5-5" /></svg>);
export const IconRefresh = ({ className }: P) => (<svg {...base} className={className}><path d="M21 12a9 9 0 1 1-3-6.7L21 8" /><path d="M21 3v5h-5" /></svg>);
export const IconSend = ({ className }: P) => (<svg {...base} className={`${className ?? ''} rtl:-scale-x-100`}><path d="M22 2 11 13" /><path d="M22 2 15 22l-4-9-9-4z" /></svg>);
export const IconChevronDown = ({ className }: P) => (<svg {...base} className={className}><path d="m6 9 6 6 6-6" /></svg>);
export const IconChevronUp = ({ className }: P) => (<svg {...base} className={className}><path d="m18 15-6-6-6 6" /></svg>);
export const IconChevronRight = ({ className }: P) => (<svg {...base} className={`${className ?? ''} rtl:rotate-180`}><path d="m9 18 6-6-6-6" /></svg>);
/** Estrella: rellena (calificación marcada) o solo el borde */
export const IconStar = ({ className, filled = true }: P & { filled?: boolean }) => (
  <svg {...base} fill={filled ? 'currentColor' : 'none'} className={className}><path d="M12 2l3.1 6.3 6.9 1-5 4.9 1.2 6.8L12 17.8 5.8 21l1.2-6.8-5-4.9 6.9-1z" /></svg>
);
