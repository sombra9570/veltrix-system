'use client';
import { useCallback, useEffect, useState } from 'react';
import { rpc } from '../../../../../lib/supabase';
import { Card } from '../../../_nucleo/interfaz/shell';
import { ui } from '../../../../site-header';
import { useSync } from '../../../_nucleo/datos/sync';
import { useT } from '../../../../i18n';
import { money } from '../../../_nucleo/datos/format';
import { QrRequests } from '../table-qr';
import { ReservationsPanel } from '../reservations';
import { useOrgServices } from '../../../_nucleo/organizacion/org-services';
import { useLive } from '../../../_nucleo/datos/live';
import { Loading } from '../../../_nucleo/interfaz/fit';
import { Sheet } from '../../../_nucleo/interfaz/sheet';
import { useDesk, useScrollMemory } from '../../../_nucleo/datos/scroll-memory';
import { useNotice } from '../../../_nucleo/datos/notice';
import { Branch, Order, Table, restError } from './comun';
import { OrderPanel } from './pedido';
import { SetupPanel } from './configurar';
import { NoticeBox } from '../../../_nucleo/interfaz/aviso';
import { useLoadOnOpen } from '../../../../../lib/hooks';

/** Mesas del restaurante: lo usan el mesero, el cajero y el dueño (que además configura). */
export function TablesScreen({ manage = false }: { manage?: boolean }) {
  const { t, lang } = useT();
  const [branches, setBranches] = useState<Branch[] | null>(null);
  const [branchId, setBranchId] = useState('');
  const [tables, setTables] = useState<Table[]>([]);
  const [order, setOrder] = useState<Order | null>(null);
  const [setup, setSetup] = useState(false);
  const [msg, , flash] = useNotice();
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

  const loadBoard = useCallback(async () => {
    if (!branchId) return;
    try { setTables(await rpc<Table[]>('tables_board', { p_branch: branchId }) ?? []); } catch { /* sin conexión */ }
  }, [branchId]);
  const loadOrder = useCallback(async (id: string) => {
    try { setOrder(await rpc<Order>('table_order', { p_order: id })); } catch { setOrder(null); }
  }, []);

  useLoadOnOpen(loadBoard);
  // Mesas en vivo, pero solo con la pantalla visible
  useSync(() => { loadBoard(); if (order?.id) loadOrder(order.id); }, 0);
  useLive('tables', () => { loadBoard(); if (order?.id) loadOrder(order.id); }, true, true);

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
  // Configurar mesas: el administrador en su panel; los demás roles, con el permiso "Configurar mesas"
  const canSetup = manage || !!perms['tables.setup'];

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
          {canSetup && <button type="button" onClick={() => setSetup(!setup)} className={`${ui.btnGhost} max-sm:flex-1`}>⚙️ {t('rest.setup')}</button>}
        </div>
      </div>

      <NoticeBox msg={msg} />

      {resOpen && svc?.reservations && <ReservationsPanel branchId={branchId} tables={tables} onSeat={seatReservation} flash={flash} />}

      {canSetup && setup && <SetupPanel branchId={branchId} tables={tables} onChanged={loadBoard} flash={flash} full={manage} />}

      {svc?.qr_menu && <QrRequests branchId={branchId} currency={branch?.currency ?? 'USD'} onChanged={loadBoard} flash={flash} />}
      {/* El delivery tiene su propio panel (menú 🛵 Delivery) */}

      {tables.filter((x) => x.active).length === 0 && !setup && (
        <Card><p className={`text-sm ${ui.muted}`}>{canSetup ? t('rest.noTablesOwner') : t('rest.noTables')}</p></Card>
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
