'use client';
import { useCallback, useEffect, useState } from 'react';
import { rpc } from '../../lib/supabase';
import { Card } from './shell';
import { ui } from '../site-header';
import { useT } from '../i18n';

type Item = { id: string; amount: number; description: string | null; at: string; by: string | null; voided: boolean };

/** Gastos del período abierto de una ruta. Quien tenga el permiso "Eliminar gastos" puede anular uno (antes de la liquidación). */
export function ExpenseList({ routeId, fmt, onChanged, onError }: {
  routeId: string; fmt: (n: number) => string; onChanged?: () => void | Promise<void>; onError?: (text: string) => void;
}) {
  const { t, lang } = useT();
  const [data, setData] = useState<{ can_delete: boolean; items: Item[] } | null>(null);
  const [ask, setAsk] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const load = useCallback(async () => {
    try { setData(await rpc<{ can_delete: boolean; items: Item[] }>('route_expenses', { p_route: routeId })); } catch { setData(null); }
  }, [routeId]);
  useEffect(() => { void load(); }, [load]);
  if (!data || data.items.length === 0) return null;
  const del = async (id: string) => {
    setBusy(true);
    try { await rpc('route_delete_expense', { p_route: routeId, p_id: id }); setAsk(null); await load(); await onChanged?.(); }
    catch (e) {
      const m = (e as Error).message;
      onError?.(m.includes('AFTER_CLOSE') ? t('col.delClosed') : m.includes('LOAN_NO_PERMISSION') ? t('loan.e.perm') : t('err.generic'));
    } finally { setBusy(false); }
  };
  return (
    <Card className="space-y-2">
      <h2 className="font-bold">⛽ {t('cx.sum.expenses')}</h2>
      <ul className="divide-y divide-slate-200 dark:divide-slate-800">
        {data.items.map((x) => (
          <li key={x.id} className="py-2">
            <div className={`flex items-center justify-between gap-3 ${x.voided ? 'line-through opacity-50' : ''}`}>
              <span className="min-w-0 text-sm">
                <span className="block truncate font-semibold">{x.description || '—'}</span>
                <span className={`text-xs ${ui.muted}`}>{x.by ?? '—'} · {new Date(x.at).toLocaleString(lang, { dateStyle: 'short', timeStyle: 'short' })}</span>
              </span>
              <b className="shrink-0">{fmt(Number(x.amount))}</b>
              {data.can_delete && !x.voided && (
                <button type="button" disabled={busy} onClick={() => setAsk(x.id)} aria-label={t('perm.collector.delete_expenses')} className="shrink-0 cursor-pointer text-lg disabled:opacity-50">🗑️</button>
              )}
            </div>
            {ask === x.id && (
              <div className="mt-2 space-y-2 rounded-xl border border-red-300 p-3 dark:border-red-500/40">
                <p className="text-sm">{t('col.delConfirm')}</p>
                <div className="grid grid-cols-2 gap-2">
                  <button type="button" onClick={() => setAsk(null)} className={ui.btnGhost}>{t('card.cancel')}</button>
                  <button type="button" disabled={busy} onClick={() => del(x.id)} className="cursor-pointer rounded-xl bg-red-600 px-3 py-2 text-sm font-bold text-white disabled:opacity-50">🗑️ {t('perm.collector.delete_expenses')}</button>
                </div>
              </div>
            )}
          </li>
        ))}
      </ul>
    </Card>
  );
}
