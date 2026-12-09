'use client';
import { useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { money } from '../../_nucleo/datos/format';
import { Loading } from '../../_nucleo/interfaz/fit';

// Lotes con saldo de la sucursal: lo que vence primero aparece arriba y sale primero.
type Lot = { id: string; product: string; unit: string; qty: number; cost: number | null; expires_on: string | null };

const SOON_DAYS = 30;
const DAY_MS = 86_400_000;

export function LotesTab({ branchId, currency }: { branchId: string; currency: string }) {
  const { t, lang } = useT();
  const [res, setRes] = useState<{ branch: string; lots: Lot[] } | null>(null);

  useEffect(() => {
    rpc<Lot[]>('inv_lots_list', { p_branch: branchId }).then((lots) => setRes({ branch: branchId, lots })).catch(() => setRes({ branch: branchId, lots: [] }));
  }, [branchId]);

  if (res?.branch !== branchId) return <Loading />;
  const lots = res.lots;
  if (lots.length === 0) return <Card><p className={`text-sm ${ui.muted}`}>{t('inv.lots.none')}</p></Card>;

  const today = new Date().setHours(0, 0, 0, 0);
  const status = (d: string | null) => {
    if (!d) return null;
    const days = (new Date(`${d}T00:00:00`).getTime() - today) / DAY_MS;
    return days < 0 ? 'expired' : days <= SOON_DAYS ? 'soon' : null;
  };

  return (
    <Card className="divide-y divide-slate-200 !p-0 dark:divide-slate-800">
      {lots.map((l) => {
        const st = status(l.expires_on);
        return (
          <div key={l.id} className="flex items-center justify-between gap-3 p-3">
            <div className="min-w-0">
              <p className="truncate text-sm font-semibold">{l.product}</p>
              <p className={`text-xs ${ui.muted}`}>
                {Number(l.qty).toLocaleString(lang, { maximumFractionDigits: 3 })} {l.unit}
                {l.cost != null ? ` · ${money(Number(l.cost), currency, lang)}` : ''}
              </p>
            </div>
            <div className="shrink-0 text-right text-xs">
              <p className={st === 'expired' ? 'font-bold text-red-500' : st === 'soon' ? 'font-bold text-amber-500' : ui.muted}>
                {l.expires_on ? `${t('inv.lots.expires')} ${new Date(`${l.expires_on}T00:00:00`).toLocaleDateString(lang)}` : t('inv.lots.noExpiry')}
              </p>
              {st && <p className={st === 'expired' ? 'text-red-500' : 'text-amber-500'}>{t(st === 'expired' ? 'inv.lots.expired' : 'inv.lots.soon')}</p>}
            </div>
          </div>
        );
      })}
    </Card>
  );
}
