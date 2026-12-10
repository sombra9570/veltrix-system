'use client';
import { useT } from '../../i18n';
import type { DictKey } from '../../i18n/es';
import { ui } from '../../site-header';
import { CreditCard, freqOf, type Credit, type Freq, type Method } from './credit-card';
import type { LoanPolicy } from './loan-form';

export function Credits({ only, c, filter, today, policy, fmt, onSave, locked = false, onReverse, liqs, payKinds }: {
  liqs?: string[]; only?: string; locked?: boolean; onReverse?: (order: string, ns: number[]) => Promise<void> | void;
  c: { credits?: Credit[] }; filter: Freq | 'all'; today: string; policy?: LoanPolicy; fmt: (n: number) => string;
  onSave: (order: string, amount: number, method: Method, kind?: 'installment' | 'partial') => void;
  payKinds?: { installment: boolean; partial: boolean };
}) {
  const { t, lang } = useT();
  const all = c.credits ?? [];
  const list = all.filter((k) => (only ? k.id === only : filter === 'all' || freqOf(k) === filter));
  if (all.length === 0) return <p className={`text-xs ${ui.muted}`}>{t('card.noCards')}</p>;
  return (
    <div className="flex h-full min-h-0 flex-col gap-3">
      {list.map((k) => {
        // Atraso contado desde las fechas del crédito: borde rojo al llegar al tope de su frecuencia
        const late = k.installments.filter((i) => i.due < today && Number(i.amount) - Number(i.paid) > 0.004).length;
        const f = freqOf(k);
        const limit = Number((policy as Record<string, number> | undefined)?.[`late_${f}`] ?? ({ daily: 10, weekly: 2, biweekly: 1, monthly: 1 })[f]);
        // Amarillo desde 2 atrasos antes del tope en cuotas diarias (8 de 10); en las demás, desde el primer atraso
        const warn = f === 'daily' ? Math.max(1, limit - 2) : 1;
        const border = late >= limit && limit > 0 ? 'border-4 border-red-500' : late >= warn ? 'border-4 border-amber-400' : 'border-4 border-blue-500';
        const tone: 'red' | 'amber' | 'ok' = late >= limit && limit > 0 ? 'red' : late >= warn ? 'amber' : 'ok';
        return (
        <div key={k.id} className={`flex min-h-0 flex-1 flex-col gap-2 rounded-xl p-2 ${border}`}>
          {late > 0 && (
            <p className={`shrink-0 text-xs font-bold ${late >= limit ? 'text-red-600 dark:text-red-400' : late >= warn ? 'text-amber-700 dark:text-amber-300' : 'text-blue-700 dark:text-blue-300'}`}>
              {late >= limit ? '🚨' : late >= warn ? '⚠️' : '•'} {t('card.lateN', { n: late })}
            </p>
          )}
          {all.length > 1 && (
            <p className="shrink-0 text-xs font-bold text-blue-700 dark:text-blue-300">💳 {t('card.creditN', { n: all.indexOf(k) + 1, total: all.length })}</p>
          )}
          {/* Encabezado como la tarjeta de papel: fecha, valor de cada cuota y total */}
          <div className="grid shrink-0 grid-cols-2 gap-x-3 gap-y-1 rounded-lg bg-slate-50 px-3 py-2 text-xs dark:bg-slate-950/60">
            <p><span className={ui.muted}>{t('card.hDate')}: </span><span className="font-bold text-blue-700 dark:text-blue-300">{new Date(k.created).toLocaleDateString(lang)}</span></p>
            <p className="text-right"><span className={ui.muted}>{t('card.hValue')}: </span><span className="font-bold text-blue-700 dark:text-blue-300">{fmt(Number(k.installments[0]?.amount ?? 0))}</span></p>
            <p className="col-span-2"><span className={ui.muted}>{t('loan.count')}: </span><span className="font-bold text-blue-700 dark:text-blue-300">{k.installments.length}</span><span className={ui.muted}> · {t(`card.f.${f}` as DictKey)} · </span><span className="font-bold">{fmt(Number(k.total))}</span></p>
          </div>
          <CreditCard tone={tone} credit={k} liqs={liqs} today={today} fmt={fmt} readOnly={locked} onReverse={onReverse ? (ns) => onReverse(k.id, ns) : undefined} onSave={(amount, method, kind) => onSave(k.id, amount, method, kind)} payKinds={payKinds} />
        </div>
        );
      })}
    </div>
  );
}

