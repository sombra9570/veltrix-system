'use client';
import type { ReactNode } from 'react';
import { useT } from '../../../i18n';

const CLS = 'w-full rounded-xl border border-red-300 px-3 py-2 text-sm font-bold text-red-600 cursor-pointer disabled:opacity-50 dark:border-red-500/40 dark:text-red-400';

/**
 * Botones para borrar un crédito (uno por crédito; con varios se numeran #1, #2…) o el cliente, iguales para el cobrador
 * y el supervisor. Cada uno los muestra según sus permisos y borra con su propia función. `children`: lo que va arriba (un error).
 */
export function DeleteButtons({ credits, canCredits, canCustomer, disabled, onCredit, onCustomer, children }: {
  credits: { id: string }[]; canCredits: boolean; canCustomer: boolean; disabled: boolean;
  onCredit: (id: string) => void; onCustomer: () => void; children?: ReactNode;
}) {
  const { t } = useT();
  return (
    <div className="space-y-2 border-t border-slate-200 pt-3 dark:border-slate-800">
      {children}
      {canCredits && credits.map((k, i) => (
        <button key={k.id} type="button" disabled={disabled} onClick={() => onCredit(k.id)} className={CLS}>🗑️ {t('col.delCredit')} {credits.length > 1 ? `#${i + 1}` : ''}</button>
      ))}
      {canCustomer && <button type="button" disabled={disabled} onClick={onCustomer} className={CLS}>🗑️ {t('col.delCustomer')}</button>}
    </div>
  );
}
