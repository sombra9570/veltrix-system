'use client';
import { pushNotify } from '../../../push-client';
import { copyText, publicUrl } from '../../../copy';
import { markSentHere } from './service-alerts';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { supabase, rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useSync } from '../../_nucleo/datos/sync';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { money, parseAmount } from '../../_nucleo/datos/format';
import { QrRequests, TableQrCard } from './table-qr';
import { ModsPicker, modsError, pickedKey, type Mod, type Picked } from './mods';
import { ReservationsPanel } from './reservations';
import { useOrgServices } from '../../_nucleo/organizacion/org-services';
import { DeliverySetup } from '../delivery/delivery';
import { useLive } from '../../_nucleo/datos/live';
import { SkuTag } from '../../_nucleo/interfaz/sku-tag';
import { IconClose } from '../../../icons';
import { Loading } from '../../_nucleo/interfaz/fit';
import { Sheet } from '../../_nucleo/interfaz/sheet';
import { useDesk, useScrollMemory } from '../../_nucleo/datos/scroll-memory';
import { useNotice } from '../../_nucleo/datos/notice';

type Branch = { id: string; name: string; company: string; currency: string };
type Table = {
  id: string; name: string; seats: number; area: string | null; active: boolean;
  order_id: string | null; guests: number | null; opened_at: string | null; waiter: string | null; mine?: boolean;
  total: number; ready: number; cooking: number;
  reservation?: { id: string; at: string; name: string; guests: number } | null;
};
type Item = { id: string; description: string; qty: number; price: number; total: number; notes: string | null; kitchen: string | null; course?: number | null; held?: boolean };
type Customer = { id: string; name: string; phone: string | null; visits: number };
type Order = { id: string; status: string; guests: number | null; currency: string; table: string; items: Item[]; courses?: boolean; customer?: Customer | null };
type Product = { id: string; name: string; price: number; type: string; stock: number | null; sku: string; sold_out?: boolean; left?: number | null; mods?: Mod[] };
type Line = { product: Product; qty: number; notes: string; opts?: Picked | null };

const okBox = 'border-emerald-300 bg-emerald-50 text-emerald-700 dark:border-emerald-500/30 dark:bg-emerald-500/10 dark:text-emerald-300';
const errBox = 'border-red-300 bg-red-50 text-red-700 dark:border-red-500/30 dark:bg-red-500/10 dark:text-red-400';
const statusPill: Record<string, string> = {
  pending: 'bg-amber-50 text-amber-700 dark:bg-amber-500/10 dark:text-amber-300',
  preparing: 'bg-blue-50 text-blue-700 dark:bg-blue-500/10 dark:text-blue-300',
  ready: 'bg-emerald-50 text-emerald-700 dark:bg-emerald-500/10 dark:text-emerald-300',
  served: 'bg-slate-100 text-slate-600 dark:bg-slate-800 dark:text-slate-300',
};

/** Errores del servidor del restaurante en palabras para quien atiende */
function restError(m: string, t: (k: DictKey, v?: Record<string, string | number>) => string) {
  const sold = m.match(/SOLD_OUT:(.+?)(?:$|\n|")/);
  if (sold) return t('rest.soldOutErr', { name: sold[1].trim() });
  const opt = modsError(m, t);
  if (opt) return opt;
  if (m.includes('TABLE_BUSY')) return t('rest.busy');
  if (m.includes('MERGE_SAME') || m.includes('MERGE_BRANCH')) return t('rest.mergeErr');
  if (m.includes('SERVICE_OFF')) return t('err.serviceOff');
  if (m.includes('PERM_DENIED') || m.includes('TABLE_NOT_YOURS')) return t('err.permDenied');
  const over = m.match(/DISCOUNT_OVER_LIMIT:([\d.]+)/);
  if (over) return t('pos.discountOver', { n: Number(over[1]) });
  return t('err.generic');
}

/** Mesas del restaurante: lo usan el mesero, el cajero y el dueño (que además configura). */
export function TablesScreen({ manage = false }: { manage?: boolean }) {
  const { t, lang } = useT();
  const [branches, setBranches] = useState<Branch[] | null>(null);
  const [branchId, setBranchId] = useState('');
  const [tables, setTables] = useState<Table[]>([]);
  const [order, setOrder] = useState<Order | null>(null);
  const [setup, setSetup] = useState(false);
  const [msg, setMsg] = useNotice();
  // Mesa libre que se está por abrir: se elige cuántas personas (sin la ventanita del navegador)
  const [opening, setOpening] = useState<Table | null>(null);
  const [guestsOther, setGuestsOther] = useState('');
  // Lo que esta persona puede hacer en las mesas (según sus permisos)
  const [perms, setPerms] = useState<Record<string, boolean>>({});

  useEffect(() => {
    rpc<Branch[]>('seller_branches').then((b) => { setBranches(b ?? []); if (b?.length) setBranchId(b[0].id); }).catch(() => setBranches([]));
  }, []);
  useEffect(() => {
    if (!branchId) return;
    rpc<Record<string, boolean>>('my_permissions', { p_branch: branchId }).then((p) => setPerms(p ?? {})).catch(() => setPerms({}));
  }, [branchId]);
  const branch = branches?.find((b) => b.id === branchId);
  const fmt = (n: number) => money(Number(n), branch?.currency ?? 'USD', lang);
  const flash = (ok: boolean, text: string) => { setMsg({ ok, text }); setTimeout(() => setMsg(null), 5000); };

  const loadBoard = useCallback(async () => {
    if (!branchId) return;
    try { setTables(await rpc<Table[]>('tables_board', { p_branch: branchId }) ?? []); } catch { /* sin conexión */ }
  }, [branchId]);
  const loadOrder = useCallback(async (id: string) => {
    try { setOrder(await rpc<Order>('table_order', { p_order: id })); } catch { setOrder(null); }
  }, []);

  useEffect(() => {
    loadBoard();
  }, [loadBoard]);
  // Mesas en vivo, pero solo con la pantalla visible
  useSync(() => { loadBoard(); if (order?.id) loadOrder(order.id); }, 0);
  useLive('tables', () => { loadBoard(); if (order?.id) loadOrder(order.id); });

  // En celular la comanda reemplaza al tablero: empieza arriba y al cerrarla se vuelve a la misma altura
  const desk = useDesk();
  useScrollMemory(!desk && order ? `o${order.id}` : 'board');

  const openTable = async (tb: Table) => {
    if (tb.order_id) {
      try { await loadOrder(tb.order_id); } catch { flash(false, t('err.generic')); }
      return;
    }
    setGuestsOther('');
    setOpening(tb);
  };
  // Reservas del día (se abre desde el encabezado), si el administrador encendió el servicio
  const [resOpen, setResOpen] = useState(false);
  const svc = useOrgServices();
  const seatReservation = async (tableId: string, guests: number) => {
    try {
      const id = await rpc<string>('open_table_order', { p_table: tableId, p_guests: guests });
      await loadOrder(id);
      await loadBoard();
    } catch (e) { flash(false, restError((e as Error).message, t)); }
  };
  const confirmOpen = async (guests: number | null) => {
    const tb = opening;
    setOpening(null);
    if (!tb) return;
    try {
      const id = await rpc<string>('open_table_order', { p_table: tb.id, p_guests: guests });
      await loadOrder(id);
      await loadBoard();
    } catch (e) { flash(false, restError((e as Error).message, t)); }
  };

  if (branches === null) return <Loading />;
  if (branches.length === 0) return <Card><p className={`text-sm ${ui.muted}`}>{t('pos.noBranches')}</p></Card>;

  const areas = Array.from(new Set(tables.filter((x) => x.active).map((x) => x.area ?? '')));
  const openTb = order ? tables.find((x) => x.order_id === order.id) : undefined;
  // Mesa abierta por otro mozo sin permiso para atenderla: se ve, pero no se toca
  const readOnly = !!openTb && openTb.mine === false && !perms['tables.others'];

  return (
    <div className="space-y-5">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div className="min-w-0">
          <h1 className="text-xl font-extrabold sm:text-2xl">🍽️ {t('rest.title')}</h1>
          <p className={`text-sm ${ui.muted}`}>{t('rest.subtitle', { n: tables.filter((x) => x.order_id).length, total: tables.filter((x) => x.active).length })}</p>
        </div>
        <div className="flex flex-wrap gap-2 max-sm:w-full">
          {branches.length > 1 && (
            <select value={branchId} onChange={(e) => { setBranchId(e.target.value); setOrder(null); }} className={`${ui.input} !w-auto max-sm:!w-full`}>
              {branches.map((b) => <option key={b.id} value={b.id}>{b.company} · {b.name}</option>)}
            </select>
          )}
          {svc?.reservations && <button type="button" onClick={() => setResOpen(!resOpen)} aria-expanded={resOpen} className={`${ui.btnGhost} max-sm:flex-1`}>📅 {t('res.title')}</button>}
          {manage && <button type="button" onClick={() => setSetup(!setup)} className={`${ui.btnGhost} max-sm:flex-1`}>⚙️ {t('rest.setup')}</button>}
        </div>
      </div>

      {msg && <p className={`rounded-xl border p-3 text-sm font-semibold ${msg.ok ? okBox : errBox}`}>{msg.text}</p>}

      {resOpen && svc?.reservations && <ReservationsPanel branchId={branchId} tables={tables} onSeat={seatReservation} flash={flash} />}

      {manage && setup && <SetupPanel branchId={branchId} tables={tables} onChanged={loadBoard} flash={flash} />}

      {svc?.qr_menu && <QrRequests branchId={branchId} currency={branch?.currency ?? 'USD'} onChanged={loadBoard} flash={flash} />}
      {/* El delivery tiene su propio panel (menú 🛵 Delivery) */}

      {tables.filter((x) => x.active).length === 0 && !setup && (
        <Card><p className={`text-sm ${ui.muted}`}>{manage ? t('rest.noTablesOwner') : t('rest.noTables')}</p></Card>
      )}

      <div className="grid gap-5 desk:grid-cols-5">
        <div className={`min-w-0 space-y-4 desk:col-span-3 ${order ? 'notdesk:hidden' : ''}`}>
          {areas.map((area) => (
            <div key={area}>
              {area && <p className={`mb-2 text-xs font-bold uppercase tracking-wide ${ui.muted}`}>{area}</p>}
              <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 xl:grid-cols-4">
                {tables.filter((x) => x.active && (x.area ?? '') === area).map((tb) => (
                  <button key={tb.id} type="button" onClick={() => openTable(tb)}
                    className={`flex min-h-28 flex-col justify-between rounded-2xl border-2 p-3 text-left transition cursor-pointer ${
                      tb.order_id
                        ? 'border-blue-500 bg-blue-50 dark:bg-blue-500/10'
                        : 'border-emerald-400/60 bg-white dark:bg-slate-900'
                    } ${order?.id && order.id === tb.order_id ? 'ring-4 ring-blue-500/30' : ''}`}>
                    <span className="flex items-start justify-between gap-1">
                      <span className="font-extrabold">{tb.name}</span>
                      <span className={`text-xs ${ui.muted}`}>👤 {tb.guests ?? tb.seats}</span>
                    </span>
                    {tb.order_id ? (
                      <span>
                        <span className="block text-lg font-extrabold">{fmt(tb.total)}</span>
                        <span className="flex flex-wrap gap-1 text-xs font-bold">
                          {tb.cooking > 0 && <span className="rounded-full bg-amber-100 px-1.5 text-amber-800 dark:bg-amber-500/20 dark:text-amber-200">🔥 {tb.cooking}</span>}
                          {tb.ready > 0 && <span className="rounded-full bg-emerald-100 px-1.5 text-emerald-800 dark:bg-emerald-500/20 dark:text-emerald-200">✅ {tb.ready}</span>}
                          {tb.waiter && <span className={`truncate font-normal ${ui.muted}`}>{tb.waiter}</span>}
                        </span>
                      </span>
                    ) : tb.reservation ? (
                      <span className="block min-w-0">
                        <span className="block text-sm font-bold text-blue-700 dark:text-blue-300">📅 {new Date(tb.reservation.at).toLocaleTimeString(lang, { hour: '2-digit', minute: '2-digit' })}</span>
                        <span className={`block truncate text-xs ${ui.muted}`}>{tb.reservation.name} · 👤 {tb.reservation.guests}</span>
                      </span>
                    ) : (
                      <span className="text-sm font-semibold text-emerald-600 dark:text-emerald-400">{t('rest.free')}</span>
                    )}
                  </button>
                ))}
              </div>
            </div>
          ))}
        </div>

        {order && (
          <div className="min-w-0 desk:col-span-2">
            <OrderPanel order={order} branchId={branchId} fmt={fmt} perms={perms} readOnly={readOnly} owner={openTb?.waiter ?? ''}
              freeTables={tables.filter((x) => x.active && !x.order_id)}
              busyTables={tables.filter((x) => x.active && x.order_id && x.order_id !== order.id)}
              onClose={() => setOrder(null)}
              onChanged={async () => { await loadOrder(order.id); await loadBoard(); }}
              onClosed={async (total) => { flash(true, t('rest.sentToCash', { amount: fmt(total) })); setOrder(null); await loadBoard(); }}
              onReleased={async () => { flash(true, t('rest.released')); setOrder(null); await loadBoard(); }}
              flash={flash} />
          </div>
        )}
      </div>

      {/* Abrir mesa: cuántas personas */}
      {opening && (
        <Sheet onClose={() => setOpening(null)} label={t('pos.close')}>
          <div className="space-y-4">
            <div>
              <h2 className="text-lg font-extrabold">{opening.name}</h2>
              <p className={`text-sm ${ui.muted}`}>{t('rest.guestsPrompt')}</p>
            </div>
            <div className="grid grid-cols-4 gap-2">
              {[1, 2, 3, 4, 5, 6, 7, 8].map((n) => (
                <button key={n} type="button" onClick={() => confirmOpen(n)}
                  className={`${ui.btnGhost} !min-h-14 !px-0 text-lg font-extrabold ${n === Math.min(2, opening.seats) ? '!border-blue-500 !text-blue-600 dark:!text-blue-300' : ''}`}>{n}</button>
              ))}
            </div>
            <form onSubmit={(e) => { e.preventDefault(); const n = parseInt(guestsOther, 10); confirmOpen(n > 0 ? n : null); }} className="flex gap-2">
              <input inputMode="numeric" value={guestsOther} onChange={(e) => setGuestsOther(e.target.value.replace(/\D/g, '').slice(0, 3))} placeholder="9+" className={ui.input} />
              <button type="submit" className={`${ui.btnPrimary} shrink-0`}>{t('rest.open')}</button>
            </form>
          </div>
        </Sheet>
      )}
    </div>
  );
}

/* ---------- Comanda de una mesa ---------- */
function OrderPanel({ order, branchId, fmt, perms, readOnly, owner, freeTables, busyTables, onClose, onChanged, onClosed, onReleased, flash }: {
  order: Order; branchId: string; fmt: (n: number) => string;
  perms: Record<string, boolean>; readOnly: boolean; owner: string; freeTables: Table[]; busyTables: Table[];
  onClose: () => void; onChanged: () => Promise<void>; onClosed: (total: number) => Promise<void>; onReleased: () => Promise<void>;
  flash: (ok: boolean, text: string) => void;
}) {
  const { t } = useT();
  const [catalog, setCatalog] = useState<Product[]>([]);
  const [adding, setAdding] = useState<Line[]>([]);
  const [q, setQ] = useState('');
  const [tip, setTip] = useState('');
  const [disc, setDisc] = useState('');
  const [closing, setClosing] = useState(false);
  const [busy, setBusy] = useState(false);
  const [moving, setMoving] = useState(false);
  // Unir mesas: todo lo de esta mesa pasa a otra mesa ocupada (se confirma tocando la mesa y luego "Unir")
  const [merging, setMerging] = useState(false);
  const [mergeTo, setMergeTo] = useState<Table | null>(null);
  // Historial del pedido: quién envió, empezó, marcó listo, sirvió o anuló cada plato
  const [history, setHistory] = useState<{ at: string; event: string; description: string; qty: number; by: string | null; from_table: string | null }[] | null>(null);
  // Servicios del restaurante encendidos por el administrador
  const svc = useOrgServices();
  // Separar cuenta: se marcan los platos que se cobran aparte
  const [splitting, setSplitting] = useState(false);
  const [picked, setPicked] = useState<string[]>([]);
  // Anular un plato ya enviado: se confirma tocando dos veces (sin ventanitas del navegador)
  const [voidAsk, setVoidAsk] = useState<string | null>(null);
  // Cancelar el pedido y liberar la mesa (el cliente se arrepintió o se fue): se confirma en la misma tarjeta
  const [releaseAsk, setReleaseAsk] = useState(false);
  // Identificador del envío a cocina: si se reintenta tras un corte de señal, el servidor no repite los platos
  const sendKey = useRef<{ k: string; sig: string } | null>(null);
  const can = (k: string) => !readOnly && !!perms[k];
  // Tiempos del pedido (si el administrador los encendió): entrada, fondo, postre
  const [course, setCourse] = useState<1 | 2 | 3>(1);
  const heldCourses = [2, 3].filter((c) => order.items.some((i) => i.held && i.course === c));
  // Cliente de la mesa (clientes frecuentes)
  const [custOpen, setCustOpen] = useState(false);

  useEffect(() => {
    rpc<Product[]>('pos_catalog', { p_branch: branchId }).then((c) => setCatalog(c ?? [])).catch(() => setCatalog([]));
  }, [branchId]);
  useEffect(() => { setVoidAsk(null); setMoving(false); setSplitting(false); setPicked([]); setReleaseAsk(false); }, [order.id]);

  const list = useMemo(() => {
    const s = q.trim().toLowerCase();
    return s ? catalog.filter((p) => p.name.toLowerCase().includes(s) || (p.sku ?? '').toLowerCase().includes(s)) : catalog;
  }, [catalog, q]);

  const total = order.items.reduce((s, i) => s + Number(i.total), 0);
  const tipN = parseAmount(tip || '0');
  const pct = can('tables.discount') ? Math.min(99, Math.max(0, parseFloat(disc.replace(',', '.')) || 0)) : 0;
  const net = pct > 0 ? order.items.reduce((s, i) => s + Number(i.qty) * Math.round(Number(i.price) * (1 - pct / 100) * 100) / 100, 0) : total;

  // Plato con opciones (término, extras…): primero se eligen
  const [picking, setPicking] = useState<Product | null>(null);
  const addPicked = (p: Product, opts: Picked | null) => setAdding((a) => {
    const ex = a.find((l) => l.product.id === p.id && !l.notes && pickedKey(l.opts) === pickedKey(opts));
    return ex ? a.map((l) => (l === ex ? { ...l, qty: l.qty + 1 } : l)) : [...a, { product: p, qty: 1, notes: '', opts }];
  });
  const add = (p: Product) => (p.mods?.length ? setPicking(p) : addPicked(p, null));
  // Quita uno (del último renglón de ese producto) o todos
  const sub = (p: Product, all = false) => setAdding((a) => {
    if (all) return a.filter((l) => l.product.id !== p.id);
    const k = a.map((l) => l.product.id).lastIndexOf(p.id);
    if (k < 0) return a;
    return a.map((l, j) => (j === k ? { ...l, qty: l.qty - 1 } : l)).filter((l) => l.qty > 0);
  });
  const qtyOf = (id: string) => adding.filter((l) => l.product.id === id).reduce((n, l) => n + l.qty, 0);

  const send = async () => {
    if (!adding.length) return;
    setBusy(true);
    try {
      const items = adding.map((l) => ({ product_id: l.product.id, qty: l.qty, notes: l.notes, ...(l.opts?.ids.length ? { options: l.opts.ids } : {}), ...(order.courses ? { course } : {}) }));
      const sig = order.id + JSON.stringify(items);
      if (!sendKey.current || sendKey.current.sig !== sig) sendKey.current = { k: crypto.randomUUID(), sig };
      markSentHere(order.id);
      await rpc('add_table_items', { p_order: order.id, p_client: sendKey.current.k, p_items: items });
      sendKey.current = null;
      setAdding([]);
      await onChanged();
    } catch (e) {
      const m = (e as Error).message;
      flash(false, restError(m, t));
      // Si un plato se agotó mientras se pedía, la carta se vuelve a leer
      if (m.includes('SOLD_OUT') || m.includes('OPTIONS_')) { sendKey.current = null; rpc<Product[]>('pos_catalog', { p_branch: branchId }).then((c) => setCatalog(c ?? [])).catch(() => undefined); }
    } finally { setBusy(false); }
  };
  const act = async (fn: string, args: Record<string, unknown>) => {
    try { await rpc(fn, args); await onChanged(); } catch (e) { flash(false, restError((e as Error).message, t)); }
  };
  const moveTo = async (tb: Table) => {
    setBusy(true);
    try {
      await rpc('transfer_table', { p_order: order.id, p_table: tb.id });
      setMoving(false);
      flash(true, t('rest.transferred', { table: tb.name }));
      await onChanged();
    } catch (e) { flash(false, restError((e as Error).message, t)); } finally { setBusy(false); }
  };
  const mergeInto = async (tb: Table) => {
    if (!tb.order_id) return;
    setBusy(true);
    try {
      await rpc('merge_tables', { p_order: order.id, p_into: tb.order_id });
      setMerging(false); setMergeTo(null);
      await onReleased();
      flash(true, t('rest.merged', { from: order.table, to: tb.name }));
    } catch (e) { flash(false, restError((e as Error).message, t)); } finally { setBusy(false); }
  };
  const openHistory = async () => {
    if (history) { setHistory(null); return; }
    try { setHistory(await rpc('order_item_history', { p_order: order.id }) ?? []); } catch (e) { flash(false, restError((e as Error).message, t)); }
  };
  const canSplit = can('tables.split') && !!svc?.split;
  const live = order.items.filter((i) => i.kitchen !== 'cancelled');
  const splitSum = order.items.filter((i) => picked.includes(i.id)).reduce((s2, i) => s2 + Number(i.total), 0);
  const splitNet = pct > 0 ? order.items.filter((i) => picked.includes(i.id)).reduce((s2, i) => s2 + Number(i.qty) * Math.round(Number(i.price) * (1 - pct / 100) * 100) / 100, 0) : splitSum;
  const splitSend = async () => {
    if (!picked.length) return;
    if (Number.isNaN(tipN) || tipN < 0) return flash(false, t('cash.invalidAmount'));
    setBusy(true);
    try {
      await rpc('close_table_split', { p_order: order.id, p_items: picked, p_tip: tipN, p_discount: pct });
      flash(true, t('rest.splitSent', { amount: fmt(splitNet + tipN) }));
      setSplitting(false); setPicked([]); setTip(''); setDisc('');
      await onChanged();
    } catch (e) {
      const m = (e as Error).message;
      flash(false, m.includes('SPLIT_ALL') ? t('rest.splitAll') : restError(m, t));
    } finally { setBusy(false); }
  };
  const release = async () => {
    setBusy(true);
    try {
      await rpc('release_table', { p_order: order.id });
      await onReleased();
    } catch (e) {
      flash(false, restError((e as Error).message, t));
      setReleaseAsk(false);
    } finally { setBusy(false); }
  };
  const close = async () => {
    if (Number.isNaN(tipN) || tipN < 0) return flash(false, t('cash.invalidAmount'));
    setBusy(true);
    try {
      await rpc('close_table', pct > 0 ? { p_order: order.id, p_tip: tipN, p_discount: pct } : { p_order: order.id, p_tip: tipN });
      await onClosed(net + tipN);
    } catch (e) {
      flash(false, restError((e as Error).message, t));
    } finally { setBusy(false); }
  };

  return (
    <Card className="space-y-4 desk:sticky desk:top-24">
      {picking && (
        <ModsPicker name={picking.name} price={Number(picking.price)} mods={picking.mods ?? []} fmt={fmt}
          onClose={() => setPicking(null)} onPick={(o) => { addPicked(picking, o); setPicking(null); }} />
      )}
      <div className="flex items-start justify-between gap-3">
        <div className="min-w-0">
          <h2 className="truncate text-lg font-extrabold">{order.table}</h2>
          {order.guests && <p className={`text-xs ${ui.muted}`}>👤 {order.guests}</p>}
        </div>
        <div className="flex shrink-0 items-center gap-2">
          {!!perms['tables.history'] && (
            <button type="button" onClick={openHistory} aria-expanded={!!history}
              aria-label={t('rest.history')} className={`${ui.btnGhost} !min-h-9 !px-3 !py-1.5 text-xs`}>🕘<span className="max-sm:hidden"> {t('rest.history')}</span></button>
          )}
          {can('tables.merge') && busyTables.length > 0 && (
            <button type="button" onClick={() => { setMerging(!merging); setMergeTo(null); setMoving(false); }} aria-expanded={merging}
              aria-label={t('rest.merge')} className={`${ui.btnGhost} !min-h-9 !px-3 !py-1.5 text-xs`}>🔗<span className="max-sm:hidden"> {t('rest.merge')}</span></button>
          )}
          {can('tables.transfer') && (
            <button type="button" onClick={() => { setMoving(!moving); setMerging(false); }} aria-expanded={moving}
              aria-label={t('rest.transfer')} className={`${ui.btnGhost} !min-h-9 !px-3 !py-1.5 text-xs`}>🔀<span className="max-sm:hidden"> {t('rest.transfer')}</span></button>
          )}
          <button type="button" onClick={onClose} aria-label={t('pos.close')} className="grid h-9 w-9 place-items-center rounded-lg border border-slate-300 cursor-pointer dark:border-slate-700"><IconClose /></button>
        </div>
      </div>

      {readOnly && <p className="rounded-xl border border-amber-300 bg-amber-50 p-3 text-sm font-semibold text-amber-800 dark:border-amber-500/30 dark:bg-amber-500/10 dark:text-amber-300">{t('rest.notYours', { name: owner })}</p>}

      {/* Unir con otra mesa ocupada: esta cuenta pasa a la otra y esta mesa queda libre */}
      {merging && (
        <div className="space-y-2 rounded-xl border border-violet-200 bg-violet-50/50 p-3 dark:border-violet-500/20 dark:bg-violet-500/5">
          <p className="text-sm font-bold">{t('rest.mergePick', { table: order.table })}</p>
          <div className="grid grid-cols-3 gap-2">
            {busyTables.map((tb) => (
              <button key={tb.id} type="button" disabled={busy} aria-pressed={mergeTo?.id === tb.id} onClick={() => setMergeTo(tb)}
                className={`${mergeTo?.id === tb.id ? ui.btnPrimary : ui.btnGhost} !min-h-11 !px-2 text-sm font-bold`}>{tb.name}</button>
            ))}
          </div>
          {mergeTo && (
            <div className="flex flex-wrap items-center justify-end gap-2 rounded-lg bg-white p-2 text-xs dark:bg-slate-900">
              <span className="me-auto font-semibold">{t('rest.mergeConfirm', { from: order.table, to: mergeTo.name })}</span>
              <button type="button" onClick={() => setMergeTo(null)} className={`${ui.btnGhost} !min-h-9 !px-3 !py-1 text-xs`}>{t('prod.cancel')}</button>
              <button type="button" disabled={busy} onClick={() => mergeInto(mergeTo)} className={`${ui.btnPrimary} !min-h-9 !px-3 !py-1 text-xs`}>🔗 {t('rest.merge')}</button>
            </div>
          )}
        </div>
      )}

      {/* Historial del pedido */}
      {history && (
        <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
          <p className="text-sm font-bold">🕘 {t('rest.history')}</p>
          {history.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('rest.historyEmpty')}</p> : (
            <ol className="max-h-72 space-y-1.5 overflow-y-auto text-xs">
              {history.map((h, k) => (
                <li key={k} className="flex gap-2">
                  <span className={`w-12 shrink-0 tabular-nums ${ui.muted}`}>{new Date(h.at).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', hourCycle: 'h23' })}</span>
                  <span className={`shrink-0 rounded-full px-2 py-0.5 font-bold ${h.event === 'cancelled' || h.event === 'removed' ? 'bg-red-100 text-red-700 dark:bg-red-500/15 dark:text-red-300' : 'bg-slate-100 dark:bg-slate-800'}`}>{t(`rest.ev.${h.event}` as DictKey)}</span>
                  <span className="min-w-0 flex-1 [overflow-wrap:anywhere]">{Number(h.qty)} × {h.description}{h.event === 'moved' && h.from_table ? ` · ${t('rest.evFrom', { table: h.from_table })}` : ''}{h.by ? <span className={ui.muted}> · {h.by}</span> : null}</span>
                </li>
              ))}
            </ol>
          )}
        </div>
      )}

      {/* Pasar la cuenta a otra mesa libre */}
      {moving && (
        <div className="space-y-2 rounded-xl border border-blue-200 bg-blue-50/50 p-3 dark:border-blue-500/20 dark:bg-blue-500/5">
          <p className="text-sm font-bold">{t('rest.transferPick')}</p>
          {freeTables.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('rest.transferNone')}</p> : (
            <div className="grid grid-cols-3 gap-2">
              {freeTables.map((tb) => (
                <button key={tb.id} type="button" disabled={busy} onClick={() => moveTo(tb)}
                  className={`${ui.btnGhost} !min-h-11 !px-2 text-sm font-bold`}>{tb.name}</button>
              ))}
            </div>
          )}
        </div>
      )}

      {/* Lo que ya se pidió */}
      {order.items.length === 0 ? (
        <p className={`text-sm ${ui.muted}`}>{t('rest.emptyOrder')}</p>
      ) : (
        <ul className="space-y-2">
          {order.items.map((i) => {
            const sent = i.kitchen !== null && i.kitchen !== 'pending';
            return (
              <li key={i.id} className="space-y-1">
                {/* Nombre y precio arriba; estado y acciones debajo (en celulares angostos no se parte nada) */}
                <div className="flex items-start gap-2 text-sm">
                  {splitting && i.kitchen !== 'cancelled' && (
                    <button type="button" role="checkbox" aria-checked={picked.includes(i.id)} aria-label={i.description}
                      onClick={() => setPicked((p) => (p.includes(i.id) ? p.filter((x) => x !== i.id) : [...p, i.id]))}
                      className={`grid h-7 w-7 shrink-0 place-items-center rounded-lg border-2 text-sm font-bold cursor-pointer ${picked.includes(i.id) ? 'border-blue-600 bg-blue-600 text-white' : 'border-slate-300 dark:border-slate-600'}`}>
                      {picked.includes(i.id) ? '✓' : ''}
                    </button>
                  )}
                  <div className="min-w-0 flex-1">
                    <div className="flex items-start justify-between gap-2">
                      <p className="min-w-0 font-semibold [overflow-wrap:anywhere]">{Number(i.qty)} × {i.description}</p>
                      <span className="shrink-0 text-right font-bold">{fmt(i.total)}</span>
                    </div>
                    {i.notes && <p className={`truncate text-xs ${ui.muted}`}>📝 {i.notes}</p>}
                    {(i.kitchen || (!sent && can('tables.remove_item')) || (sent && can('tables.void_sent'))) && (
                      <div className="mt-1 flex flex-wrap items-center gap-1.5">
                        {i.course && <span className="rounded-full bg-violet-100 px-2 py-0.5 text-xs font-bold text-violet-700 dark:bg-violet-500/15 dark:text-violet-300">{t(`crs.c${i.course}` as DictKey)}</span>}
                        {i.held ? (
                          <span className="rounded-full bg-slate-200 px-2 py-0.5 text-xs font-bold text-slate-700 dark:bg-slate-700 dark:text-slate-200">⏸ {t('crs.held')}</span>
                        ) : i.kitchen && (
                          <span className={`rounded-full px-2 py-0.5 text-xs font-bold ${statusPill[i.kitchen] ?? ''}`}>{t(`rest.k.${i.kitchen}` as DictKey)}</span>
                        )}
                        {i.kitchen === 'ready' && !readOnly && (
                          <button type="button" onClick={() => act('set_kitchen_item_status', { p_item: i.id, p_status: 'served' })} className="rounded-lg bg-emerald-600 px-2 py-1 text-xs font-bold text-white cursor-pointer">{t('rest.serve')}</button>
                        )}
                        {!sent && can('tables.remove_item') && (
                          <button type="button" onClick={() => act('remove_table_item', { p_item: i.id })} className={`inline-flex items-center gap-1 rounded-lg border border-slate-300 px-2 py-0.5 text-xs font-semibold ${ui.muted} hover:text-red-600 cursor-pointer dark:border-slate-700`}><IconClose /> {t('rest.remove')}</button>
                        )}
                        {sent && can('tables.void_sent') && voidAsk !== i.id && (
                          <button type="button" onClick={() => setVoidAsk(i.id)} className="rounded-lg border border-red-300 px-2 py-0.5 text-xs font-bold text-red-700 cursor-pointer dark:border-red-500/40 dark:text-red-300">{t('rest.void')}</button>
                        )}
                      </div>
                    )}
                  </div>
                </div>
                {voidAsk === i.id && (
                  <div className="flex flex-wrap items-center justify-end gap-2 rounded-lg bg-red-50 p-2 text-xs dark:bg-red-500/10">
                    <span className="me-auto font-semibold text-red-700 dark:text-red-300">{t('rest.voidConfirm', { item: i.description })}</span>
                    <button type="button" onClick={() => setVoidAsk(null)} className={`${ui.btnGhost} !min-h-9 !px-3 !py-1 text-xs`}>{t('prod.cancel')}</button>
                    <button type="button" onClick={() => { setVoidAsk(null); void act('remove_table_item', { p_item: i.id }); }} className={`${ui.btnDanger} !min-h-9 !px-3 !py-1 text-xs`}>{t('rest.void')}</button>
                  </div>
                )}
              </li>
            );
          })}
        </ul>
      )}

      {/* Marchar el siguiente tiempo: la cocina lo recibe recién ahora */}
      {heldCourses.length > 0 && can('tables.fire') && (
        <div className="grid grid-cols-2 gap-2">
          {heldCourses.map((c) => (
            <button key={c} type="button" disabled={busy} onClick={() => act('fire_course', { p_order: order.id, p_course: c })}
              className="rounded-xl bg-orange-600 px-3 py-2.5 text-sm font-bold text-white cursor-pointer hover:bg-orange-700 disabled:opacity-50">🔥 {t('crs.fire', { c: t(`crs.c${c}` as DictKey) })}</button>
          ))}
        </div>
      )}

      {/* Cliente de la mesa */}
      {(order.customer || can('tables.customer')) && (
        <div className="flex items-center justify-between gap-2 rounded-xl border border-slate-200 p-2.5 text-sm dark:border-slate-800">
          {order.customer ? (
            <p className="min-w-0 truncate"><span className="font-semibold">👤 {order.customer.name}</span>
              <span className={ui.muted}>{order.customer.phone ? ` · ${order.customer.phone}` : ''} · {t('tcu.visits', { n: order.customer.visits })}</span></p>
          ) : <p className={ui.muted}>👤 {t('tcu.none')}</p>}
          {can('tables.customer') && <button type="button" onClick={() => setCustOpen(true)} className={`${ui.btnGhost} !min-h-9 shrink-0 !px-3 !py-1 text-xs`}>{order.customer ? t('tcu.change') : t('tcu.add')}</button>}
        </div>
      )}
      {custOpen && <CustomerSheet orderId={order.id} hasCustomer={!!order.customer} onClose={() => setCustOpen(false)} onDone={async () => { setCustOpen(false); await onChanged(); }} flash={flash} />}

      {/* Agregar */}
      {!readOnly && (
        <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
          <p className="text-sm font-bold">➕ {t('rest.addItems')}</p>
          <input type="search" value={q} onChange={(e) => setQ(e.target.value)} placeholder={t('pos.search')} className={ui.input} />
          <div className="grid max-h-56 grid-cols-2 gap-2 overflow-y-auto">
            {list.map((p) => {
              const q = qtyOf(p.id);
              const out = !!p.sold_out || (p.stock !== null && Number(p.stock) <= 0);
              return (
                <div key={p.id} className="relative">
                  <button type="button" onClick={() => add(p)} disabled={out}
                    onContextMenu={(e) => { if (q > 0) { e.preventDefault(); sub(p); } }}
                    className={`w-full rounded-xl border p-2 text-left text-sm transition cursor-pointer disabled:opacity-40 ${q > 0 ? 'border-blue-500 ring-1 ring-blue-500 pb-10' : 'border-slate-200 hover:border-blue-400 dark:border-slate-700'}`}>
                    <span className={`line-clamp-2 font-semibold ${q > 0 ? 'ps-5' : ''}`}>{p.name}</span>
                    <span className={`text-xs ${p.sold_out ? 'font-bold text-red-600 dark:text-red-400' : ui.muted}`}>{p.sold_out ? t('rest.soldOut') : p.left != null ? `${fmt(p.price)} · ${t('por.left', { n: p.left })}` : fmt(p.price)}</span>
                  </button>
                  {q > 0 && (
                    <>
                      <button type="button" onClick={() => sub(p, true)} aria-label={t('pos.removeItem')}
                        className="absolute start-1 top-1 z-10 grid h-5 w-5 place-items-center rounded-full bg-slate-200 text-[10px] font-bold text-slate-700 cursor-pointer hover:bg-red-100 hover:text-red-700 dark:bg-slate-700 dark:text-slate-200"><IconClose /></button>
                      <div className="absolute inset-x-1.5 bottom-1.5 z-10 flex items-center gap-1">
                        <button type="button" onClick={() => sub(p)} aria-label="−" className="h-7 flex-1 rounded-md border border-slate-300 bg-white font-bold text-slate-700 cursor-pointer dark:border-slate-600 dark:bg-slate-800 dark:text-slate-200">−</button>
                        <span className="w-6 text-center text-xs font-extrabold tabular-nums">{q}</span>
                        <button type="button" onClick={() => add(p)} aria-label="+" className="h-7 flex-1 rounded-md bg-blue-600 font-bold text-white cursor-pointer">+</button>
                      </div>
                    </>
                  )}
                </div>
              );
            })}
          </div>
          {adding.length > 0 && (
            <div className="space-y-2 border-t border-slate-200 pt-2 dark:border-slate-800">
              {adding.map((l, k) => (
                <div key={k} className="flex items-center gap-2">
                  <span className="w-6 text-center font-bold">{l.qty}</span>
                  <span className="min-w-0 flex-1 text-sm">
                    <span className="block truncate">{l.product.name}</span>
                    {l.opts?.label && <span className={`block truncate text-xs ${ui.muted}`}>{l.opts.label}</span>}
                  </span>
                  <input value={l.notes} placeholder={t('rest.notes')} maxLength={120}
                    onChange={(e) => setAdding((a) => a.map((x, j) => (j === k ? { ...x, notes: e.target.value } : x)))}
                    className={`${ui.input} !w-32 !py-1.5 text-xs`} />
                  <button type="button" onClick={() => setAdding((a) => a.filter((_, j) => j !== k))} className={`text-xs ${ui.muted} cursor-pointer`}><IconClose /></button>
                </div>
              ))}
              {order.courses && (
                <div className="grid grid-cols-3 gap-2" role="group" aria-label={t('crs.label')}>
                  {([1, 2, 3] as const).map((c) => (
                    <button key={c} type="button" aria-pressed={course === c} onClick={() => setCourse(c)}
                      className={`rounded-xl px-2 py-2 text-xs font-bold cursor-pointer sm:text-sm ${course === c ? 'bg-violet-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>{t(`crs.c${c}` as DictKey)}</button>
                  ))}
                </div>
              )}
              <button type="button" disabled={busy} onClick={send} className={`${ui.btnPrimary} w-full`}>🔥 {course > 1 && order.courses ? t('crs.sendHeld', { c: t(`crs.c${course}` as DictKey) }) : t('rest.send')}</button>
            </div>
          )}
        </div>
      )}

      <div className="flex items-baseline justify-between border-t border-slate-200 pt-3 dark:border-slate-800">
        <span className="font-semibold">{t('pos.total')}</span>
        <span className="text-2xl font-extrabold">{fmt(total)}</span>
      </div>

      {splitting ? (
        <div className="space-y-3 rounded-xl border border-blue-200 bg-blue-50/50 p-3 dark:border-blue-500/20 dark:bg-blue-500/5">
          <p className="text-sm font-bold">✂️ {t('rest.splitHint')}</p>
          {svc?.tips && <div>
            <label className={ui.label}>{t('rest.tip')}</label>
            <input inputMode="decimal" value={tip} onChange={(e) => setTip(e.target.value)} placeholder="0" className={ui.input} />
          </div>}
          {can('tables.discount') && (
            <div className="flex items-center justify-between gap-3">
              <label className={`${ui.label} !mb-0`} htmlFor="tbl-sdisc">🏷️ {t('pos.discount')}</label>
              <div className="flex items-center gap-1">
                <input id="tbl-sdisc" inputMode="decimal" value={disc} onChange={(e) => setDisc(e.target.value.replace(/[^\d.,]/g, ''))} placeholder="0" className={`${ui.input} !w-20 text-right`} />
                <span className="font-semibold">%</span>
              </div>
            </div>
          )}
          <div className="grid gap-2 sm:grid-cols-2">
            <button type="button" onClick={() => { setSplitting(false); setPicked([]); }} className={`${ui.btnGhost} max-sm:order-2`}>{t('prod.cancel')}</button>
            <button type="button" disabled={busy || picked.length === 0} onClick={splitSend} className={ui.btnPrimary}>
              {t('rest.splitSend', { amount: fmt(splitNet + (Number.isNaN(tipN) ? 0 : tipN)) })}
            </button>
          </div>
        </div>
      ) : !closing && (can('tables.close') || (canSplit && live.length > 1)) ? (
        <div className={`grid gap-2 ${can('tables.close') && canSplit && live.length > 1 ? 'grid-cols-2' : 'grid-cols-1'}`}>
          {can('tables.close') && <button type="button" disabled={live.length === 0} onClick={() => setClosing(true)} className={`${ui.btnGhost} py-3`}>🧾 {t('rest.bill')}</button>}
          {canSplit && live.length > 1 && <button type="button" onClick={() => { setSplitting(true); setPicked([]); }} className={`${ui.btnGhost} py-3`}>✂️ {t('rest.split')}</button>}
        </div>
      ) : null}

      {can('tables.close') && closing && !splitting && (!closing ? null : (
        <div className="space-y-3 rounded-xl border border-blue-200 bg-blue-50/50 p-3 dark:border-blue-500/20 dark:bg-blue-500/5">
          {svc?.tips && <div>
            <label className={ui.label}>{t('rest.tip')}</label>
            <input inputMode="decimal" value={tip} onChange={(e) => setTip(e.target.value)} placeholder="0" className={ui.input} />
          </div>}
          {can('tables.discount') && (
            <div className="flex items-center justify-between gap-3">
              <label className={`${ui.label} !mb-0`} htmlFor="tbl-disc">🏷️ {t('pos.discount')}</label>
              <div className="flex items-center gap-1">
                <input id="tbl-disc" inputMode="decimal" value={disc} onChange={(e) => setDisc(e.target.value.replace(/[^\d.,]/g, ''))} placeholder="0" className={`${ui.input} !w-20 text-right`} />
                <span className="font-semibold">%</span>
              </div>
            </div>
          )}
          {pct > 0 && <p className={`text-right text-xs ${ui.muted}`}>{t('pos.discountSaved', { amount: fmt(total - net) })}</p>}
          <p className="text-sm font-semibold">{t('rest.billTotal', { amount: fmt(net + (Number.isNaN(tipN) ? 0 : tipN)) })}</p>
          <div className="grid grid-cols-2 gap-2">
            <button type="button" onClick={() => setClosing(false)} className={ui.btnGhost}>{t('prod.cancel')}</button>
            <button type="button" disabled={busy} onClick={close} className={ui.btnPrimary}>{t('rest.closeBill')}</button>
          </div>
        </div>
      ))}

      {can('tables.release') && !closing && !splitting && (releaseAsk ? (
        <div className="space-y-2 rounded-xl border border-red-200 bg-red-50/60 p-3 dark:border-red-500/20 dark:bg-red-500/5">
          <p className="text-sm font-semibold">{t(live.length ? 'rest.releaseAskItems' : 'rest.releaseAsk')}</p>
          <div className="grid grid-cols-2 gap-2">
            <button type="button" onClick={() => setReleaseAsk(false)} className={ui.btnGhost}>{t('rest.releaseBack')}</button>
            <button type="button" disabled={busy} onClick={release} className="rounded-xl bg-red-600 px-4 py-2.5 text-sm font-bold text-white hover:bg-red-700 disabled:opacity-50 cursor-pointer">{busy ? t('common.wait') : t('rest.releaseYes')}</button>
          </div>
        </div>
      ) : (
        <button type="button" onClick={() => setReleaseAsk(true)} className={`w-full text-center text-sm font-semibold text-red-600 hover:underline dark:text-red-400 cursor-pointer`}>🚫 {t('rest.release')}</button>
      ))}
    </Card>
  );
}

/* ---------- Configuración (dueño): mesas y qué productos van a cocina ---------- */
function SetupPanel({ branchId, tables, onChanged, flash }: {
  branchId: string; tables: Table[]; onChanged: () => Promise<void>; flash: (ok: boolean, text: string) => void;
}) {
  const { t } = useT();
  const svc = useOrgServices();
  const [name, setName] = useState('');
  const [seats, setSeats] = useState('4');
  const [area, setArea] = useState('');
  const [products, setProducts] = useState<{ id: string; name: string; station: string | null }[]>([]);
  const [companyId, setCompanyId] = useState('');

  useEffect(() => {
    supabase.from('branches').select('company_id').eq('id', branchId).single()
      .then(({ data }) => setCompanyId(data?.company_id ?? ''));
  }, [branchId]);
  const loadProducts = useCallback(async () => {
    if (!companyId) return;
    try { setProducts(await rpc('kitchen_products', { p_company: companyId }) ?? []); } catch { /* */ }
  }, [companyId]);
  useEffect(() => { loadProducts(); }, [loadProducts]);

  const addTable = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!name.trim()) return;
    try {
      await rpc('save_table', { p_id: null, p_branch: branchId, p_name: name, p_seats: parseInt(seats, 10) || 4, p_area: area || null, p_active: true });
      setName('');
      await onChanged();
    } catch { flash(false, t('err.generic')); }
  };
  const toggleTable = async (tb: Table) => {
    try {
      await rpc('save_table', { p_id: tb.id, p_branch: branchId, p_name: tb.name, p_seats: tb.seats, p_area: tb.area, p_active: !tb.active });
      await onChanged();
    } catch { flash(false, t('err.generic')); }
  };
  // Directo (sin preparación) → Cocina → Bar → Directo
  const toggleKitchen = async (p: { id: string; station: string | null }) => {
    try {
      await rpc('set_product_station', { p_product: p.id, p_station: p.station === 'cocina' ? 'bar' : p.station === 'bar' ? null : 'cocina' });
      await loadProducts();
    } catch { flash(false, t('err.generic')); }
  };

  return (
    <div className="grid gap-4 desk:grid-cols-2">
      <Card className="space-y-3">
        <h2 className="font-bold">🪑 {t('rest.tables')}</h2>
        <form onSubmit={addTable} className="grid grid-cols-3 gap-2">
          <input required value={name} onChange={(e) => setName(e.target.value)} placeholder={t('rest.tableName')} className={`${ui.input} col-span-3 sm:col-span-1`} />
          <input inputMode="numeric" value={seats} onChange={(e) => setSeats(e.target.value)} placeholder={t('rest.seats')} className={ui.input} />
          <input value={area} onChange={(e) => setArea(e.target.value)} placeholder={t('rest.area')} className={ui.input} />
          <button type="submit" className={`${ui.btnPrimary} col-span-3`}>+ {t('rest.addTable')}</button>
        </form>
        <ul className="max-h-64 divide-y divide-slate-200 overflow-y-auto dark:divide-slate-800">
          {tables.map((tb) => (
            <li key={tb.id} className={`flex items-center gap-2 py-2 text-sm ${tb.active ? '' : 'opacity-50'}`}>
              <span className="flex-1 font-semibold">{tb.name} <span className={`font-normal ${ui.muted}`}>· 👤 {tb.seats}{tb.area ? ` · ${tb.area}` : ''}</span></span>
              <button type="button" disabled={!!tb.order_id} onClick={() => toggleTable(tb)} className={`${ui.btnGhost} !px-3 !py-1 text-xs`}>
                {tb.active ? t('prod.hide') : t('prod.show')}
              </button>
            </li>
          ))}
        </ul>
      </Card>
      <Card className="space-y-3">
        <h2 className="font-bold">🔥 {t('rest.kitchenProducts')}</h2>
        <p className={`text-xs ${ui.muted}`}>{t('rest.kitchenHint')}</p>
        <ul className="max-h-72 divide-y divide-slate-200 overflow-y-auto dark:divide-slate-800">
          {products.map((p) => (
            <li key={p.id} className="flex items-center gap-2 py-2 text-sm">
              <span className="flex-1 truncate">{p.name}</span>
              <button type="button" onClick={() => toggleKitchen(p)}
                className={`shrink-0 rounded-full px-3 py-1 text-xs font-bold cursor-pointer ${p.station === 'bar' ? 'bg-blue-600 text-white' : p.station ? 'bg-amber-500 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
                {p.station === 'bar' ? `🍹 ${t('rest.goesToBar')}` : p.station ? `🔥 ${t('rest.goesToKitchen')}` : t('rest.direct')}
              </button>
            </li>
          ))}
          {products.length === 0 && <li className={`py-2 text-sm ${ui.muted}`}>{t('prod.empty')}</li>}
        </ul>
      </Card>
      {/* Delivery: solo si el administrador lo encendió en Permisos → Servicios */}
      {svc?.delivery && <DeliverySetup branchId={branchId} flash={flash} />}
      {svc?.qr_menu && <TableQrCard branchId={branchId} flash={flash} />}
    </div>
  );
}

/* ---------- Pantalla de cocina ---------- */
type KItem = { item_id: string; order_id: string; order_type: string; table_name: string | null; description: string; qty: number; notes: string | null; modifiers: string | null; kitchen_status: 'pending' | 'preparing' | 'ready' | 'cancelled'; created_at: string; sku?: string | null; station?: string | null; ticket_no?: number | null; course?: number | null; waiter?: string | null; guests?: number | null; order_notes?: string | null; order_at?: string; cancelled_at?: string | null };

/** Comanda ordenada: por tiempo (entrada, fondo, postre), luego cocina antes que bar, y en el orden en que llegó */
const kitchenSort = (g: KItem[]) => g.map((it, i) => ({ it, i }))
  .sort((a, b) => (a.it.course ?? 0) - (b.it.course ?? 0) || Number(a.it.station === 'bar') - Number(b.it.station === 'bar') || a.i - b.i)
  .map((x) => x.it);
/** Para llevar o delivery: la cocina lo empaca; en el local se sirve en plato */
const packs = (it: KItem) => it.order_type === 'takeaway' || it.order_type === 'delivery';
/** Título de la comanda: la mesa, o el N.º de pedido con su tipo */
const kitchenHead = (it: KItem, t: (k: DictKey) => string) => ({
  title: it.table_name ?? (it.ticket_no ? `#${it.ticket_no}` : t(`rest.type.${it.order_type}` as DictKey)),
  type: t(`rest.type.${it.order_type}` as DictKey),
});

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
  useLive('tables', load);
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
            <article key={g[0].order_id} className={`flex max-h-[calc(100dvh-15rem)] min-h-64 w-[calc(50%-0.375rem)] shrink-0 snap-start flex-col overflow-hidden rounded-2xl border bg-white shadow-sm lg:w-[calc(33.333%-0.5rem)] xl:w-[calc(25%-0.5625rem)] dark:bg-slate-900 ${
              urg === 'late' ? 'border-red-400 dark:border-red-500/60' : urg === 'warn' ? 'border-amber-400 dark:border-amber-500/50' : 'border-slate-200 dark:border-slate-800'}`}>
              {/* Encabezado: mesa o N.º, tipo, quién lo tomó, personas, hora y tiempo de espera */}
              <header className={`flex items-start justify-between gap-3 px-4 py-3 ${
                urg === 'late' ? 'bg-red-600 text-white' : urg === 'warn' ? 'bg-amber-400 text-slate-950' : 'bg-slate-900 text-white dark:bg-slate-800'}`}>
                <div className="min-w-0">
                  <p className="text-xl font-black uppercase leading-tight tracking-wide [overflow-wrap:anywhere]">{head.title}</p>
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
                      <div className="flex w-full items-start gap-3 border-s-4 border-red-600 bg-red-50 px-3 py-2.5 dark:bg-red-500/10">
                        <span className="grid h-9 min-w-9 shrink-0 place-items-center rounded-lg bg-red-600 px-1.5 text-lg font-black tabular-nums text-white">{Number(it.qty)}</span>
                        <span className="min-w-0 flex-1">
                          <span className="block font-bold leading-snug text-red-700 line-through decoration-2 dark:text-red-300">{it.description}</span>
                          {it.cancelled_at && <span className="block text-xs font-semibold text-red-700 dark:text-red-300">{new Date(it.cancelled_at).toLocaleTimeString(lang, { hour: '2-digit', minute: '2-digit' })}</span>}
                        </span>
                        <span className="shrink-0 self-center rounded-lg bg-red-600 px-2 py-1 text-xs font-black uppercase text-white">🚫 {t('cmd.voided')}</span>
                      </div>
                    ) : (
                    <button type="button" onClick={() => move(it)}
                      className={`flex w-full items-start gap-3 border-s-4 px-3 py-2.5 text-left transition cursor-pointer hover:bg-slate-50 dark:hover:bg-slate-800/60 ${
                        it.kitchen_status === 'ready' ? 'border-emerald-500 bg-emerald-50/60 dark:bg-emerald-500/10'
                          : it.kitchen_status === 'preparing' ? 'border-blue-500' : 'border-amber-400'}`}>
                      <span className={`grid h-9 min-w-9 shrink-0 place-items-center rounded-lg px-1.5 text-lg font-black tabular-nums ${
                        it.kitchen_status === 'ready' ? 'bg-emerald-600 text-white' : 'bg-slate-900 text-white dark:bg-slate-700'}`}>{Number(it.qty)}</span>
                      <span className="min-w-0 flex-1">
                        <span className={`block font-bold leading-snug ${it.kitchen_status === 'ready' ? 'line-through decoration-2 opacity-60' : ''}`}>
                          {station === 'all' && it.station === 'bar' ? '🍹 ' : ''}{it.description}<SkuTag sku={it.sku} />
                        </span>
                        {(it.notes || it.modifiers) && <span className="mt-0.5 block text-sm font-semibold text-red-700 dark:text-red-300">↳ {[it.modifiers, it.notes].filter(Boolean).join(' · ')}</span>}
                        {!it.station && <span className="mt-1 inline-block rounded-full border border-slate-300 px-1.5 py-0.5 text-[11px] font-semibold dark:border-slate-600">{t('rest.direct')}</span>}
                      </span>
                      <span className={`shrink-0 self-center rounded-lg px-2 py-1 text-xs font-bold ${
                        it.kitchen_status === 'ready' ? 'bg-emerald-600 text-white' : it.kitchen_status === 'preparing' ? 'bg-blue-600 text-white' : 'border border-amber-400 text-amber-700 dark:text-amber-300'}`}>
                        {t(`rest.next.${it.kitchen_status}` as DictKey)} →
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

/** Cliente de la mesa: buscar uno que ya vino o anotar nombre y teléfono */
function CustomerSheet({ orderId, hasCustomer, onClose, onDone, flash }: {
  orderId: string; hasCustomer: boolean; onClose: () => void; onDone: () => Promise<void>; flash: (ok: boolean, text: string) => void;
}) {
  const { t } = useT();
  const [q, setQ] = useState('');
  const [found, setFound] = useState<Customer[]>([]);
  const [name, setName] = useState('');
  const [phone, setPhone] = useState('');
  const [busy, setBusy] = useState(false);
  useEffect(() => {
    const s = q.trim();
    if (s.length < 2) { setFound([]); return; }
    const id = setTimeout(() => {
      rpc<Customer[]>('table_customer_search', { p_order: orderId, p_q: s }).then((r) => setFound(r ?? [])).catch(() => setFound([]));
    }, 250);
    return () => clearTimeout(id);
  }, [q, orderId]);
  const pick = async (args: { p_customer: string | null; p_name: string | null; p_phone: string | null }) => {
    setBusy(true);
    try { await rpc('set_table_customer', { p_order: orderId, ...args }); await onDone(); }
    catch (e) { flash(false, (e as Error).message.includes('CUSTOMER_INVALID') ? t('tcu.invalid') : restError((e as Error).message, t)); }
    finally { setBusy(false); }
  };
  return (
    <Sheet onClose={onClose} label={t('pos.close')}>
      <div className="space-y-3">
        <h2 className="text-lg font-extrabold">👤 {t('tcu.title')}</h2>
        <input autoFocus type="search" value={q} onChange={(e) => setQ(e.target.value)} placeholder={t('tcu.search')} className={ui.input} />
        {found.length > 0 && (
          <ul className="divide-y divide-slate-200 rounded-xl border border-slate-200 dark:divide-slate-800 dark:border-slate-800">
            {found.map((c) => (
              <li key={c.id}><button type="button" disabled={busy} onClick={() => pick({ p_customer: c.id, p_name: null, p_phone: null })}
                className="flex w-full items-center justify-between gap-2 px-3 py-2.5 text-left text-sm cursor-pointer hover:bg-slate-50 dark:hover:bg-slate-800/60">
                <span className="min-w-0 truncate font-semibold">{c.name}</span><span className={`shrink-0 ${ui.muted}`}>{c.phone ?? ''}</span></button></li>
            ))}
          </ul>
        )}
        <p className="pt-1 text-sm font-bold">{t('tcu.new')}</p>
        <div className="grid gap-2 sm:grid-cols-2">
          <input value={name} onChange={(e) => setName(e.target.value)} maxLength={120} placeholder={t('tcu.name')} className={ui.input} />
          <input value={phone} onChange={(e) => setPhone(e.target.value)} inputMode="tel" maxLength={20} placeholder={t('tcu.phone')} className={ui.input} />
        </div>
        <button type="button" disabled={busy || name.trim().length < 2} onClick={() => pick({ p_customer: null, p_name: name.trim(), p_phone: phone.trim() || null })} className={`${ui.btnPrimary} w-full`}>{t('tcu.save')}</button>
        {hasCustomer && <button type="button" disabled={busy} onClick={() => pick({ p_customer: null, p_name: null, p_phone: null })} className={`${ui.btnGhost} w-full`}>{t('tcu.remove')}</button>}
      </div>
    </Sheet>
  );
}

/** Comanda para la impresora de cocina o bar (ticket de 80 mm) */
function printComanda(g: KItem[], t: (k: DictKey, v?: Record<string, string | number>) => string, lang: string, added = false, voided = false) {
  const esc = (x: string) => x.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c] as string));
  const items = kitchenSort(voided || g.every((i) => i.kitchen_status === 'cancelled') ? g : g.filter((i) => i.kitchen_status !== 'cancelled'));
  const head = kitchenHead(items[0], t);
  const o = items[0];
  const when = new Date().toLocaleString(lang, { hour: '2-digit', minute: '2-digit', day: '2-digit', month: '2-digit' });
  const info = [head.title === head.type ? '' : head.type, o.guests ? `👥 ${o.guests}` : '', o.waiter ? `${o.waiter}` : ''].filter(Boolean).map(esc).join(' · ');
  let course: number | null | undefined;
  const lines = items.map((i) => {
    const sec = i.course && i.course !== course ? `<div class="c">— ${esc(t(`crs.c${i.course}` as DictKey).toUpperCase())} —</div>` : '';
    course = i.course;
    const note = [i.modifiers, i.notes].filter(Boolean).join(' · ');
    return `${sec}<div class="l"><span class="q">${Number(i.qty)}</span><span class="d">${esc(i.description.toUpperCase())}${note ? `<span class="n">* ${esc(note)}</span>` : ''}</span></div>`;
  }).join('');
  const units = items.reduce((n, i) => n + Number(i.qty), 0);
  const f = document.createElement('iframe');
  f.setAttribute('aria-hidden', 'true');
  f.style.cssText = 'position:fixed;width:0;height:0;border:0;right:0;bottom:0';
  document.body.appendChild(f);
  const d = f.contentDocument;
  if (!d || !f.contentWindow) { f.remove(); return; }
  d.open();
  d.write(`<!doctype html><html><head><meta charset="utf-8"><title>${esc(head.title)}</title><style>
@page{size:80mm auto;margin:3mm}*{box-sizing:border-box}body{margin:0;font-family:ui-monospace,Menlo,Consolas,monospace;font-size:14px;color:#000}
.t{font-size:26px;font-weight:900;text-align:center;letter-spacing:1px;margin:0}.k{text-align:center;font-weight:700;font-size:12px;margin:2px 0 0}
.a{display:block;text-align:center;font-weight:900;border:2px solid #000;padding:2px;margin:4px 0}.i{text-align:center;font-size:13px;margin:2px 0}
hr{border:0;border-top:1px dashed #000;margin:6px 0}.c{text-align:center;font-weight:800;font-size:12px;margin:8px 0 2px}
.l{display:flex;gap:8px;margin:5px 0;align-items:flex-start}.q{min-width:28px;font-size:18px;font-weight:900;text-align:right}.d{flex:1;font-size:15px;font-weight:800}
.n{display:block;font-size:13px;font-weight:600;margin-top:1px}.o{border:1px solid #000;padding:4px;font-weight:700;margin:6px 0}.f{display:flex;justify-content:space-between;font-size:12px}
</style></head><body>
<p class="k">${esc(t('cmd.title').toUpperCase())}</p><p class="t">${esc(head.title)}</p>${voided ? `<span class="a" style="font-size:20px">*** ${esc(t('cmd.voided').toUpperCase())} ***</span>` : `<span class="a">${packs(o) ? `*** ${esc(t('cmd.pack').toUpperCase())} ***` : esc(t('cmd.serve').toUpperCase())}</span>`}${added ? `<span class="a">${esc(t('cmd.added').toUpperCase())}</span>` : ''}
${info ? `<p class="i">${info}</p>` : ''}<p class="i">${esc(when)}</p><hr>${lines}<hr>
${o.order_notes ? `<div class="o">${esc(o.order_notes)}</div>` : ''}<div class="f"><span>${esc(t('cmd.units', { n: units }))}</span><span>#${esc(o.order_id.slice(0, 6).toUpperCase())}</span></div>
</body></html>`);
  d.close();
  setTimeout(() => { f.contentWindow?.focus(); f.contentWindow?.print(); setTimeout(() => f.remove(), 2000); }, 50);
}
