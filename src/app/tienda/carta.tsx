'use client';
import { Fragment, type ReactNode } from 'react';
import Link from 'next/link';
import { useT } from '../i18n';
import { ui } from '../site-header';
import { storeImageUrl } from '../dashboard/_nucleo/datos/image';
import { BookNav, cartaPages, cartaView, HeadingTitle, SectionTitle, PAGE_TURN_CSS, PageBackdrop, sectionBg, SectionTabs, type StoreHeading } from './headings';

/**
 * La carta de la tienda virtual y del menú QR de la mesa. Con secciones se ve como una carta: Libro (una página por sección,
 * con su propio fondo) o Deslizar (todas seguidas hacia abajo), lo elige el negocio en Ajustes. Cada título y subtítulo
 * con sus productos debajo; al buscar, todo junto. Cada pantalla dibuja su propia tarjeta de producto (`item`).
 */
export function Carta<P extends { heading?: string | null }>({ list, headings, mode, pageBg, current, onCurrent, searching, empty, noResults, item }: {
  /** Productos a mostrar (ya filtrados por la búsqueda) */
  list: P[]; headings: StoreHeading[] | undefined; mode: string | undefined; pageBg: string | null | undefined;
  /** Sección que se está viendo */
  current: number; onCurrent: (i: number) => void; searching: boolean;
  /** El negocio no tiene productos */
  empty: boolean;
  /** La búsqueda no encontró nada (la tienda lo avisa; el menú de la mesa no) */
  noResults?: boolean;
  item: (p: P) => ReactNode;
}) {
  const { t } = useT();
  const cv = cartaView(list, headings, current, searching);
  const scroll = cv.hasSections && (mode ?? 'book') === 'scroll';
  const bg = sectionBg((cv.hasSections && !scroll ? cv.section?.bg : null) ?? pageBg, storeImageUrl);
  const pages = scroll
    ? cartaPages(list, headings).map((pg) => ({ ...pg, bg: null as ReturnType<typeof sectionBg> }))
    : [{ index: cv.current, section: null as StoreHeading | null, blocks: cv.blocks, bg: null as ReturnType<typeof sectionBg> }];
  const turn = (i: number) => {
    onCurrent(i);
    if (scroll) document.getElementById(`vx-sec-${i}`)?.scrollIntoView({ behavior: 'smooth', block: 'start' });
    else window.scrollTo({ top: 0, behavior: 'smooth' });
  };
  return (
    <div className="relative z-[1] min-h-[60dvh]">
      <style>{PAGE_TURN_CSS}</style>
      <PageBackdrop bg={bg} scroll={scroll} />
      <section key={cv.hasSections && !scroll ? cv.current : 'all'} className={`relative mx-auto max-w-6xl px-4 py-5 ${cv.hasSections && !scroll ? 'vx-page' : ''}`}>
        {cv.hasSections && <div className="mb-4"><SectionTabs sections={cv.sections} current={cv.current} onPick={turn} othersLabel={t('sh.others')} hasOthers={cv.hasOthers} label={t('sh.sections')} /></div>}
        {empty ? (
          <p className={`py-10 text-center ${ui.muted}`}>{t('shop2.empty')}</p>
        ) : noResults ? (
          <p className={`py-10 text-center ${ui.muted}`}>{t('pos.noResults')}</p>
        ) : (
          pages.map((pg) => {
            const light = scroll ? (pg.bg?.light ?? bg?.light) : bg?.light;
            return (
              <div key={pg.index} id={`vx-sec-${pg.index}`} style={pg.bg?.style} className={scroll ? `mt-6 scroll-mt-28 rounded-3xl first:mt-0 ${pg.bg ? 'p-4' : ''}` : ''}>
                {scroll && <SectionTitle text={pg.section?.text ?? t('sh.others')} light={light} />}
                {pg.blocks.map((b, bi) => (
                  <Fragment key={b.heading?.id ?? `rest-${bi}`}>
                    {b.heading && <HeadingTitle h={b.heading} light={light} />}
                    {b.items.length > 0 && <div className="mt-3 grid grid-cols-2 gap-3 sm:grid-cols-3 desk:grid-cols-4 xl:grid-cols-5">{b.items.map(item)}</div>}
                  </Fragment>
                ))}
              </div>
            );
          })
        )}
        {cv.hasSections && !scroll && <BookNav sections={cv.sections} hasOthers={cv.hasOthers} current={cv.current} onPick={turn} othersLabel={t('sh.others')} prevLabel={t('sh.prev')} nextLabel={t('sh.next')} />}
        <p className={`mt-10 text-center text-xs ${bg?.light ? 'text-white/80' : ui.muted}`}>{t('shop2.poweredBy')} <Link href="/" className={`font-bold ${bg?.light ? 'text-white' : 'text-blue-600 dark:text-blue-400'}`}>Veltrix</Link></p>
      </section>
    </div>
  );
}
