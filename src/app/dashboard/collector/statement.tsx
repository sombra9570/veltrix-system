'use client';
/* ------------------------------------------------------------------
 * Estado de cuenta del cliente para cobranza en calle.
 *  - Se arma en el teléfono con los créditos que ya tiene la ruta (funciona sin señal).
 *  - El cobrador decide si lo manda por WhatsApp; necesita el permiso "Enviar estado de cuenta por WhatsApp".
 * ------------------------------------------------------------------ */
import { useState } from 'react';
import { ui } from '../../site-header';
import { useT } from '../../i18n';
import { copyText } from '../../copy';
import { IconClose } from '../../icons';
import { dayLabel, whatsappLink } from '../_nucleo/datos/format';
import type { Credit } from './credit-card';
import type { T } from '../_nucleo/ventas/receipt';

const r2 = (n: number) => Math.round(n * 100) / 100;

export type StatementCustomer = { name: string; phone: string | null; credits?: Credit[] };

/** Texto del estado de cuenta: por crédito lo pagado, el saldo, las cuotas pagadas, las atrasadas y la próxima */
export function statementText(c: StatementCustomer, o: { branch: string; today: string; lastPay?: number; fmt: (n: number) => string; t: T; lang: string }): string {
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
  if (o.lastPay) lines.push(t('st.lastPay', { amount: fmt(o.lastPay) }));
  lines.push(`*${t('st.total')}: ${fmt(total)}*`);
  return lines.join('\n');
}

/** Aviso después de cobrar: el cobrador puede mandar el estado de cuenta al celular del cliente */
export function StatementCard({ c, text, onClose }: { c: StatementCustomer; text: () => string; onClose: () => void }) {
  const { t } = useT();
  const [note, setNote] = useState<string | null>(null);
  const send = async () => {
    const body = text();
    const w = c.phone ? window.open(`${whatsappLink(c.phone)}?text=${encodeURIComponent(body)}`, '_blank', 'noopener') : null;
    if (!w && await copyText(body)) { setNote(t('rc.copied')); setTimeout(() => setNote(null), 3000); }
  };
  return (
    <div className={`flex flex-wrap items-center justify-between gap-2 rounded-xl p-3 ${ui.card}`}>
      <p className="min-w-0 truncate text-sm font-semibold">📄 {t('st.title')}{c.name ? ` · ${c.name}` : ''}</p>
      <span className="flex items-center gap-2">
        {note && <span role="status" className="text-[11px] font-semibold text-amber-600 dark:text-amber-400">{note}</span>}
        <button type="button" onClick={send} aria-label={t('st.send')} title={t('st.send')} className={`${ui.btnGhost} !px-3 !py-1 text-xs`}>💬 WhatsApp</button>
        <button type="button" onClick={onClose} aria-label={t('cash.cancel')} className={`${ui.btnGhost} !px-3 !py-1 text-xs`}><IconClose /></button>
      </span>
    </div>
  );
}
