'use client';
import { useCallback, useEffect, useMemo, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { useDesk, useScrollMemory } from '../../_nucleo/datos/scroll-memory';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { money } from '../../_nucleo/datos/format';
import { Loading } from '../../_nucleo/interfaz/fit';
import { useNotice } from '../../_nucleo/datos/notice';
import { NoticeBox } from '../../_nucleo/interfaz/aviso';
import { useLoadOnOpen } from '../../_nucleo/datos/sync';
import { NewOrder } from './nueva-orden';
import { OrderDetail } from './orden';
import { WorkshopAppointments } from './citas';
import { WorkshopReminders } from './recordatorios';
import { WorkshopReports } from './reportes';
import { STATUSES, pill, statusLabel, type Appointment, type Board, type Detail, type Status } from './tipos';

type Tab = 'orders' | 'appointments' | 'reminders' | 'reports';

type Branch = { id: string; name: string; currency: string };

/** Taller: órdenes de trabajo, citas, recordatorios de mantenimiento y reportes.
 *  Lo usan el asesor de servicio, el técnico, el cajero y el administrador; cada uno ve y hace según sus permisos. */
export function WorkshopScreen() {
  const { t, lang } = useT();
  const [branches, setBranches] = useState<Branch[] | null>(null);
  const [branchId, setBranchId] = useState('');
  const [board, setBoard] = useState<Board | null>(null);
  const [filter, setFilter] = useState<'open' | Status>('open');
  const [detail, setDetail] = useState<Detail | null>(null);
  const [creating, setCreating] = useState(false);
  const [from, setFrom] = useState<Appointment | null>(null); // cita que se está recibiendo
  const [tab, setTab] = useState<Tab>('orders');
  const [msg, , flash] = useNotice();

  useEffect(() => {
    rpc<Branch[]>('seller_branches').then((b) => { setBranches(b ?? []); if (b?.length) setBranchId(b[0].id); }).catch(() => setBranches([]));
  }, []);
  const branch = branches?.find((b) => b.id === branchId);
  const fmt = useCallback((n: number, cur?: string) => money(Number(n), cur ?? branch?.currency ?? 'USD', lang), [branch?.currency, lang]);

  const load = useCallback(async () => {
    if (!branchId) return;
    try { setBoard(await rpc<Board>('workshop_board', { p_branch: branchId })); } catch { /* */ }
  }, [branchId]);
  useLoadOnOpen(load);

  const open = async (id: string) => {
    try { setDetail(await rpc<Detail>('wo_detail', { p_wo: id })); setCreating(false); } catch { flash(false, t('err.generic')); }
  };

  const orders = useMemo(() => (board?.orders ?? []).filter((o) =>
    filter === 'open' ? !['delivered', 'cancelled'].includes(o.status) : o.status === filter), [board, filter]);

  // En celular la orden reemplaza a la lista: empieza arriba y al cerrarla se vuelve al mismo punto
  const desk = useDesk();
  useScrollMemory(tab !== 'orders' ? tab : !desk && detail ? `d${detail.id}` : !desk && creating ? 'new' : 'list');
  const p = board?.perms;
  const tabs: Tab[] = p ? (['orders', ...(p.appointments ? ['appointments'] : []), ...(p.reminders ? ['reminders'] : []), ...(p.reports ? ['reports'] : [])] as Tab[]) : ['orders'];
  if (branches === null) return <Loading />;
  if (branches.length === 0) return <Card><p className={`text-sm ${ui.muted}`}>{t('pos.noBranches')}</p></Card>;

  return (
    <div className="space-y-5">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div className="min-w-0">
          <h1 className="text-xl font-extrabold sm:text-2xl">🔧 {t('shop.title')}</h1>
          <p className={`text-sm ${ui.muted}`}>{t('shop.subtitle')}</p>
        </div>
        <div className="flex flex-wrap gap-2 max-sm:w-full">
          {branches.length > 1 && (
            <select value={branchId} onChange={(e) => { setBranchId(e.target.value); setDetail(null); }} className={`${ui.input} !w-auto max-sm:!w-full`}>
              {branches.map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}
            </select>
          )}
          {board?.perms.create && tab === 'orders' && <button type="button" onClick={() => { setCreating(true); setFrom(null); setDetail(null); }} className={`${ui.btnPrimary} max-sm:w-full`}>+ {t('shop.new')}</button>}
        </div>
      </div>

      {/* Secciones del taller (solo las que la persona puede usar) */}
      {tabs.length > 1 && (
        <div className={`grid gap-1.5 ${tabs.length === 4 ? 'grid-cols-4' : tabs.length === 3 ? 'grid-cols-3' : 'grid-cols-2'}`}>
          {tabs.map((k) => (
            <button key={k} type="button" onClick={() => setTab(k)}
              className={`rounded-xl px-1 py-2 text-xs font-bold transition cursor-pointer sm:text-sm ${tab === k ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
              {t(`shop.tab.${k}` as DictKey)}
            </button>
          ))}
        </div>
      )}

      <NoticeBox msg={msg} />

      {tab === 'appointments' && (
        <WorkshopAppointments branchId={branchId} canReceive={!!p?.create} flash={flash}
          onReceive={(a) => { setFrom(a); setCreating(true); setDetail(null); setTab('orders'); }} />
      )}
      {tab === 'reminders' && <WorkshopReminders branchId={branchId} flash={flash} />}
      {tab === 'reports' && <WorkshopReports branchId={branchId} fmt={(n) => fmt(n)} flash={flash} />}

      {tab === 'orders' && <>
        {creating && board && (
          <NewOrder key={from?.id ?? 'new'} branchId={branchId} technicians={board.technicians} perms={board.perms} from={from}
            onCancel={() => { setCreating(false); setFrom(null); }}
            onCreated={async (id) => { flash(true, t('shop.created')); setFrom(null); await load(); await open(id); }} flash={flash} />
        )}

        {/* Filtro por estado */}
        <div>
          <div className="flex flex-wrap gap-1.5">
            {(['open', ...STATUSES] as const).map((s) => {
              const n = s === 'open' ? (board?.orders ?? []).filter((o) => !['delivered', 'cancelled'].includes(o.status)).length
                : (board?.orders ?? []).filter((o) => o.status === s).length;
              return (
                <button key={s} type="button" onClick={() => setFilter(s)}
                  className={`rounded-full px-3 py-1.5 text-xs font-bold transition cursor-pointer ${filter === s ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
                  {s === 'open' ? t('shop.open') : t(statusLabel(s))} · {n}
                </button>
              );
            })}
          </div>
        </div>

        <div className="grid gap-5 desk:grid-cols-5">
          <ul className={`min-w-0 space-y-2 desk:col-span-2 ${detail ? 'notdesk:hidden' : ''}`}>
            {orders.length === 0 && <Card><p className={`text-sm ${ui.muted}`}>{t('shop.empty')}</p></Card>}
            {orders.map((o) => (
              <li key={o.id}>
                <button type="button" onClick={() => open(o.id)}
                  className={`w-full rounded-2xl p-4 text-left transition cursor-pointer ${ui.card} ${detail?.id === o.id ? 'ring-2 ring-blue-500' : 'hover:border-blue-400'}`}>
                  <div className="flex items-start justify-between gap-2">
                    <p className="min-w-0 truncate font-bold">{o.warranty ? '🛡️ ' : ''}{o.asset || o.customer}{o.plate ? <span className="ml-2 font-mono text-xs">{o.plate}</span> : null}</p>
                    <span className={`shrink-0 rounded-full px-2 py-0.5 text-[11px] font-bold ${pill[o.status]}`}>{t(statusLabel(o.status))}</span>
                  </div>
                  <p className={`truncate text-xs ${ui.muted}`}>{o.customer} · {o.problem}</p>
                  <div className="mt-1 flex items-center justify-between text-xs">
                    <span className={ui.muted}>🔧 {o.technician ?? t('shop.unassigned')}</span>
                    <span className="font-bold">{fmt(o.total)} {o.paid ? '✅' : o.invoiced ? '🧾' : ''}</span>
                  </div>
                </button>
              </li>
            ))}
          </ul>

          {detail && board && (
            <div className="min-w-0 desk:col-span-3">
              <OrderDetail d={detail} technicians={board.technicians} perms={board.perms} branchId={branchId} fmt={(n) => fmt(n, detail.currency)}
                onClose={() => setDetail(null)}
                onChanged={async () => { await open(detail.id); await load(); }} flash={flash} />
            </div>
          )}
        </div>
      </>}
    </div>
  );
}
