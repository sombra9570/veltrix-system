// Secciones, títulos y subtítulos que ordenan los productos en la tienda virtual y el menú QR (como una carta).
import type { CSSProperties } from 'react';

/** level 0 = sección (una pantalla de la carta), 1 = título, 2 = subtítulo */
export type StoreHeading = { id: string; level: 0 | 1 | 2; text: string; bg?: string | null };
export type Block<P> = { heading: StoreHeading | null; items: P[] };
export type Section = { section: StoreHeading | null; headings: StoreHeading[] };

/**
 * Arma los bloques en el orden de los encabezados: cada encabezado con sus productos debajo.
 * Los productos sin encabezado van al final. Si no hay encabezados, un solo bloque con todo.
 */
export function groupByHeadings<P extends { heading?: string | null }>(items: P[], headings: StoreHeading[] | undefined): Block<P>[] {
  if (!headings?.length) return [{ heading: null, items }];
  const ids = new Set(headings.map((h) => h.id));
  const blocks: Block<P>[] = headings.map((h) => ({ heading: h, items: items.filter((p) => p.heading === h.id) }));
  const rest = items.filter((p) => !p.heading || !ids.has(p.heading));
  if (rest.length) blocks.push({ heading: null, items: rest });
  return blocks;
}

/**
 * Divide los encabezados en secciones: cada sección se queda con los títulos y subtítulos que la siguen.
 * Los encabezados antes de la primera sección van en una sección sin nombre al inicio.
 */
export function splitSections(headings: StoreHeading[] | undefined): Section[] {
  const out: Section[] = [];
  for (const h of headings ?? []) {
    if (h.level === 0) out.push({ section: h, headings: [] });
    else if (out.length) out[out.length - 1].headings.push(h);
    else out.push({ section: null, headings: [h] });
  }
  return out;
}

/** Productos de una sección: los puestos en la sección misma o en alguno de sus títulos y subtítulos */
export function sectionItems<P extends { heading?: string | null }>(items: P[], s: Section): P[] {
  const ids = new Set([...(s.section ? [s.section.id] : []), ...s.headings.map((h) => h.id)]);
  return items.filter((p) => !!p.heading && ids.has(p.heading));
}

const HEX = /^#[0-9a-fA-F]{6}$/;
const lum = (hex: string) => {
  const [r, g, b] = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255).map((c) => (c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4));
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
};

/** Estilo del fondo de una sección y si sus textos van claros (fondo oscuro o imagen) */
export function sectionBg(bg: string | null | undefined, imageUrl: (path: string) => string | null | undefined): { style: CSSProperties; light: boolean } | null {
  if (!bg) return null;
  if (bg.startsWith('img:')) {
    const url = imageUrl(bg.slice(4));
    if (!url) return null;
    return {
      // La foto ocupa el ancho y se repite hacia abajo las veces necesarias hasta cubrir todo
      style: {
        backgroundImage: `linear-gradient(rgba(0,0,0,.45),rgba(0,0,0,.45)),url("${url}")`,
        backgroundSize: '100% 100%, 100% auto', backgroundRepeat: 'no-repeat, repeat-y', backgroundPosition: 'top center',
      },
      light: true,
    };
  }
  const cs = bg.split(',').filter((c) => HEX.test(c));
  if (!cs.length) return null;
  const dark = cs.reduce((a, c) => a + lum(c), 0) / cs.length < 0.4;
  return { style: cs.length === 1 ? { backgroundColor: cs[0] } : { backgroundImage: `linear-gradient(160deg, ${cs[0]}, ${cs[1]})` }, light: dark };
}

export function HeadingTitle({ h, light }: { h: StoreHeading; light?: boolean }) {
  return h.level === 1
    ? <h2 className={`mt-6 text-xl font-extrabold first:mt-0 sm:text-2xl ${light ? 'text-white' : ''}`}>{h.text}</h2>
    : <p className={`mt-1 text-base font-semibold ${light ? 'text-white/85' : 'text-slate-600 dark:text-slate-300'}`}>{h.text}</p>;
}

/** Pestañas de la carta: una por sección */
export function SectionTabs({ sections, current, onPick, othersLabel, hasOthers, label }: {
  sections: Section[]; current: number; onPick: (i: number) => void; othersLabel: string; hasOthers: boolean; label: string;
}) {
  const tabs = [...sections.map((s, i) => ({ i, label: s.section?.text ?? '—' })), ...(hasOthers ? [{ i: sections.length, label: othersLabel }] : [])];
  return (
    <nav className="-mx-1 flex gap-2 overflow-x-auto px-1 pb-1 [scrollbar-width:none]" aria-label={label}>
      {tabs.map((x) => (
        <button key={x.i} type="button" aria-pressed={current === x.i} onClick={() => onPick(x.i)}
          className={`shrink-0 whitespace-nowrap rounded-full px-4 py-2 text-sm font-bold cursor-pointer ${current === x.i ? 'bg-blue-600 text-white' : 'border border-slate-300 bg-white dark:border-slate-700 dark:bg-slate-900'}`}>
          {x.label}
        </button>
      ))}
    </nav>
  );
}

/**
 * Lo que se muestra en la carta: con secciones, solo la sección elegida (sus productos sueltos primero y luego
 * cada título y subtítulo con los suyos); los productos sin sección van en «Otros». Al buscar, todo junto.
 */
export function cartaView<P extends { heading?: string | null }>(items: P[], headings: StoreHeading[] | undefined, current: number, searching: boolean) {
  const sections = splitSections(headings);
  const hasSections = !searching && sections.some((s) => s.section);
  if (!hasSections) return { sections, hasSections, hasOthers: false, current: 0, section: null as StoreHeading | null, blocks: groupByHeadings(items, searching ? [] : headings) };
  const placed = new Set(sections.flatMap((s) => [...(s.section ? [s.section.id] : []), ...s.headings.map((h) => h.id)]));
  const others = items.filter((p) => !p.heading || !placed.has(p.heading));
  const hasOthers = others.length > 0;
  const idx = Math.min(current, sections.length - (hasOthers ? 0 : 1));
  if (idx >= sections.length) return { sections, hasSections, hasOthers, current: idx, section: null, blocks: [{ heading: null, items: others }] as Block<P>[] };
  const s = sections[idx];
  const blocks: Block<P>[] = [
    { heading: null, items: s.section ? items.filter((p) => p.heading === s.section!.id) : [] },
    ...s.headings.map((h) => ({ heading: h, items: items.filter((p) => p.heading === h.id) })),
  ];
  return { sections, hasSections, hasOthers, current: idx, section: s.section, blocks };
}

/**
 * Fondo detrás del contenido. Libro: fijo a la pantalla (cada página trae el suyo).
 * Deslizar: uno solo para toda la carta, que baja con el contenido y se repite hasta el final.
 */
export function PageBackdrop({ bg, scroll }: { bg: { style: CSSProperties } | null; scroll?: boolean }) {
  if (!bg) return null;
  return <div aria-hidden className={`pointer-events-none inset-0 z-0 ${scroll ? 'absolute' : 'fixed'}`} style={bg.style} />;
}

/** Pasar de página en la carta: anterior y siguiente sección, como un libro */
export function BookNav({ sections, hasOthers, current, onPick, othersLabel, prevLabel, nextLabel }: {
  sections: Section[]; hasOthers: boolean; current: number; onPick: (i: number) => void; othersLabel: string; prevLabel: string; nextLabel: string;
}) {
  const names = [...sections.map((s) => s.section?.text ?? '—'), ...(hasOthers ? [othersLabel] : [])];
  if (names.length < 2) return null;
  const btn = 'min-w-0 rounded-2xl border border-slate-300 bg-white px-4 py-3 text-sm font-bold cursor-pointer dark:border-slate-700 dark:bg-slate-900';
  return (
    <div className="mt-8 grid grid-cols-2 gap-3">
      {current > 0 ? (
        <button type="button" onClick={() => onPick(current - 1)} className={`${btn} text-start`}>
          <span className="block text-xs font-semibold text-slate-500">← {prevLabel}</span>
          <span className="block truncate">{names[current - 1]}</span>
        </button>
      ) : <span />}
      {current < names.length - 1 ? (
        <button type="button" onClick={() => onPick(current + 1)} className={`${btn} text-end`}>
          <span className="block text-xs font-semibold text-slate-500">{nextLabel} →</span>
          <span className="block truncate">{names[current + 1]}</span>
        </button>
      ) : <span />}
    </div>
  );
}

/** Animación al pasar de página */
export const PAGE_TURN_CSS = '@keyframes vxpage{from{opacity:0;transform:translateX(28px)}to{opacity:1;transform:none}}.vx-page{animation:vxpage .35s ease both}@media (prefers-reduced-motion:reduce){.vx-page{animation:none}}';

/** Vista «Deslizar»: todas las secciones seguidas (y «Otros» al final), cada una con sus bloques */
export function cartaPages<P extends { heading?: string | null }>(items: P[], headings: StoreHeading[] | undefined) {
  const first = cartaView(items, headings, 0, false);
  const n = first.sections.length + (first.hasOthers ? 1 : 0);
  return Array.from({ length: n }, (_, i) => {
    const v = i === 0 ? first : cartaView(items, headings, i, false);
    return { index: i, section: v.section, blocks: v.blocks };
  });
}

/** Nombre de la sección como encabezado grande (vista «Deslizar») */
export function SectionTitle({ text, light }: { text: string; light?: boolean }) {
  return <h2 className={`mb-2 text-2xl font-black tracking-tight sm:text-3xl ${light ? 'text-white' : ''}`}>{text}</h2>;
}
