'use client';
import { useMemo, useState } from 'react';
import { Card } from '../interfaz/shell';
import { useScrollMemory } from '../datos/scroll-memory';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { money } from '../datos/format';
import { MenuTile } from '../../collector/tiles';
import { Loading } from '../interfaz/fit';

/* Reportes de rutas: liquidadas (nombre del cobrador) y supervisadas (nombre del supervisor).
   Cada reporte sale en una lista y al tocarlo se abre su información. Los datos vienen de reports_feed. */
export type FeedItem = {
  id: string; kind: 'liquidation' | 'supervision'; route_id: string; route: string; at: string;
  who: string | null; currency: string | null; data: Record<string, unknown>;
};

function Detail({ it, onBack }: { it: FeedItem; onBack: () => void }) {
  const { t, lang } = useT();
  const d = it.data;
  const m = (n: unknown) => money(Number(n ?? 0), it.currency ?? 'BOB', lang);
  const liq = it.kind === 'liquidation';
  const rows: [string, unknown, string?][] = liq ? [
    [t('cx.sum.prev'), m(d.opening)], [t('cx.sum.collected'), m(d.collected)], [t('cx.sum.lent'), m(d.lent)], [t('cx.sum.expenses'), m(d.expenses)],
    [t('liq.expected'), m(d.expected)], [t('liq.counted'), m(d.counted)],
    [t('liq.diff'), m(d.difference), Number(d.difference) < 0 ? 'text-red-600 dark:text-red-400' : Number(d.difference) > 0 ? 'text-emerald-600' : ''],
    [t('cx.sum.current'), m(d.closing)],
  ] : [];
  return (
    <div className="space-y-3">
      <button type="button" onClick={onBack} className={`${ui.btnGhost} !py-2 text-sm`}>← {t('common.back')}</button>
      <Card className="space-y-3">
        <div>
          <p className="font-bold">{liq ? '✂️' : '📝'} {it.route}</p>
          <p className={`text-xs ${ui.muted}`}>
            {liq ? t('rep.kindLiq') : t('rep.kindSup')} · {it.who ? (liq ? t('sp.collector', { name: it.who }) : t('rep.bySup', { name: it.who })) : '—'} · {new Date(it.at).toLocaleString(lang, { dateStyle: 'medium', timeStyle: 'short' })}
          </p>
        </div>
        {liq ? (
          <>
            <ul className="divide-y divide-slate-200 dark:divide-slate-800">
              {rows.map(([label, v, cls]) => (
                <li key={label} className="flex items-center justify-between gap-3 py-2"><span className={`text-sm ${ui.muted}`}>{label}</span><b className={cls}>{String(v)}</b></li>
              ))}
            </ul>
            {!!d.notes && <p className="whitespace-pre-wrap text-sm"><span className={ui.muted}>{t('cust.notes')}: </span>{String(d.notes)}</p>}
          </>
        ) : <p className="whitespace-pre-wrap text-sm">{String(d.body ?? '')}</p>}
      </Card>
    </div>
  );
}

/** Lista de reportes; al tocar uno se abre su información */
export function ReportsFeed({ items, onOpen }: { items: FeedItem[] | null; onOpen: (it: FeedItem) => void }) {
  const { t, lang } = useT();
  if (items === null) return <Loading />;
  if (items.length === 0) return <Card><p className={`text-sm ${ui.muted}`}>{t('rep.none')}</p></Card>;
  return (
    <ul className="space-y-2">
      {items.map((it) => (
        <li key={`${it.kind}:${it.id}`}>
          <button type="button" onClick={() => onOpen(it)} className="w-full text-start cursor-pointer">
            <Card className="space-y-0.5 transition hover:shadow-md">
              <p className="font-bold">{it.kind === 'liquidation' ? '✂️' : '📝'} {it.route}</p>
              <p className={`text-xs ${ui.muted}`}>
                {it.kind === 'liquidation' ? t('rep.kindLiq') : t('rep.kindSup')} · {it.who ? (it.kind === 'liquidation' ? t('sp.collector', { name: it.who }) : t('rep.bySup', { name: it.who })) : '—'} · {new Date(it.at).toLocaleString(lang, { dateStyle: 'medium', timeStyle: 'short' })}
              </p>
            </Card>
          </button>
        </li>
      ))}
    </ul>
  );
}

type View = 'home' | 'sup' | 'liq' | 'routes' | { route: string };

/** mode "admin": todos los reportes + botones "Reportes del supervisor" y "Rutas supervisadas".
 *  mode "route": los dos botones de una ruta: "Reportes de liquidada" y "Reportes de supervisada". */
export function ReportsHub({ items, mode }: { items: FeedItem[] | null; mode: 'admin' | 'route' | 'list' }) {
  const { t, lang } = useT();
  const [view, setView] = useState<View>('home');
  const [open, setOpen] = useState<FeedItem | null>(null);
  const sup = useMemo(() => (items ?? []).filter((x) => x.kind === 'supervision'), [items]);
  const liq = useMemo(() => (items ?? []).filter((x) => x.kind === 'liquidation'), [items]);
  const byRoute = useMemo(() => {
    const g = new Map<string, { id: string; name: string; n: number; last: FeedItem }>();
    for (const x of sup) {
      const cur = g.get(x.route_id);
      if (!cur) g.set(x.route_id, { id: x.route_id, name: x.route, n: 1, last: x });
      else { cur.n += 1; if (x.at > cur.last.at) cur.last = x; }
    }
    return [...g.values()].sort((a, b) => (a.last.at < b.last.at ? 1 : -1));
  }, [sup]);

  useScrollMemory(open ? `o${open.id}` : typeof view === 'string' ? view : `r${view.route}`);
  if (open) return <Detail it={open} onBack={() => setOpen(null)} />;
  if (mode === 'list') return <ReportsFeed items={items} onOpen={setOpen} />;
  const back = <button type="button" onClick={() => setView('home')} className={`${ui.btnGhost} !py-2 text-sm`}>← {t('common.back')}</button>;

  if (view === 'sup') return <div className="space-y-3">{back}<h2 className="text-lg font-extrabold">{mode === 'admin' ? t('rep.supTitle') : t('rep.supRep')}</h2><ReportsFeed items={sup} onOpen={setOpen} /></div>;
  if (view === 'liq') return <div className="space-y-3">{back}<h2 className="text-lg font-extrabold">{t('rep.liqRep')}</h2><ReportsFeed items={liq} onOpen={setOpen} /></div>;
  if (view === 'routes') {
    return (
      <div className="space-y-3">
        {back}
        <h2 className="text-lg font-extrabold">{t('rep.routesSup')}</h2>
        {byRoute.length === 0 ? <Card><p className={`text-sm ${ui.muted}`}>{t('rep.none')}</p></Card> : (
          <ul className="space-y-2">
            {byRoute.map((r) => (
              <li key={r.id}>
                <button type="button" onClick={() => setView({ route: r.id })} className="w-full text-start cursor-pointer">
                  <Card className="space-y-0.5 transition hover:shadow-md">
                    <p className="font-bold">🛵 {r.name}</p>
                    <p className={`text-xs ${ui.muted}`}>{t('rep.nReports', { n: r.n })} · {r.last.who ? t('rep.bySup', { name: r.last.who }) : '—'} · {new Date(r.last.at).toLocaleString(lang, { dateStyle: 'medium', timeStyle: 'short' })}</p>
                  </Card>
                </button>
              </li>
            ))}
          </ul>
        )}
      </div>
    );
  }
  if (typeof view === 'object') {
    const name = byRoute.find((r) => r.id === view.route)?.name ?? '';
    return <div className="space-y-3"><button type="button" onClick={() => setView('routes')} className={`${ui.btnGhost} !py-2 text-sm`}>← {t('common.back')}</button><h2 className="text-lg font-extrabold">🛵 {name}</h2><ReportsFeed items={sup.filter((x) => x.route_id === view.route)} onOpen={setOpen} /></div>;
  }

  return (
    <div className="space-y-4">
      <div className="grid max-w-xl grid-cols-2 gap-3">
        {mode === 'admin' ? (
          <>
            <MenuTile icon="receipt" label={t('rep.supTitle')} tone="blue" onClick={() => setView('sup')} />
            <MenuTile icon="pin" label={t('rep.routesSup')} tone="plain" onClick={() => setView('routes')} />
          </>
        ) : (
          <>
            <MenuTile icon="refresh" label={t('rep.liqRep')} tone="amber" onClick={() => setView('liq')} />
            <MenuTile icon="receipt" label={t('rep.supRep')} tone="blue" onClick={() => setView('sup')} />
          </>
        )}
      </div>
      {mode === 'admin' && (
        <>
          <h2 className="text-lg font-extrabold">{t('rep.all')}{items ? ` · ${items.length}` : ''}</h2>
          <ReportsFeed items={items} onOpen={setOpen} />
        </>
      )}
    </div>
  );
}
