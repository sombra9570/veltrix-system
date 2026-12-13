'use client';
import { useT } from '../../i18n';
import { ui } from '../../site-header';
import { FitText } from '../_nucleo/interfaz/fit';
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
        const debt = k.installments.reduce((s, i) => s + Math.max(0, Number(i.amount) - Number(i.paid)), 0);
        const lateTxt = tone === 'red' ? 'text-red-600 dark:text-red-400' : tone === 'amber' ? 'text-amber-700 dark:text-amber-300' : 'text-blue-700 dark:text-blue-300';
        return (
        <div key={k.id} className={`flex min-h-0 flex-1 flex-col gap-2 rounded-xl p-2 ${border}`}>
          {/* Encabezado: a la izquierda fecha, capital y total con interés; al frente valor de la cuota, deuda y atrasos */}
          <dl className="grid shrink-0 grid-cols-2 gap-x-3 gap-y-1.5 rounded-lg bg-slate-50 px-3 py-2 dark:bg-slate-950/60">
            <Dato label={t('loan.creditDate')} value={new Date(k.created).toLocaleDateString(lang)} />
            <Dato label={t('card.hValue')} value={fmt(Number(k.installments[0]?.amount ?? 0))} end />
            <Dato label={t('card.hCapital')} value={k.principal == null ? '—' : fmt(Number(k.principal))} />
            <Dato label={t('card.hDebt')} value={fmt(debt)} end />
            <Dato label={t('card.hTotal')} value={fmt(Number(k.total))} />
            <Dato label={t('card.hLate')} value={String(late)} end color={lateTxt} />
          </dl>
          <CreditCard tone={tone} credit={k} liqs={liqs} today={today} fmt={fmt} readOnly={locked} onReverse={onReverse ? (ns) => onReverse(k.id, ns) : undefined} onSave={(amount, method, kind) => onSave(k.id, amount, method, kind)} payKinds={payKinds} />
        </div>
        );
      })}
    </div>
  );
}

/** Un dato del encabezado: el nombre arriba y la cifra debajo, en una sola línea que se achica si no cabe */
function Dato({ label, value, end = false, color = 'text-blue-700 dark:text-blue-300' }: { label: string; value: string; end?: boolean; color?: string }) {
  return (
    <div className={`min-w-0 ${end ? 'text-right' : ''}`}>
      <dt className={`text-xs leading-tight ${ui.muted}`}>{label}</dt>
      <dd className={`leading-tight ${color}`}><FitText className="text-base font-extrabold">{value}</FitText></dd>
    </div>
  );
}
