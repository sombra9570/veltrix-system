'use client';
import { useState } from 'react';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { parseAmount } from '../../_nucleo/datos/format';

/** Gasto de ruta: el mismo formulario para el cobrador y para el supervisor (cada uno lo guarda con su propia función) */
export function ExpenseForm({ onDone }: { onDone: (amount: number, description: string) => void }) {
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
