'use client';
import type { ReactNode } from 'react';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { money } from '../../_nucleo/datos/format';
import { RATING_DOT } from '../../collector/loan-form';
import { freqDe } from '../../collector/credit-card';
import { IconClose, IconCheck, EN_LINEA } from '../../../icons';

/** Lo que muestra un préstamo en calle en las listas del administrador y del supervisor */
export type LoanLine = {
  order_id: string; created_at: string; customer: string; route: string | null; collector: string | null; branch: string; currency: string;
  principal: number; interest: number; total: number; installments: number; every_days: number;
  reasons: string[]; approval: string; status: string; balance: number; rating: string;
};

/** Un préstamo en calle: cliente, ruta, monto, cuotas, estado y motivos de revisión. `children`: las acciones de quien lo ve. */
export function LoanRow({ l, showBranch, children }: { l: LoanLine; showBranch: boolean; children?: ReactNode }) {
  const { t, lang } = useT();
  const fmt = (n: number) => money(Number(n), l.currency, lang);
  return (
    <li className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
      <div className="flex flex-wrap items-start justify-between gap-2">
        <div className="min-w-0">
          <p className="flex items-center gap-1.5 font-bold">
            <span className={`inline-block h-2.5 w-2.5 rounded-full ${RATING_DOT[l.rating] ?? RATING_DOT.new}`} title={t(`rating.${l.rating}` as DictKey)} />{l.customer}
          </p>
          <p className={`text-xs ${ui.muted}`}>🛵 {l.route ?? '—'} · {l.collector ?? '—'}{showBranch ? ` · ${l.branch}` : ''} · {new Date(l.created_at).toLocaleDateString(lang)}</p>
        </div>
        <div className="text-end">
          <p className="font-extrabold">{fmt(l.principal)} <span className={`text-xs font-semibold ${ui.muted}`}>+{Number(l.interest)} %</span></p>
          <p className={`text-xs ${ui.muted}`}>{l.installments} × {t(`card.f.${freqDe(l.every_days)}` as DictKey)} · {t('loan.total')} {fmt(l.total)}</p>
        </div>
      </div>
      <div className="flex flex-wrap items-center gap-1.5 text-[11px] font-bold">
        {l.status === 'cancelled' ? <span className="rounded-full bg-slate-200 px-2 py-0.5 dark:bg-slate-800">{t('loan.st.cancelled')}</span>
          : l.approval === 'rejected' ? <span className="rounded-full bg-red-100 px-2 py-0.5 text-red-700 dark:bg-red-500/15 dark:text-red-300">{t('loan.st.rejected')}</span>
          : l.approval === 'pending_supervisor' ? <span className="rounded-full bg-amber-100 px-2 py-0.5 text-amber-700 dark:bg-amber-500/15 dark:text-amber-300">{t('loan.st.pending')}</span>
          : Number(l.balance) <= 0 ? <span className="rounded-full bg-emerald-100 px-2 py-0.5 text-emerald-700 dark:bg-emerald-500/15 dark:text-emerald-300">{t('loan.st.paid')}</span>
          : <span className="rounded-full bg-blue-100 px-2 py-0.5 text-blue-700 dark:bg-blue-500/15 dark:text-blue-300">{t('loan.st.active', { amount: fmt(l.balance) })}</span>}
        {l.reasons.map((r) => <span key={r} className="rounded-full border border-amber-300 px-2 py-0.5 text-amber-700 dark:text-amber-300">{t(`loan.r.${r}` as DictKey)}</span>)}
      </div>
      {children}
    </li>
  );
}

/** Rechazar / aprobar un préstamo que espera aprobación */
export function LoanDecideButtons({ busy, onDecide }: { busy: boolean; onDecide: (approve: boolean) => void }) {
  const { t } = useT();
  return (
    <div className="grid grid-cols-2 gap-2">
      <button type="button" disabled={busy} onClick={() => onDecide(false)} className={`${ui.btnGhost} !py-2 text-sm`}><IconClose className="inline-block h-4 w-4 align-[-3px]" /> {t('loan.reject')}</button>
      <button type="button" disabled={busy} onClick={() => onDecide(true)} className={`${ui.btnPrimary} !py-2 text-sm`}><IconCheck className={EN_LINEA} /> {t('loan.approve')}</button>
    </div>
  );
}
