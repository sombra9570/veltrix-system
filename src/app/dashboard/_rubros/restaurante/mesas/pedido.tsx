'use client';
import { markSentHere } from '../service-alerts';
import { useEffect, useMemo, useRef, useState } from 'react';
import { rpc } from '../../../../../lib/supabase';
import { Card } from '../../../_nucleo/interfaz/shell';
import { ui } from '../../../../site-header';
import { useT } from '../../../../i18n';
import type { DictKey } from '../../../../i18n/es';
import { parseAmount, parsePercent } from '../../../_nucleo/datos/format';
import { ModsPicker, pickedKey, type Picked } from '../mods';
import { useOrgServices } from '../../../_nucleo/organizacion/org-services';
import { IconClose, IconCheck, EN_LINEA } from '../../../../icons';
import { Sheet } from '../../../_nucleo/interfaz/sheet';
import { Customer, Line, Order, Product, Table, restError, statusPill } from './comun';
import { useAlCambiar } from '../../../../../lib/hooks';

/** Pedido de una mesa: agregar platos, enviar a cocina, cobrar, dividir, unir y cliente de la mesa. */

/* ---------- Comanda de una mesa ---------- */
export function OrderPanel({ order, branchId, fmt, perms, readOnly, owner, freeTables, busyTables, onClose, onChanged, onClosed, onReleased, flash }: {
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
  // Otro pedido: se cierran las preguntas y acciones abiertas del anterior
  useAlCambiar([order.id], () => { setVoidAsk(null); setMoving(false); setSplitting(false); setPicked([]); setReleaseAsk(false); });

  const list = useMemo(() => {
    const s = q.trim().toLowerCase();
    return s ? catalog.filter((p) => p.name.toLowerCase().includes(s) || (p.sku ?? '').toLowerCase().includes(s)) : catalog;
  }, [catalog, q]);

  const total = order.items.reduce((s, i) => s + Number(i.total), 0);
  const tipN = parseAmount(tip || '0');
  const pct = can('tables.discount') ? parsePercent(disc) : 0;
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
                      {picked.includes(i.id) ? <IconCheck className={EN_LINEA} /> : ''}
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
          {svc?.tips && <p className="text-sm font-semibold">{t('rest.billTotal', { amount: fmt(net + (Number.isNaN(tipN) ? 0 : tipN)) })}</p>}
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

/** Cliente de la mesa: buscar uno que ya vino o anotar nombre y teléfono */
function CustomerSheet({ orderId, hasCustomer, onClose, onDone, flash }: {
  orderId: string; hasCustomer: boolean; onClose: () => void; onDone: () => Promise<void>; flash: (ok: boolean, text: string) => void;
}) {
  const { t } = useT();
  const [q, setQ] = useState('');
  const [results, setFound] = useState<Customer[]>([]);
  const found = q.trim().length >= 2 ? results : []; // se busca desde 2 letras
  const [name, setName] = useState('');
  const [phone, setPhone] = useState('');
  const [busy, setBusy] = useState(false);
  useEffect(() => {
    const s = q.trim();
    if (s.length < 2) return;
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
