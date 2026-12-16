'use client';
import { useCallback, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { Skel } from '../../_nucleo/interfaz/fit';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { usePlanMoney, accountMoney } from '../../../plan-money';
import { useNotice } from '../../_nucleo/datos/notice';
import { NoticeBox } from '../../_nucleo/interfaz/aviso';
import { useLoadOnOpen } from '../../_nucleo/datos/sync';

type Charge = { charge: boolean; currency: string; days: number | null; until: string | null; amount: number | null };
type State = { contracted: number; collectors_used: number; supervisors_allowed: number; supervisors_used: number; price_bs: number; collector_bs: number; price_usd: number; collector_usd: number;
  now_bs: number; now_usd: number; pending_extra: number | null; pending_charge: Charge | null };

/** Plan de cobranza en calle: cobradores contratados, monto mensual y solicitud de cobradores adicionales.
 *  Solo se muestra en las empresas con este plan. */
export function StreetPlan({ orgId, onPrice }: { orgId: string; onPrice?: (bs: number | null) => void }) {
  const { t } = useT();
  const { street: money, isBo } = usePlanMoney();
  const [s, setS] = useState<State | null | undefined>(undefined);
  const [qty, setQty] = useState('1');
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useNotice();

  const load = useCallback(async () => {
    try { const r = await rpc<State | null>('my_street_state', { p_org: orgId }); setS(r); onPrice?.(r ? Number(r.now_bs) : null); } catch { setS(null); onPrice?.(null); }
  }, [orgId, onPrice]);
  useLoadOnOpen(load);

  if (s === undefined) return <Skel className="h-72 rounded-2xl" />;
  if (!s) return null;
  const send = async () => {
    const q = Math.floor(Number(qty));
    if (!q || q < 1) return;
    setBusy(true); setMsg(null);
    try {
      await rpc('street_request_collectors', { p_org: orgId, p_extra: q });
      setMsg({ ok: true, text: t('street.mine.sent') });
      await load();
    } catch { setMsg({ ok: false, text: t('street.mine.error') }); }
    setBusy(false);
  };

  return (
    <Card className="space-y-3">
      <h2 className="text-lg font-extrabold">🛵 {t('street.mine.title')}</h2>
      <ul className="space-y-1 text-sm font-semibold">
        <li>{t('street.mine.collectors', { n: s.contracted, used: s.collectors_used })}</li>
        <li>{t('street.mine.supervisors', { n: s.supervisors_allowed, used: s.supervisors_used })}</li>
        {/* Mensualidad de hoy, con el descuento vigente de la cuenta */}
        <li>{t('street.mine.price', { price: money(s.now_bs, s.now_usd) })}</li>
      </ul>
      {!isBo && <p className={`text-xs ${ui.muted}`}>{t('street.plan.tax')}</p>}
      {s.pending_extra ? (
        <div className="rounded-lg bg-amber-50 px-3 py-2 text-sm font-semibold text-amber-800 dark:bg-amber-500/10 dark:text-amber-200">
          <p>{t('street.mine.pending', { n: s.pending_extra })}</p>
          {s.pending_charge?.charge && s.pending_charge.amount != null && (
            <p className="mt-1 font-normal">{t('street.mine.prorate', {
              price: accountMoney(s.pending_charge.amount, s.pending_charge.currency),
              days: s.pending_charge.days ?? 0,
              date: s.pending_charge.until ? new Date(`${s.pending_charge.until}T12:00:00`).toLocaleDateString() : '' })}</p>
          )}
        </div>
      ) : (
        <div className="flex flex-wrap items-end gap-2">
          <label className="block">
            <span className={ui.label}>{t('street.mine.add', { price: money(s.collector_bs, s.collector_usd) })}</span>
            <input className={`${ui.input} w-28`} inputMode="numeric" value={qty} onChange={(e) => setQty(e.target.value.replace(/\D/g, ''))} aria-label={t('street.mine.qty')} />
          </label>
          <button type="button" disabled={busy} onClick={send} className={ui.btnPrimary}>{busy ? '…' : t('street.mine.send')}</button>
        </div>
      )}
      <NoticeBox msg={msg} variant="text" />
    </Card>
  );
}
