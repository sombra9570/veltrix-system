'use client';
import { ui } from '../../site-header';
import { useT } from '../../i18n';

export type DayRow = { day: string; cash: number; digital: number; payments: number; lent: number; expenses: number; cut_at: string | null };

/* ---------- Cobrado y prestado por día, y total de la semana / desde la liquidación ---------- */
export function DaysTable({ days, fmt }: { days: DayRow[]; fmt: (n: number) => string }) {
  const { t, lang } = useT();
  const tot = days.reduce((a, d) => ({ cash: a.cash + Number(d.cash), lent: a.lent + Number(d.lent), exp: a.exp + Number(d.expenses) }), { cash: 0, lent: 0, exp: 0 });
  const week = days.slice(0, 7).reduce((a, d) => ({ cash: a.cash + Number(d.cash), lent: a.lent + Number(d.lent) }), { cash: 0, lent: 0 });
  return (
    <div className="overflow-x-auto">
      <table className="w-full text-sm">
        <thead><tr className="border-b-2 border-blue-200 text-left text-[11px] font-bold uppercase text-blue-600 dark:text-blue-400 dark:border-blue-500/30">
          <th className="py-1">{t('day.date')}</th><th className="py-1 text-end">{t('col.cash')}</th><th className="py-1 text-end">{t('loan.lent')}</th><th className="py-1 text-end">{t('col.expenses')}</th>
        </tr></thead>
        <tbody className="divide-y divide-blue-100 dark:divide-blue-500/15">
          {days.map((d) => (
            <tr key={d.day}>
              <td className="py-1 font-semibold capitalize text-blue-700 dark:text-blue-300">{new Date(d.day + 'T12:00:00').toLocaleDateString(lang, { weekday: 'short', day: '2-digit', month: '2-digit' })}</td>
              <td className="py-1 text-end font-semibold text-blue-700 dark:text-blue-300">{fmt(d.cash)}</td>
              <td className="py-1 text-end font-semibold text-violet-600 dark:text-violet-400">{fmt(d.lent)}</td>
              <td className="py-1 text-end text-red-600 dark:text-red-400">{fmt(d.expenses)}</td>
            </tr>
          ))}
        </tbody>
        <tfoot className="text-sm font-extrabold text-blue-700 dark:text-blue-300">
          <tr className="border-t-2 border-blue-200 dark:border-blue-500/30"><td className="py-1">{t('day.week')}</td><td className="py-1 text-end">{fmt(week.cash)}</td><td className="py-1 text-end">{fmt(week.lent)}</td><td /></tr>
          <tr><td className="py-1">{t('day.sinceLiqShort')}</td><td className="py-1 text-end">{fmt(tot.cash)}</td><td className="py-1 text-end">{fmt(tot.lent)}</td><td className="py-1 text-end">{fmt(tot.exp)}</td></tr>
        </tfoot>
      </table>
    </div>
  );
}

