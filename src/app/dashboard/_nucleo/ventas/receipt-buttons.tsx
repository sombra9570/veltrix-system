'use client';
import { copyText } from '../../../copy';
import { useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { paymentReceiptHtml, paymentReceiptText, printReceipt, quoteReceiptHtml, quoteReceiptText, receiptHtml, receiptText,
  subscriptionReceiptHtml, subscriptionReceiptText, type PaymentReceipt, type QuoteReceipt, type Receipt, type SubscriptionReceipt, type T } from './receipt';

type Make = (t: T, lang: string) => Promise<{ html: string; text: string }>;

/** 🖨️ Imprimir y 💬 Enviar por WhatsApp un recibo */
function Buttons({ make }: { make: Make }) {
  const { t, lang } = useT();
  const [busy, setBusy] = useState(false);
  const [note, setNote] = useState<string | null>(null);
  const say = (s: string) => { setNote(s); setTimeout(() => setNote(null), 3000); };

  const run = async (kind: 'print' | 'wa') => {
    setBusy(true);
    try {
      const r = await make(t, lang);
      if (kind === 'print') { printReceipt(r.html); return; }
      const w = window.open(`https://wa.me/?text=${encodeURIComponent(r.text)}`, '_blank', 'noopener');
      if (!w) { if (await copyText(r.text)) say(t('rc.copied')); }
    } catch (e) { say((e as Error).message.includes('RECEIPT_PENDING') ? t('rc.pending') : t('rc.error')); } finally { setBusy(false); }
  };

  return (
    <span className="inline-flex items-center gap-1">
      <button type="button" disabled={busy} onClick={() => run('print')} aria-label={t('rc.print')} title={t('rc.print')} className={`${ui.btnGhost} !px-2 !py-1 text-xs`}>🖨️</button>
      <button type="button" disabled={busy} onClick={() => run('wa')} aria-label={t('rc.whatsapp')} title={t('rc.whatsapp')} className={`${ui.btnGhost} !px-2 !py-1 text-xs`}>💬</button>
      {note && <span role="status" className="text-[11px] font-semibold text-amber-600 dark:text-amber-400">{note}</span>}
    </span>
  );
}

/** Recibo de una venta */
export function ReceiptButtons({ orderId }: { orderId: string }) {
  return <Buttons make={async (t, lang) => {
    const r = await rpc<Receipt>('receipt_data', { p_order: orderId });
    return { html: receiptHtml(r, t, lang), text: receiptText(r, t, lang) };
  }} />;
}

/** Recibo de un cobro: acepta el código del cobro o el que le dio el teléfono sin señal */
export function PaymentReceiptButtons({ paymentId }: { paymentId: string }) {
  return <Buttons make={async (t, lang) => {
    const r = await rpc<PaymentReceipt>('payment_receipt_data', { p_payment: paymentId });
    return { html: paymentReceiptHtml(r, t, lang), text: paymentReceiptText(r, t, lang) };
  }} />;
}

/** Recibo de un pago de la suscripción a Veltrix: lo descarga el dueño en Mi plan y el equipo de Veltrix en la ficha de la cuenta */
export function SubscriptionReceiptButtons({ eventId }: { eventId: string }) {
  return <Buttons make={async (t, lang) => {
    const r = await rpc<SubscriptionReceipt>('subscription_receipt_data', { p_event: eventId });
    return { html: subscriptionReceiptHtml(r, t, lang), text: subscriptionReceiptText(r, t, lang) };
  }} />;
}

/** Cotización para imprimir o enviar al cliente */
export function QuoteReceiptButtons({ quoteId }: { quoteId: string }) {
  return <Buttons make={async (t, lang) => {
    const r = await rpc<QuoteReceipt>('quote_receipt_data', { p_quote: quoteId });
    return { html: quoteReceiptHtml(r, t, lang), text: quoteReceiptText(r, t, lang) };
  }} />;
}
