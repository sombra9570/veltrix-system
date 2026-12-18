'use client';
/* ------------------------------------------------------------------
 * Estado de cuenta del cliente para cobranza en calle.
 *  - Se arma en el teléfono con los créditos que ya tiene la ruta (funciona sin señal).
 *  - El botón va debajo de la tarjeta del cliente (pestaña Cuentas), sin cambiar la tarjeta; se usa en cualquier momento.
 *  - Solo lo ve quien tiene el permiso "Enviar estado de cuenta por WhatsApp".
 * ------------------------------------------------------------------ */
import { useState } from 'react';
import { ui } from '../../site-header';
import { useT } from '../../i18n';
import { copyText } from '../../copy';
import { dayLabel, whatsappLink } from '../_nucleo/datos/format';
import type { Credit } from './credit-card';
import type { T } from '../_nucleo/ventas/receipt';

const r2 = (n: number) => Math.round(n * 100) / 100;

export type StatementCustomer = { name: string; phone: string | null; credits?: Credit[] };

/** Texto del estado de cuenta: por crédito lo pagado, el saldo, las cuotas pagadas, las atrasadas y la próxima */
export function statementText(c: StatementCustomer, o: { branch: string; today: string; fmt: (n: number) => string; t: T; lang: string }): string {
  const { t, fmt, lang, today } = o;
  const lines: string[] = [`*${t('st.title')}*`, o.branch, `${t('rc.customer')}: ${c.name}`, dayLabel(today, lang)];
  let total = 0;
  for (const k of c.credits ?? []) {
    const ins = [...k.installments].sort((a, b) => a.n - b.n);
    const owed = r2(ins.reduce((s, i) => s + Number(i.amount), 0));
    const paid = r2(ins.reduce((s, i) => s + Number(i.paid), 0));
    const left = r2(owed - paid);
    if (left <= 0) continue;
    total = r2(total + left);
    const open = ins.filter((i) => r2(Number(i.amount) - Number(i.paid)) > 0);
    const late = open.filter((i) => i.due < today);
    const next = open.find((i) => i.due >= today);
    lines.push('', `*${t('st.credit', { date: dayLabel(k.created, lang) })}*`,
      `${t('st.paid')}: ${fmt(paid)} · ${t('rc.balance')}: ${fmt(left)}`,
      t('st.insts', { paid: ins.length - open.length, n: ins.length }));
    if (late.length) lines.push(t('st.late', { n: late.length, amount: fmt(r2(late.reduce((s, i) => s + Number(i.amount) - Number(i.paid), 0))) }));
    if (next) lines.push(t('st.next', { date: dayLabel(next.due, lang), amount: fmt(r2(Number(next.amount) - Number(next.paid))) }));
  }
  lines.push('');
  lines.push(`*${t('st.total')}: ${fmt(total)}*`);
  return lines.join('\n');
}

/** Botón debajo de la tarjeta del cliente (pestaña Cuentas): abre el chat del cliente con el estado de cuenta escrito */
export function StatementButton({ c, text }: { c: StatementCustomer; text: () => string }) {
  const { t } = useT();
  const [note, setNote] = useState<string | null>(null);
  const send = async () => {
    const body = text();
    const w = c.phone ? window.open(`${whatsappLink(c.phone)}?text=${encodeURIComponent(body)}`, '_blank', 'noopener') : null;
    if (!w && await copyText(body)) { setNote(t('rc.copied')); setTimeout(() => setNote(null), 3000); }
  };
  return (
    <div className="mt-2 shrink-0">
      <button type="button" onClick={send} className={`${ui.btnGhost} w-full`}>💬 {t('st.send')}</button>
      {note && <p role="status" className="mt-1 text-center text-[11px] font-semibold text-amber-600 dark:text-amber-400">{note}</p>}
    </div>
  );
}
