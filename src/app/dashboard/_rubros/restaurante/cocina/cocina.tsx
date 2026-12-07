'use client';
import { pushNotify } from '../../../../push-client';
import { copyText, publicUrl } from '../../../../copy';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { supabase, rpc } from '../../../../../lib/supabase';
import { Card } from '../../../_nucleo/interfaz/shell';
import { ui } from '../../../../site-header';
import { useSync } from '../../../_nucleo/datos/sync';
import { useT } from '../../../../i18n';
import type { DictKey } from '../../../../i18n/es';
import { useOrgServices } from '../../../_nucleo/organizacion/org-services';
import { useLive } from '../../../_nucleo/datos/live';
import { SkuTag } from '../../../_nucleo/interfaz/sku-tag';
import { Loading } from '../../../_nucleo/interfaz/fit';
import { Sheet } from '../../../_nucleo/interfaz/sheet';
import { KItem, kitchenHead, kitchenSort, packs, printComanda } from './comanda';

export function KitchenScreen() {
  const { t, lang } = useT();
  const [branches, setBranches] = useState<{ id: string; name: string }[] | null>(null);
  const [branchId, setBranchId] = useState('');
  const [items, setItems] = useState<KItem[]>([]);
  const [now, setNow] = useState(0);
  // Platos agotados: los marca la cocina (o el encargado) con su permiso
  const [canSoldOut, setCanSoldOut] = useState(false);
  const [menuOpen, setMenuOpen] = useState(false);
  const [menu, setMenu] = useState<{ id: string; name: string; sold_out: boolean; station: string | null }[] | null>(null);
  const [menuErr, setMenuErr] = useState('');
  // Cocina y bar por separado: cada pantalla puede ver solo lo suyo
  const [station, setStation] = useState<'all' | 'cocina' | 'bar'>(() => {
    try { const v = localStorage.getItem('vx_station'); return v === 'cocina' || v === 'bar' ? v : 'all'; } catch { return 'all'; }
  });
  const pickStation = (v: 'all' | 'cocina' | 'bar') => { setStation(v); try { localStorage.setItem('vx_station', v); } catch { /* */ } };
  // Pedidos para mesa o para llevar (mostrador, tienda y delivery)
  const [kind, setKind] = useState<'all' | 'table' | 'togo'>('all');
  // Comanda impresa: en este equipo se puede imprimir sola cada vez que entra un pedido
  const [autoPrint, setAutoPrint] = useState(() => { try { return localStorage.getItem('vx_autoprint') === '1'; } catch { return false; } });
  const printed = useRef<Map<string, string> | null>(null);
  const rail = useRef<HTMLDivElement>(null);
  // Pantalla de pedidos listos (TV): la abre el encargado
  const svcK = useOrgServices();
  const [screen, setScreen] = useState<string | null>(null);
  const [screenErr, setScreenErr] = useState(false);
  const [screenCopied, setScreenCopied] = useState<'ok' | 'no' | null>(null);
  const openScreen = async () => {
    try { setScreen(await rpc<string>('ready_screen_info', { p_branch: branchId, p_regenerate: false })); } catch { setScreenErr(true); }
  };

  useEffect(() => {
    // Dueño/supervisor: sus sucursales de venta. Cocina: las de su membresía (no vende).
    (async () => {
      const sell = await rpc<{ id: string; name: string }[]>('seller_branches').catch(() => []);
      const { data } = await supabase.from('memberships').select('branch_id, branches(name)').eq('is_active', true).is('deleted_at', null);
      const mine = (data ?? []).filter((m) => m.branch_id)
        .map((m) => ({ id: m.branch_id as string, name: ((m.branches as unknown as { name: string } | null)?.name) ?? '' }));
      const list = Array.from(new Map([...(sell ?? []), ...mine].map((b) => [b.id, { id: b.id, name: b.name }])).values());
      setBranches(list);
      if (list.length) setBranchId(list[0].id);
    })();
  }, []);

  const load = useCallback(async () => {
    if (!branchId) return;
    try {
      const q = (await rpc<KItem[]>('get_kitchen_queue', { p_branch: branchId, p_station: null })) ?? [];
      let codes = new Map<string, string>();
      try {
        const c = q.length ? await rpc<{ item_id: string; sku: string }[]>('kitchen_item_codes', { p_branch: branchId, p_items: q.map((x) => x.item_id) }) : [];
        codes = new Map((c ?? []).map((x) => [x.item_id, x.sku]));
      } catch { /* sin códigos: la cocina sigue igual */ }
      setItems(q.map((x) => ({ ...x, sku: codes.get(x.item_id) ?? null })));
    } catch { /* */ }
    setNow(Date.now());
  }, [branchId]);
  useEffect(() => {
    load();
  }, [load]);
  useSync(load, 0);
  useLive('tables', load, true, true);
  // Red de seguridad: si la conexión en vivo se duerme (celular o tablet de cocina), igual se pide cada 6 s con la pantalla visible
  useEffect(() => {
    const id = setInterval(() => { if (document.visibilityState === 'visible' && navigator.onLine) void load(); }, 6000);
    return () => clearInterval(id);
  }, [load]);
  // Los minutos de espera avanzan solos
  useEffect(() => { const id = setInterval(() => setNow(Date.now()), 30_000); return () => clearInterval(id); }, []);

  // Comandas automáticas: imprime solo lo que entra nuevo (lo que ya estaba al abrir la pantalla no se reimprime)
  useEffect(() => {
    if (!branchId) return;
    const seen = printed.current;
    if (seen === null) { printed.current = new Map(items.map((i) => [i.item_id, i.kitchen_status])); return; }
    const fresh = items.filter((i) => !seen.has(i.item_id) && i.kitchen_status === 'pending');
    // Anulado: lo que cocina ya tenía y ahora se anuló (sale su comanda de anulación)
    const voided = items.filter((i) => i.kitchen_status === 'cancelled' && seen.get(i.item_id) !== 'cancelled' && seen.has(i.item_id));
    items.forEach((i) => seen.set(i.item_id, i.kitchen_status));
    if (!autoPrint) return;
    const byOrder = (list: KItem[]) => { const m = new Map<string, KItem[]>(); list.forEach((i) => m.set(i.order_id, [...(m.get(i.order_id) ?? []), i])); return m; };
    byOrder(fresh).forEach((g) => printComanda(g, t, lang, items.some((x) => x.order_id === g[0].order_id && !fresh.includes(x))));
    byOrder(voided).forEach((g) => printComanda(g, t, lang, false, true));
  }, [items]); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => { printed.current = null; }, [branchId]);

  useEffect(() => {
    if (!branchId) return;
    rpc<Record<string, boolean>>('my_permissions', { p_branch: branchId }).then((p) => setCanSoldOut(!!p?.['kitchen.sold_out'])).catch(() => setCanSoldOut(false));
  }, [branchId]);
  const loadMenu = useCallback(async () => {
    if (!branchId) return;
    try { setMenu((await rpc<{ id: string; name: string; sold_out: boolean; station: string | null }[]>('kitchen_menu', { p_branch: branchId })) ?? []); } catch { setMenu([]); }
  }, [branchId]);
  useEffect(() => { if (menuOpen) loadMenu(); }, [menuOpen, loadMenu]);
  const toggleSoldOut = async (p: { id: string; sold_out: boolean }) => {
    setMenuErr('');
    // Cambia en pantalla al instante; si el servidor no lo acepta, vuelve atrás
    setMenu((m) => (m ?? []).map((x) => (x.id === p.id ? { ...x, sold_out: !p.sold_out } : x)));
    try { await rpc('set_product_sold_out', { p_product: p.id, p_value: !p.sold_out }); }
    catch (e) {
      setMenu((m) => (m ?? []).map((x) => (x.id === p.id ? { ...x, sold_out: p.sold_out } : x)));
      setMenuErr((e as Error).message.includes('PERM_DENIED') ? t('err.permDenied') : t('err.generic'));
    }
  };

  const move = async (it: KItem) => {
    if (it.kitchen_status === 'cancelled') return;
    const next = it.kitchen_status === 'pending' ? 'preparing' : it.kitchen_status === 'preparing' ? 'ready' : 'served';
    try {
      await rpc('set_kitchen_item_status', { p_item: it.item_id, p_status: next });
      // Plato listo: aviso al celular del mesero (o a caja si es para llevar y ya está todo)
      if (next === 'ready') pushNotify(it.order_id, 'ready');
      await load();
    } catch { /* */ }
  };

  const hasBar = items.some((i) => i.station === 'bar');
  // Agrupa por pedido (mesa / para llevar)
  const groups = useMemo(() => {
    const m = new Map<string, KItem[]>();
    items.filter((i) => station === 'all' || !hasBar || i.station === station)
      .filter((i) => kind === 'all' || (kind === 'table') === !packs(i))
      .forEach((i) => m.set(i.order_id, [...(m.get(i.order_id) ?? []), i]));
    return Array.from(m.values()).map(kitchenSort);
  }, [items, station, hasBar, kind]);
  const nTable = new Set(items.filter((i) => !packs(i)).map((i) => i.order_id)).size;
  const nTogo = new Set(items.filter((i) => packs(i)).map((i) => i.order_id)).size;

  if (branches === null) return <Loading />;

  return (
    <div className="space-y-5">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div>
          <h1 className="text-xl font-extrabold sm:text-2xl">🔥 {t('rest.kitchen')}</h1>
          <p className={`text-sm ${ui.muted}`}>{t('rest.kitchenSubtitle', { n: items.filter((i) => i.kitchen_status !== 'cancelled').length })}</p>
        </div>
        <div className="flex flex-wrap gap-2 max-sm:w-full">
          {branches.length > 1 && (
            <select value={branchId} onChange={(e) => setBranchId(e.target.value)} className={`${ui.input} !w-auto max-sm:!w-full`}>
              {branches.map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}
            </select>
          )}
          {canSoldOut && <button type="button" onClick={() => setMenuOpen(!menuOpen)} aria-expanded={menuOpen} className={`${ui.btnGhost} max-sm:w-full`}>🚫 {t('rest.soldOutTitle')}{menu && menu.some((x) => x.sold_out) ? ` (${menu.filter((x) => x.sold_out).length})` : ''}</button>}
          <button type="button" aria-pressed={autoPrint} onClick={() => { const v = !autoPrint; setAutoPrint(v); try { localStorage.setItem('vx_autoprint', v ? '1' : '0'); } catch { /* */ } }}
            className={`${autoPrint ? ui.btnPrimary : ui.btnGhost} max-sm:w-full`}>🖨️ {autoPrint ? t('cmd.autoOn') : t('cmd.autoOff')}</button>
          {svcK?.tickets && !screenErr && <button type="button" onClick={openScreen} className={`${ui.btnGhost} max-sm:w-full`}>📺 {t('scr.button')}</button>}
        </div>
      </div>
      <div className="grid grid-cols-3 gap-2 sm:max-w-md" role="group" aria-label={t('rest.kindLabel')}>
        {(['all', 'table', 'togo'] as const).map((v) => (
          <button key={v} type="button" aria-pressed={kind === v} onClick={() => setKind(v)}
            className={`rounded-xl px-1.5 py-2 text-xs font-bold leading-tight cursor-pointer sm:text-sm ${kind === v ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
            {v === 'all' ? t('rest.st.all') : v === 'table' ? `🍽️ ${t('rest.forTable')} (${nTable})` : `🥡 ${t('rest.toGo')} (${nTogo})`}
          </button>
        ))}
      </div>
      {(hasBar || station !== 'all') && (
        <div className="grid grid-cols-3 gap-2 sm:max-w-md">
          {(['all', 'cocina', 'bar'] as const).map((v) => (
            <button key={v} type="button" aria-pressed={station === v} onClick={() => pickStation(v)}
              className={`rounded-xl px-3 py-2 text-sm font-bold cursor-pointer ${station === v ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
              {v === 'all' ? t('rest.st.all') : v === 'cocina' ? `🔥 ${t('rest.kitchen')}` : `🍹 ${t('rest.st.bar')}`}
            </button>
          ))}
        </div>
      )}
      {menuOpen && canSoldOut && (
        <Card className="space-y-3">
          <div>
            <h2 className="font-bold">🚫 {t('rest.soldOutTitle')}</h2>
            <p className={`text-xs ${ui.muted}`}>{t('rest.soldOutHint')}</p>
          </div>
          {menuErr && <p className="text-sm font-semibold text-red-600 dark:text-red-400">{menuErr}</p>}
          {menu === null ? <Loading list /> : menu.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('prod.empty')}</p> : (
            <div className="flex flex-wrap gap-2">
              {menu.map((p) => (
                <button key={p.id} type="button" onClick={() => toggleSoldOut(p)} aria-pressed={p.sold_out}
                  className={`rounded-full border px-3 py-2 text-sm font-bold cursor-pointer ${p.sold_out ? 'border-red-500 bg-red-600 text-white' : 'border-slate-300 dark:border-slate-700'}`}>
                  {p.sold_out ? `🚫 ${p.name} · ${t('rest.soldOut')}` : p.name}
                </button>
              ))}
            </div>
          )}
        </Card>
      )}
      {screen && (
        <Sheet onClose={() => setScreen(null)} label={t('pos.close')}>
          <div className="space-y-3">
            <h2 className="text-lg font-extrabold">📺 {t('scr.button')}</h2>
            <p className={`text-sm ${ui.muted}`}>{t('scr.hintTv')}</p>
            {/* Al tocarlo queda todo seleccionado, por si el navegador no deja copiar con el botón */}
            <input readOnly value={publicUrl(`/pantalla/${screen}`)} onFocus={(e) => e.currentTarget.select()} aria-label={t('scr.button')}
              className="w-full rounded-xl border border-slate-200 bg-transparent p-3 font-mono text-sm dark:border-slate-800" />
            <div className="grid grid-cols-2 gap-2">
              <button type="button" onClick={async () => { setScreenCopied(await copyText(publicUrl(`/pantalla/${screen}`)) ? 'ok' : 'no'); setTimeout(() => setScreenCopied(null), 3000); }}
                className={screenCopied === 'ok' ? `${ui.btnPrimary} !bg-emerald-600` : ui.btnGhost}>{screenCopied === 'ok' ? `✓ ${t('sh.copied')}` : t('sh.copy')}</button>
              <a href={`/pantalla/${screen}`} target="_blank" rel="noreferrer" className={`${ui.btnPrimary} text-center`}>{t('scr.open')}</a>
            </div>
            {screenCopied === 'no' && <p className="text-sm font-semibold text-amber-700 dark:text-amber-300">{t('sh.copyManual')}</p>}
          </div>
        </Sheet>
      )}
      {groups.length === 0 && <Card><p className={`text-sm ${ui.muted}`}>{t('rest.kitchenEmpty')}</p></Card>}
      {/* Pedidos en fila: entran unas 4 tarjetas a lo ancho (2 en celular) y el resto se desliza; cada tarjeta cabe en la pantalla */}
      {groups.length > 0 && (
        <div className="flex items-center justify-between gap-2">
          <p className={`text-xs font-semibold ${ui.muted}`}>{groups.length === 1 ? t('rest.kitchenOrders1') : t('rest.kitchenOrders', { n: groups.length })}</p>
          <div className={`gap-1.5 ${groups.length > 2 ? 'flex' : 'hidden'}`}>
            <button type="button" onClick={() => rail.current?.scrollBy({ left: -rail.current.clientWidth, behavior: 'smooth' })} aria-label={t('rest.prevOrders')}
              className="grid h-9 w-9 place-items-center rounded-lg border border-slate-300 text-lg font-bold cursor-pointer dark:border-slate-700">‹</button>
            <button type="button" onClick={() => rail.current?.scrollBy({ left: rail.current.clientWidth, behavior: 'smooth' })} aria-label={t('rest.nextOrders')}
              className="grid h-9 w-9 place-items-center rounded-lg border border-slate-300 text-lg font-bold cursor-pointer dark:border-slate-700">›</button>
          </div>
        </div>
      )}
      <div ref={rail} className="-mx-1 flex snap-x snap-mandatory items-start gap-3 overflow-x-auto overscroll-x-contain px-1 pb-2 [scrollbar-width:thin]">
        {groups.map((g) => {
          const first = g.reduce((a, b) => (a.created_at < b.created_at ? a : b));
          const mins = Math.max(0, Math.floor((now - new Date(first.created_at).getTime()) / 60000));
          const urg = mins >= 20 ? 'late' : mins >= 10 ? 'warn' : 'ok';
          const head = kitchenHead(g[0], t);
          const live = g.filter((x) => x.kitchen_status !== 'cancelled');
          const done = live.filter((x) => x.kitchen_status === 'ready').length;
          return (
            <article key={g[0].order_id} className={`flex max-h-[calc(100dvh-15rem)] min-h-64 w-full shrink-0 snap-start flex-col overflow-hidden rounded-2xl border bg-white shadow-sm sm:w-[calc(50%-0.375rem)] lg:w-[calc(33.333%-0.5rem)] xl:w-[calc(25%-0.5625rem)] dark:bg-slate-900 ${
              urg === 'late' ? 'border-red-400 dark:border-red-500/60' : urg === 'warn' ? 'border-amber-400 dark:border-amber-500/50' : 'border-slate-200 dark:border-slate-800'}`}>
              {/* Encabezado: mesa o N.º, tipo, quién lo tomó, personas, hora y tiempo de espera */}
              <header className={`flex items-start justify-between gap-3 px-4 py-3 ${
                urg === 'late' ? 'bg-red-600 text-white' : urg === 'warn' ? 'bg-amber-400 text-slate-950' : 'bg-slate-900 text-white dark:bg-slate-800'}`}>
                <div className="min-w-0">
                  <p className="text-lg font-black uppercase leading-tight tracking-wide [overflow-wrap:break-word]">{head.title}</p>
                  <span className={`mt-1 inline-block rounded-md px-1.5 py-0.5 text-[11px] font-black uppercase ${packs(g[0]) ? 'bg-white text-slate-950' : 'bg-black/25'}`}>{packs(g[0]) ? `🥡 ${t('cmd.pack')}` : `🍽️ ${t('cmd.serve')}`}</span>
                  <p className="mt-0.5 flex flex-wrap gap-x-2 text-xs font-semibold opacity-90">
                    <span>{g[0].order_type === 'delivery' ? '🛵' : packs(g[0]) ? '🥡' : '🍽️'} {head.type}</span>
                    {g[0].guests ? <span>· 👥 {g[0].guests}</span> : null}
                    {g[0].waiter ? <span className="truncate">· 👤 {g[0].waiter}</span> : null}
                    <span>· {new Date(g[0].order_at ?? first.created_at).toLocaleTimeString(lang, { hour: '2-digit', minute: '2-digit' })}</span>
                  </p>
                </div>
                <div className="flex shrink-0 items-center gap-1.5">
                  <span className="rounded-lg bg-black/20 px-2 py-1 text-sm font-extrabold tabular-nums">⏱ {mins}′</span>
                  <button type="button" onClick={() => printComanda(g, t, lang)} aria-label={t('cmd.print')} title={t('cmd.print')}
                    className="grid h-8 w-8 place-items-center rounded-lg bg-white/15 cursor-pointer hover:bg-white/25">🖨️</button>
                </div>
              </header>

              {g[0].order_notes && (
                <p className="border-b border-red-200 bg-red-50 px-4 py-2 text-sm font-bold text-red-700 dark:border-red-500/30 dark:bg-red-500/10 dark:text-red-300">📝 {g[0].order_notes}</p>
              )}

              {/* Platos: agrupados por tiempo (entrada, fondo, postre); cada uno avanza al tocarlo */}
              <ul className="min-h-0 flex-1 divide-y divide-slate-100 overflow-y-auto overscroll-contain dark:divide-slate-800">
                {g.map((it, k) => (
                  <li key={it.item_id}>
                    {it.course && it.course !== g[k - 1]?.course && (
                      <p className="bg-violet-50 px-4 py-1 text-[11px] font-extrabold uppercase tracking-wider text-violet-700 dark:bg-violet-500/10 dark:text-violet-300">{t(`crs.c${it.course}` as DictKey)}</p>
                    )}
                    {it.kitchen_status === 'cancelled' ? (
                      <div className="w-full border-s-4 border-red-600 bg-red-50 px-3 py-2.5 dark:bg-red-500/10">
                        <span className="flex items-start gap-3">
                          <span className="grid h-9 min-w-9 shrink-0 place-items-center rounded-lg bg-red-600 px-1.5 text-lg font-black tabular-nums text-white">{Number(it.qty)}</span>
                          <span className="min-w-0 flex-1 [overflow-wrap:break-word]">
                            <span className="block text-sm font-bold leading-snug text-red-700 line-through decoration-2 dark:text-red-300">{it.description}</span>
                            {it.cancelled_at && <span className="block text-xs font-semibold text-red-700 dark:text-red-300">{new Date(it.cancelled_at).toLocaleTimeString(lang, { hour: '2-digit', minute: '2-digit' })}</span>}
                          </span>
                        </span>
                        <span className="mt-1.5 flex justify-end ps-12">
                          <span className="whitespace-nowrap rounded-lg bg-red-600 px-2 py-1 text-xs font-black uppercase text-white">🚫 {t('cmd.voided')}</span>
                        </span>
                      </div>
                    ) : (
                    <button type="button" onClick={() => move(it)}
                      className={`block w-full border-s-4 px-3 py-2.5 text-left transition cursor-pointer hover:bg-slate-50 dark:hover:bg-slate-800/60 ${
                        it.kitchen_status === 'ready' ? 'border-emerald-500 bg-emerald-50/60 dark:bg-emerald-500/10'
                          : it.kitchen_status === 'preparing' ? 'border-blue-500' : 'border-amber-400'}`}>
                      <span className="flex items-start gap-3">
                        <span className={`grid h-9 min-w-9 shrink-0 place-items-center rounded-lg px-1.5 text-lg font-black tabular-nums ${
                          it.kitchen_status === 'ready' ? 'bg-emerald-600 text-white' : 'bg-slate-900 text-white dark:bg-slate-700'}`}>{Number(it.qty)}</span>
                        <span className="min-w-0 flex-1 [overflow-wrap:break-word]">
                          <span className={`block text-sm font-bold leading-snug ${it.kitchen_status === 'ready' ? 'line-through decoration-2 opacity-60' : ''}`}>
                            {station === 'all' && it.station === 'bar' ? '🍹 ' : ''}{it.description}
                          </span>
                          {(it.notes || it.modifiers) && <span className="mt-0.5 block text-sm font-semibold text-red-700 dark:text-red-300">↳ {[it.modifiers, it.notes].filter(Boolean).join(' · ')}</span>}
                        </span>
                      </span>
                      <span className="mt-1.5 flex items-center justify-between gap-2 ps-12">
                        <span className="flex min-w-0 flex-wrap items-center gap-x-2 gap-y-0.5">
                          <SkuTag sku={it.sku} />
                          {!it.station && <span className="whitespace-nowrap text-[10px] font-semibold uppercase tracking-wide text-slate-500 dark:text-slate-400">{t('rest.direct')}</span>}
                        </span>
                        <span className={`shrink-0 whitespace-nowrap rounded-lg px-2.5 py-1 text-xs font-bold ${
                          it.kitchen_status === 'ready' ? 'bg-emerald-600 text-white' : it.kitchen_status === 'preparing' ? 'bg-blue-600 text-white' : 'border border-amber-400 text-amber-700 dark:text-amber-300'}`}>
                          {t(`rest.next.${it.kitchen_status}` as DictKey)} →
                        </span>
                      </span>
                    </button>
                    )}
                  </li>
                ))}
              </ul>

              {/* Avance del pedido */}
              <footer className="flex items-center gap-3 border-t border-slate-100 px-4 py-2 dark:border-slate-800">
                <span className="h-1.5 flex-1 overflow-hidden rounded-full bg-slate-200 dark:bg-slate-700">
                  <span className="block h-full rounded-full bg-emerald-500 transition-all" style={{ width: `${live.length ? (done / live.length) * 100 : 0}%` }} />
                </span>
                <span className={`text-xs font-bold tabular-nums ${ui.muted}`}>{t('cmd.progress', { done, n: live.length })}</span>
              </footer>
            </article>
          );
        })}
      </div>
    </div>
  );
}
