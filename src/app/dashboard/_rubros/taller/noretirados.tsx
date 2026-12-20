'use client';
// Servicio técnico: equipos no retirados. Órdenes Terminadas que el cliente aún no recoge: desde cuándo están listas,
// hasta cuándo puede retirarlas (plazo que fija la empresa en el panel de permisos) y cuánto debe.
// Se le avisa por WhatsApp y queda anotado (cuántos avisos y cuándo); el aviso vuelve a tocar cada tantos días como fijó la empresa.
// Las reglas las aplica la base (wo_unclaimed, wo_unclaimed_notice).
import { useCallback, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { Loading } from '../../_nucleo/interfaz/fit';
import { useLoadOnOpen } from '../../_nucleo/datos/sync';
import { dayLabel, money } from '../../_nucleo/datos/format';
import { openWa, publicLink, woError } from './tipos';

type Item = {
  id: string; no: string; token: string; customer: string; phone: string | null; asset: string; identifier: string | null;
  ready_at: string; days: number; until: string | null; overdue: boolean; notice_due: boolean; notices: number; notified_at: string | null;
  currency: string; invoiced: boolean; total: number; due: number | null;
};
type Data = { notice_days: number | null; limit_days: number | null; list: Item[] };

export function WorkshopUnclaimed({ branchId, flash, onOpen }: {
  branchId: string; flash: (ok: boolean, text: string) => void; onOpen: (id: string) => void;
}) {
  const { t, lang } = useT();
  const [data, setData] = useState<Data | null>(null);

  const load = useCallback(async () => {
    try { setData(await rpc<Data>('wo_unclaimed', { p_branch: branchId })); }
    catch (e) { flash(false, woError((e as Error).message, t)); }
  }, [branchId, flash, t]);
  useLoadOnOpen(load);

  // WhatsApp se abre al tocar; el aviso queda anotado en la base
  const notify = (r: Item) => {
    const fmt = (n: number) => money(n, r.currency, lang);
    const pending = r.invoiced ? r.due ?? 0 : r.total;
    openWa(r.phone, [
      t('shop.waHelloName', { name: r.customer }),
      t('unc.waReady', { asset: [r.asset, r.identifier].filter(Boolean).join(' · '), date: new Date(r.ready_at).toLocaleDateString(lang) }),
      pending > 0 ? `💵 ${t('unc.waDue', { amount: fmt(pending) })}` : '',
      r.until ? `📦 ${t(r.overdue ? 'unc.over' : 'unc.until', { date: dayLabel(r.until, lang) })}` : '',
      `🔗 ${t('shop.waLink')} ${publicLink(r.token)}`,
    ].filter(Boolean).join('\n'));
    void rpc('wo_unclaimed_notice', { p_wo: r.id }).then(load).catch((e) => flash(false, woError((e as Error).message, t)));
  };

  if (data === null) return <Loading />;
  return (
    <div className="space-y-3">
      <p className={`text-xs ${ui.muted}`}>
        {data.limit_days ? t('unc.policy', { limit: data.limit_days }) : t('unc.noLimit')}
        {data.notice_days ? ` · ${t('unc.policyNotice', { n: data.notice_days })}` : ''}
      </p>
      {data.list.length === 0 ? <Card><p className={`text-sm ${ui.muted}`}>{t('unc.empty')}</p></Card> : (
        <ul className="space-y-2">
          {data.list.map((r) => {
            const pending = r.invoiced ? r.due ?? 0 : r.total;
            return (
              <li key={r.id}>
                <Card className={`flex items-center gap-3 !p-4 ${r.overdue ? 'border-red-300 dark:border-red-500/40' : ''}`}>
                  <button type="button" onClick={() => onOpen(r.id)} className="min-w-0 flex-1 text-start cursor-pointer">
                    <p className="truncate font-bold">{r.asset || r.customer}</p>
                    {r.identifier && <p className="truncate font-mono text-xs font-semibold text-blue-700 dark:text-blue-300">{r.identifier}</p>}
                    <p className={`truncate text-xs ${ui.muted}`}>{r.customer} · {t('unc.days', { n: r.days })}</p>
                    {r.until && (
                      <p className={`text-xs font-semibold ${r.overdue ? 'text-red-600 dark:text-red-400' : 'text-blue-700 dark:text-blue-300'}`}>
                        📦 {t(r.overdue ? 'unc.over' : 'unc.until', { date: dayLabel(r.until, lang) })}
                      </p>
                    )}
                    {pending > 0 && <p className="text-xs font-semibold">💵 {t('unc.due', { amount: money(pending, r.currency, lang) })}</p>}
                    {r.notified_at && <p className={`text-[11px] ${ui.muted}`}>✓ {t('unc.notified', { n: r.notices, date: new Date(r.notified_at).toLocaleDateString(lang) })}</p>}
                  </button>
                  {r.phone && (
                    <button type="button" onClick={() => notify(r)} className={`${r.notice_due ? ui.btnPrimary : ui.btnGhost} shrink-0 !py-2 text-xs`}>
                      💬 {t('unc.notify')}
                    </button>
                  )}
                </Card>
              </li>
            );
          })}
        </ul>
      )}
    </div>
  );
}
