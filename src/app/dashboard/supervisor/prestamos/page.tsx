'use client';
import { useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { LoanRow, LoanDecideButtons } from '../../_rubros/cobranza/loan-row';
import { useBoard, type SLoan } from '../board';
import { Loading } from '../../_nucleo/interfaz/fit';
import { useManyBranches } from '../../_nucleo/organizacion/many-branches';
import { useNotice } from '../../_nucleo/datos/notice';
import { NoticeBox } from '../../_nucleo/interfaz/aviso';

// Préstamos de las sucursales del supervisor: aprueba o rechaza si el administrador le dio el permiso.
export default function SupervisorLoans() {
  const { t } = useT();
  const manyBranches = useManyBranches(); // con una sola sucursal no se nombra
  const { board, error, load } = useBoard();
  const [busy, setBusy] = useState('');
  const [msg, setMsg] = useNotice();

  if (!board) return error ? <Card><p className={`text-sm ${ui.muted}`}>{error}</p></Card> : <Loading />;
  const canApprove = (l: SLoan) => board.branches.find((b) => b.id === l.branch_id)?.can_approve;
  const pending = board.loans.filter((l) => l.approval === 'pending_supervisor' && l.status === 'confirmed');
  const others = board.loans.filter((l) => !(l.approval === 'pending_supervisor' && l.status === 'confirmed'));

  const decide = async (l: SLoan, ok: boolean) => {
    setBusy(l.order_id); setMsg(null);
    try {
      await rpc('decide_street_loan', { p_order: l.order_id, p_approve: ok, p_reason: ok ? null : t('cust.rejected') });
      setMsg({ ok: true, text: ok ? t('loan.approved') : t('loan.rejected') }); await load();
    } catch (e) {
      const m = (e as Error).message;
      setMsg({ ok: false, text: m.includes('ROUTE_NO_PERMISSION') ? t('loan.e.perm') : t('err.generic') });
    } finally { setBusy(''); }
  };

  const reschedule = async (order: string) => {
    const d = Number(window.prompt(t('loan.reschedulePrompt'), '7'));
    if (!Number.isInteger(d) || d < 1) return;
    setBusy(order); setMsg(null);
    try { const n = await rpc<number>('reschedule_loan', { p_order: order, p_days: d }); setMsg({ ok: true, text: t('loan.rescheduled', { n, days: d }) }); await load(); }
    catch (e) { const m = (e as Error).message; setMsg({ ok: false, text: m.includes('LOAN_NO_PERMISSION') ? t('loan.e.perm') : t('err.generic') }); }
    finally { setBusy(''); }
  };

  return (
    <div className="space-y-5">
      <h1 className="text-xl font-extrabold sm:text-2xl">💸 {t('nav.loans')}</h1>
      <NoticeBox msg={msg} />
      {pending.length > 0 && (
        <Card className="space-y-3">
          <h2 className="font-bold">⏳ {t('loan.toApprove', { n: pending.length })}</h2>
          <ul className="space-y-2">
            {pending.map((l) => <LoanRow key={l.order_id} l={l} showBranch={manyBranches}>{canApprove(l) ? <LoanDecideButtons busy={busy === l.order_id} onDecide={(ok) => decide(l, ok)} /> : <p className={`text-[11px] ${ui.muted}`}>🔒 {t('sup.noApprove')}</p>}</LoanRow>)}
          </ul>
        </Card>
      )}
      <Card className="space-y-3">
        <h2 className="font-bold">📒 {t('loan.list')}</h2>
        {others.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('loan.none')}</p> : <ul className="space-y-2">{others.map((l) => <LoanRow key={l.order_id} l={l} showBranch={manyBranches}>{
          l.status === 'confirmed' && l.approval !== 'rejected' && Number(l.balance) > 0 ? (
            <button type="button" disabled={busy === l.order_id} onClick={() => reschedule(l.order_id)} className="text-xs font-bold text-blue-600 cursor-pointer dark:text-blue-400">📅 {t('loan.reschedule')}</button>
          ) : undefined}</LoanRow>)}</ul>}
      </Card>
    </div>
  );
}
