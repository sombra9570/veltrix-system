'use client';
import { useState } from 'react';
import { rpc } from '../../../lib/supabase';
import { ui } from '../../site-header';
import { useT } from '../../i18n';
import { parseAmount } from '../_nucleo/datos/format';
import { DeleteButtons } from '../_rubros/cobranza/delete-buttons';

/* Inversión del supervisor en la ruta (el gasto de ruta es el mismo formulario del cobrador: _rubros/cobranza/expense-form) */
export function SupInvestForm({ onDone }: { onDone: (amount: number, note: string) => void }) {
  const { t } = useT();
  const [amount, setAmount] = useState('');
  const [note, setNote] = useState('');
  const n = parseAmount(amount);
  const invalid = Number.isNaN(n) || n <= 0;
  return (
    <div className="space-y-4">
      <h2 className="text-lg font-bold">➕ {t('fund.invest')}</h2>
      <div>
        <label className={ui.label}>{t('cash.amount')}</label>
        <input inputMode="decimal" autoFocus value={amount} onChange={(e) => setAmount(e.target.value)} className={ui.input} />
      </div>
      <input placeholder={t('cust.notes')} value={note} onChange={(e) => setNote(e.target.value)} className={ui.input} />
      <button type="button" disabled={invalid} onClick={() => onDone(Math.round(n * 100) / 100, note.trim())} className={`${ui.btnPrimary} w-full py-3`}>
        ➕ {t('fund.invest')}
      </button>
    </div>
  );
}

export function SupDeleteActions({ routeId, customerId, credits, canCredits, canCustomer, onDone, onError }: {
  routeId: string; customerId: string; credits: { id: string }[]; canCredits: boolean; canCustomer: boolean;
  onDone: (what: 'credit' | 'customer') => void; onError: (m: string) => void;
}) {
  const { t } = useT();
  const [busy, setBusy] = useState(false);
  if (!canCredits && !canCustomer) return null;
  const run = async (fn: string, args: Record<string, string>, what: 'credit' | 'customer') => {
    if (!window.confirm(t('col.delConfirm'))) return;
    setBusy(true);
    try { await rpc(fn, args); onDone(what); }
    catch (e) {
      const m = (e as Error).message;
      onError(m.includes('REPORT_ALREADY_SENT') ? t('rep.sent') : m.includes('AFTER_CLOSE') ? t('col.delClosed') : m.includes('CUSTOMER_HAS_DEBT') ? t('col.delDebt') : m.includes('LOAN_NO_PERMISSION') ? t('loan.e.perm') : m.includes('cobros') ? t('col.delPaid') : t('err.generic'));
    } finally { setBusy(false); }
  };
  return (
    <DeleteButtons credits={credits} canCredits={canCredits} canCustomer={canCustomer} disabled={busy}
      onCredit={(id) => run('sup_delete_credit', { p_route: routeId, p_order: id }, 'credit')}
      onCustomer={() => run('sup_delete_customer', { p_route: routeId, p_customer: customerId }, 'customer')} />
  );
}
