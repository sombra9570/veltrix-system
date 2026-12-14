'use client';
// Taller: reportes del periodo. Ingresos de mano de obra y repuestos, órdenes por estado, tiempo promedio de reparación,
// retornos en garantía, margen de repuestos, calificación de los clientes y la productividad de cada técnico (horas reales
// contra el tiempo estándar) con su comisión. El porcentaje lo fija el administrador o el gerente; el pago, quien tiene el permiso.
import { useCallback, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { parseAmount, parsePercent } from '../../_nucleo/datos/format';
import { Loading } from '../../_nucleo/interfaz/fit';
import { useLoadOnOpen } from '../../_nucleo/datos/sync';
import { PeriodoPicker, usePeriodo } from '../../_nucleo/interfaz/periodo';
import { STATUSES, statusLabel, woError } from './tipos';

type TechRow = { id: string; name: string; orders: number; hours: number; std_hours: number; labor: number; returns: number; pct: number; commission: number; paid: number };
type Report = {
  received: number; delivered: number; invoiced: number; revenue: number; labor: number; parts: number;
  warranty_returns: number; avg_days: number | null; open: Record<string, number> | null; technicians: TechRow[]; can_set_commission: boolean;
  parts_cost: number | null; rating: number | null; ratings: number; can_pay: boolean;
};

export function WorkshopReports({ branchId, fmt, flash }: { branchId: string; fmt: (n: number) => string; flash: (ok: boolean, text: string) => void }) {
  const { t, lang } = useT();
  const p = usePeriodo('month');
  const [r, setR] = useState<Report | null>(null);
  const [pct, setPct] = useState<Record<string, string>>({});

  const load = useCallback(async () => {
    try { setR(await rpc<Report>('workshop_report', { p_branch: branchId, p_from: p.from, p_to: p.to })); }
    catch (e) { flash(false, woError((e as Error).message, t)); }
  }, [branchId, p.from, p.to, flash, t]);
  useLoadOnOpen(load);

  const savePct = async (id: string) => {
    const n = parsePercent(pct[id] ?? '');
    if (Number.isNaN(n)) return;
    try { await rpc('wo_set_commission', { p_branch: branchId, p_user: id, p_pct: n }); setPct((x) => { const y = { ...x }; delete y[id]; return y; }); flash(true, t('shop.saved')); await load(); }
    catch (e) { flash(false, woError((e as Error).message, t)); }
  };

  // Pago de comisión: monto (por defecto lo que falta) y si sale de la caja abierta
  const [pay, setPay] = useState<{ id: string; amount: string; cash: boolean } | null>(null);
  const doPay = async () => {
    if (!pay) return;
    const n = parseAmount(pay.amount);
    if (Number.isNaN(n) || n <= 0) return;
    try { await rpc('wo_pay_commission', { p_branch: branchId, p_user: pay.id, p_from: p.from, p_to: p.to, p_amount: n, p_from_cash: pay.cash }); setPay(null); flash(true, t('shop.r.paidOk')); await load(); }
    catch (e) { flash(false, woError((e as Error).message, t)); }
  };

  const tiles: [string, string][] = r ? [
    [t('shop.r.revenue'), fmt(r.revenue)], [t('shop.r.labor'), fmt(r.labor)], [t('shop.r.parts'), fmt(r.parts)],
    [t('shop.r.received'), String(r.received)], [t('shop.r.delivered'), String(r.delivered)],
    [t('shop.r.avgDays'), r.avg_days != null ? t('shop.r.days', { n: Number(r.avg_days).toLocaleString(lang) }) : '—'],
    [t('shop.r.returns'), String(r.warranty_returns)],
    ...(r.parts_cost != null ? [[t('shop.r.margin'), fmt(Number(r.parts) - Number(r.parts_cost))] as [string, string]] : []),
    [t('shop.r.rating'), r.rating != null ? `⭐ ${Number(r.rating).toLocaleString(lang)} (${r.ratings})` : '—'],
  ] : [];

  return (
    <div className="space-y-4">
      <Card className="space-y-3">
        <PeriodoPicker p={p} periods={['today', 'week', 'month', 'last_month', 'custom']} className="grid grid-cols-3 gap-1.5 sm:grid-cols-5" />
      </Card>
      {!r ? <Loading /> : <>
        <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
          {tiles.map(([label, value]) => (
            <Card key={label} className="!p-3">
              <p className={`text-xs ${ui.muted}`}>{label}</p>
              <p className="truncate text-lg font-extrabold text-blue-700 dark:text-blue-300">{value}</p>
            </Card>
          ))}
        </div>

        <Card className="space-y-2">
          <h3 className="font-bold">{t('shop.r.openNow')}</h3>
          <div className="flex flex-wrap gap-1.5 text-xs">
            {STATUSES.filter((s) => r.open?.[s]).map((s) => (
              <span key={s} className="rounded-full border border-slate-300 px-2.5 py-1 font-semibold dark:border-slate-700">{t(statusLabel(s))} · {r.open![s]}</span>
            ))}
            {!r.open && <span className={ui.muted}>{t('shop.empty')}</span>}
          </div>
        </Card>

        <Card className="space-y-2">
          <h3 className="font-bold">👷 {t('shop.r.techs')}</h3>
          {r.technicians.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('shop.r.noTechs')}</p> : (
            <ul className="divide-y divide-slate-100 text-sm dark:divide-slate-800">
              {r.technicians.map((x) => (
                <li key={x.id} className="space-y-1 py-2">
                  <div className="flex items-baseline justify-between gap-2">
                    <span className="min-w-0 truncate font-bold">{x.name}</span>
                    <span className="font-extrabold">{fmt(x.commission)}</span>
                  </div>
                  <p className={`text-xs ${ui.muted}`}>
                    {t('shop.r.techLine', { orders: x.orders, hours: Number(x.hours).toLocaleString(lang), labor: fmt(x.labor), returns: x.returns })}
                    {Number(x.std_hours) > 0 ? ` · ${t('shop.clock.std', { h: Number(x.std_hours).toLocaleString(lang) })}` : ''}
                  </p>
                  {Number(x.paid) > 0 && <p className="text-xs font-semibold text-emerald-700 dark:text-emerald-400">✓ {t('shop.r.paid', { amount: fmt(x.paid) })}</p>}
                  {r.can_pay && Number(x.commission) > Number(x.paid) && (pay?.id === x.id ? (
                    <div className="flex flex-wrap items-center gap-2 text-xs">
                      <input inputMode="decimal" value={pay.amount} onChange={(e) => setPay({ ...pay, amount: e.target.value })} aria-label={t('shop.r.pay')} className={`${ui.input} !w-28 !py-1`} />
                      <label className="flex items-center gap-1 cursor-pointer"><input type="checkbox" checked={pay.cash} onChange={(e) => setPay({ ...pay, cash: e.target.checked })} className="h-4 w-4" /> {t('shop.r.fromCash')}</label>
                      <button type="button" onClick={doPay} className={`${ui.btnPrimary} !px-2 !py-1 text-xs`}>✓</button>
                      <button type="button" onClick={() => setPay(null)} className={`${ui.btnGhost} !px-2 !py-1 text-xs`}>{t('prod.cancel')}</button>
                    </div>
                  ) : (
                    <button type="button" onClick={() => setPay({ id: x.id, amount: String(Number(x.commission) - Number(x.paid)), cash: true })}
                      className={`${ui.btnGhost} !px-2 !py-1 text-xs`}>💵 {t('shop.r.pay')}</button>
                  ))}
                  {r.can_set_commission ? (
                    <div className="flex items-center gap-2 text-xs">
                      <label htmlFor={`pct-${x.id}`} className={ui.muted}>{t('shop.r.commission')}</label>
                      <input id={`pct-${x.id}`} inputMode="decimal" value={pct[x.id] ?? String(Number(x.pct))} onChange={(e) => setPct({ ...pct, [x.id]: e.target.value })} className={`${ui.input} !w-20 !py-1`} />
                      <span>%</span>
                      {pct[x.id] !== undefined && <button type="button" onClick={() => savePct(x.id)} className={`${ui.btnPrimary} !px-2 !py-1 text-xs`}>✓</button>}
                    </div>
                  ) : <p className={`text-xs ${ui.muted}`}>{t('shop.r.commission')}: {Number(x.pct)}%</p>}
                </li>
              ))}
            </ul>
          )}
        </Card>
      </>}
    </div>
  );
}
