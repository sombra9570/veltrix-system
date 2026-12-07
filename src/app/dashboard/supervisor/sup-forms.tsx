'use client';
import { useState } from 'react';
import { rpc } from '../../../lib/supabase';
import { ui } from '../../site-header';
import { useT } from '../../i18n';
import { parseAmount } from '../_nucleo/datos/format';

/* Gasto de ruta e inversión del supervisor: mismas pantallas que el cobrador, con funciones propias del supervisor */
export function SupExpenseForm({ onDone }: { onDone: (amount: number, description: string) => void }) {
  const { t } = useT();
  const [amount, setAmount] = useState('');
  const [desc, setDesc] = useState('');
  const n = parseAmount(amount);
  const invalid = Number.isNaN(n) || n <= 0 || !desc.trim();
  return (
    <div className="space-y-4">
      <h2 className="text-lg font-bold">⛽ {t('col.addExpense')}</h2>
      <p className={`text-sm ${ui.muted}`}>{t('col.expenseHint')}</p>
      <div>
        <label className={ui.label}>{t('cash.amount')}</label>
        <input inputMode="decimal" autoFocus value={amount} onChange={(e) => setAmount(e.target.value)} className={ui.input} />
      </div>
      <div>
        <label className={ui.label}>{t('cash.reason')}</label>
        <input value={desc} onChange={(e) => setDesc(e.target.value)} maxLength={200} className={ui.input} />
      </div>
      <button type="button" disabled={invalid} onClick={() => onDone(Math.round(n * 100) / 100, desc.trim())} className={`${ui.btnPrimary} w-full py-3`}>
        {t('cash.addMovement')}
      </button>
    </div>
  );
}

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
  const cls = 'w-full rounded-xl border border-red-300 px-3 py-2 text-sm font-bold text-red-600 cursor-pointer disabled:opacity-50 dark:border-red-500/40 dark:text-red-400';
  return (
    <div className="space-y-2 border-t border-slate-200 pt-3 dark:border-slate-800">
      {canCredits && credits.map((k, i) => (
        <button key={k.id} type="button" disabled={busy} onClick={() => run('sup_delete_credit', { p_route: routeId, p_order: k.id }, 'credit')} className={cls}>🗑️ {t('col.delCredit')} {credits.length > 1 ? i + 1 : ''}</button>
      ))}
      {canCustomer && <button type="button" disabled={busy} onClick={() => run('sup_delete_customer', { p_route: routeId, p_customer: customerId }, 'customer')} className={cls}>🗑️ {t('col.delCustomer')}</button>}
    </div>
  );
}
