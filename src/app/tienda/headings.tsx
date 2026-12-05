// Títulos y subtítulos que separan los productos en la tienda virtual y el menú QR.
export type StoreHeading = { id: string; level: 1 | 2; text: string };
export type Block<P> = { heading: StoreHeading | null; items: P[] };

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

export function HeadingTitle({ h }: { h: StoreHeading }) {
  return h.level === 1
    ? <h2 className="mt-6 text-xl font-extrabold first:mt-0 sm:text-2xl">{h.text}</h2>
    : <p className="mt-1 text-base font-semibold text-slate-600 dark:text-slate-300">{h.text}</p>;
}
