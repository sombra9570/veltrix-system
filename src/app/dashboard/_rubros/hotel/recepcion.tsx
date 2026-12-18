'use client';
// Hotel: recepción del día. Llegadas por hacer check-in, huéspedes en casa (los que salen hoy primero)
// y cuentas cerradas con saldo por cobrar. Tocar una estadía abre su ficha.
import { useCallback, useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { Loading } from '../../_nucleo/interfaz/fit';
import { hotelError, type HotelBranch, type TodayStay } from './tipos';

const hkTone: Record<string, string> = {
  dirty: 'text-amber-700 dark:text-amber-300',
  clean: 'text-blue-700 dark:text-blue-300',
  inspected: 'text-emerald-700 dark:text-emerald-300',
  out_of_service: 'text-red-700 dark:text-red-300',
};

export function Recepcion({ branch, refresh, onOpen, fmt }: {
  branch: HotelBranch; refresh: number; onOpen: (stayId: string) => void; fmt: (n: number) => string;
}) {
  const { t } = useT();
  const key = `${branch.id}|${refresh}`;
  const [res, setRes] = useState<{ key: string; rows: TodayStay[] | null; err: string } | null>(null);

  const load = useCallback(() => {
    rpc<TodayStay[]>('hotel_today', { p_branch: branch.id })
      .then((rows) => setRes({ key, rows: rows ?? [], err: '' }))
      .catch((e) => setRes({ key, rows: null, err: hotelError((e as Error).message, t) }));
  }, [branch.id, key, t]);
  useEffect(() => { load(); }, [load]);

  if (res?.key !== key) return <Loading list />;
  if (res.err) return <Card><p className="text-sm text-red-600 dark:text-red-400">{res.err}</p></Card>;
  const rows = res.rows ?? [];
  const arrivals = rows.filter((s) => s.status === 'reserved');
  const inHouse = rows.filter((s) => s.status === 'in_house')
    .sort((a, b) => Number(b.departure <= branch.today) - Number(a.departure <= branch.today));
  const toCollect = rows.filter((s) => s.status === 'checked_out');

  const row = (s: TodayStay, extra: string) => (
    <button key={s.id} type="button" onClick={() => onOpen(s.id)} className="flex w-full items-start justify-between gap-3 p-3 text-left hover:bg-slate-50 dark:hover:bg-slate-800/40">
      <div className="min-w-0">
        <p className="truncate font-semibold">{t('hotel.roomN', { n: s.room })} · {s.guest}</p>
        <p className={`text-xs ${ui.muted}`}>
          {s.arrival} → {s.departure} · {s.adults + s.children} 👤
          {s.status !== 'checked_out' && <> · <span className={hkTone[s.hk_status]}>{t(`hotel.hk.${s.hk_status}` as DictKey)}</span></>}
        </p>
      </div>
      <span className="shrink-0 text-right text-sm font-bold">{extra}</span>
    </button>
  );
  const section = (title: string, list: TodayStay[], extra: (s: TodayStay) => string) => list.length > 0 && (
    <div className="space-y-1">
      <h3 className={`text-sm font-bold ${ui.muted}`}>{title} · {list.length}</h3>
      <Card className="divide-y divide-slate-200 !p-0 dark:divide-slate-800">{list.map((s) => row(s, extra(s)))}</Card>
    </div>
  );

  if (rows.length === 0) return <Card><p className={`text-sm ${ui.muted}`}>{t('hotel.nothingToday')}</p></Card>;
  return (
    <div className="space-y-4">
      {section(`🛬 ${t('hotel.arrivals')}`, arrivals, (s) => (s.arrival < branch.today ? t('hotel.late') : s.deposit > 0 ? `${t('hotel.deposit')} ${fmt(s.deposit)}` : ''))}
      {section(`🧳 ${t('hotel.inHouse')}`, inHouse, (s) => (s.departure <= branch.today ? t('hotel.leavesToday') : ''))}
      {section(`💳 ${t('hotel.toCollect')}`, toCollect, (s) => (s.balance != null ? fmt(s.balance) : ''))}
    </div>
  );
}
