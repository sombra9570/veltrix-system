'use client';
import { useCallback, useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import { ui } from '../../../site-header';
import { dayLabel } from '../datos/format';
import { Sheet } from '../interfaz/sheet';
import { Loading } from '../interfaz/fit';
import { QuoteReceiptButtons } from './receipt-buttons';
import { receiptNo } from './receipt';
import { posError, type Cust } from './punto-de-venta/tipos';

/** Cotización guardada: precios ofrecidos al cliente hasta una fecha. Al venderla, cada renglón sale al precio cotizado. */
export type Quote = {
  id: string; number: number; at: string; valid_until: string; total: number;
  status: 'open' | 'converted' | 'cancelled' | 'expired';
  customer: Cust | null; by: string | null;
  items: { id: string; product_id: string; name: string; qty: number; price: number; tier: 'wholesale' | null }[];
};
type QuoteItem = { product_id: string; qty: number; price: number; tier?: 'wholesale' };

/** Guardar el pedido como cotización, con sus días de validez; después se imprime o se envía */
export function QuoteSave({ branchId, items, customer, notes, total, fmt, onClose, onDone }: {
  branchId: string; items: QuoteItem[]; customer: Cust | null; notes: string; total: number;
  fmt: (n: number) => string; onClose: () => void;
  /** La cotización quedó guardada: se limpia el pedido */
  onDone: () => void;
}) {
  const { t } = useT();
  const [days, setDays] = useState('15');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [saved, setSaved] = useState<{ id: string; number: number; total: number } | null>(null);

  const save = async () => {
    const d = parseInt(days, 10);
    if (!(d >= 1 && d <= 90)) return setError(t('quote.e.days'));
    setBusy(true); setError('');
    try {
      const r = await rpc<{ id: string; number: number; total: number }>('save_quote', {
        p_branch: branchId, p_items: items, p_customer: customer?.id ?? null, p_valid_days: d, p_notes: notes || null,
      });
      setSaved(r);
      onDone();
    } catch (e) { setError(posError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  return (
    <Sheet onClose={onClose} label={t('pos.close')}>
      {saved ? (
        <div className="space-y-3">
          <h2 className="font-bold">✅ {t('quote.saved', { no: receiptNo('COT', saved.number, saved.id) })}</h2>
          <p className="text-2xl font-extrabold">{fmt(saved.total)}</p>
          <div className="flex items-center gap-2">
            <span className={`text-sm ${ui.muted}`}>{t('quote.share')}</span>
            <QuoteReceiptButtons quoteId={saved.id} />
          </div>
          <button type="button" onClick={onClose} className={`${ui.btnPrimary} w-full`}>{t('pos.close')}</button>
        </div>
      ) : (
        <div className="space-y-3">
          <h2 className="font-bold">📝 {t('quote.save')}</h2>
          <p className="text-sm">{t('rc.customer')}: <b>{customer?.name ?? t('quote.noCustomer')}</b></p>
          <div>
            <label className={ui.label}>{t('quote.days')}</label>
            <input inputMode="numeric" value={days} onChange={(e) => setDays(e.target.value.replace(/\D/g, '').slice(0, 2))} className={ui.input} />
          </div>
          <div className="flex items-baseline justify-between border-t border-slate-200 pt-3 dark:border-slate-800">
            <span className="font-semibold">{t('pos.total')}</span>
            <span className="text-xl font-extrabold">{fmt(total)}</span>
          </div>
          {error && <p role="alert" className="text-sm font-semibold text-red-600 dark:text-red-400">{error}</p>}
          <button type="button" disabled={busy} onClick={save} className={`${ui.btnPrimary} w-full`}>{busy ? t('common.wait') : t('quote.save')}</button>
        </div>
      )}
    </Sheet>
  );
}

const STATUS: Record<Quote['status'], 'quote.st.open' | 'quote.st.converted' | 'quote.st.cancelled' | 'quote.st.expired'> = {
  open: 'quote.st.open', converted: 'quote.st.converted', cancelled: 'quote.st.cancelled', expired: 'quote.st.expired',
};

/** Cotizaciones de la sucursal: vender una vigente, anularla, o imprimirla y enviarla */
export function QuotesList({ branchId, fmt, onSell, onClose }: {
  branchId: string; fmt: (n: number) => string;
  /** Pasa la cotización al pedido, con su cliente y sus precios */
  onSell: (q: Quote) => void;
  onClose: () => void;
}) {
  const { t, lang } = useT();
  const [list, setList] = useState<Quote[] | null>(null);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState('');

  const load = useCallback(() => {
    rpc<Quote[]>('quotes_list', { p_branch: branchId })
      .then((r) => setList(r ?? []))
      .catch((e) => { setList([]); setError(posError((e as Error).message, t)); });
  }, [branchId, t]);
  useEffect(() => { load(); }, [load]);

  const cancel = async (q: Quote) => {
    if (!window.confirm(t('quote.cancelAsk', { no: receiptNo('COT', q.number, q.id) }))) return;
    setBusy(q.id); setError('');
    try { await rpc('cancel_quote', { p_quote: q.id }); load(); }
    catch (e) { setError(posError((e as Error).message, t)); }
    finally { setBusy(''); }
  };

  return (
    <Sheet onClose={onClose} label={t('pos.close')}>
      <h2 className="mb-3 font-bold">📋 {t('quote.list')}</h2>
      {error && <p role="alert" className="mb-2 text-sm font-semibold text-red-600 dark:text-red-400">{error}</p>}
      {list === null ? <Loading /> : list.length === 0 ? (
        <p className={`text-sm ${ui.muted}`}>{t('quote.empty')}</p>
      ) : (
        <ul className="space-y-2">
          {list.map((q) => (
            <li key={q.id} className="rounded-xl border border-slate-200 p-3 dark:border-slate-800">
              <div className="flex flex-wrap items-baseline justify-between gap-2">
                <p className="font-bold">{receiptNo('COT', q.number, q.id)} · {fmt(q.total)}</p>
                <span className={`text-xs font-semibold ${q.status === 'open' ? 'text-emerald-600 dark:text-emerald-400' : ui.muted}`}>{t(STATUS[q.status])}</span>
              </div>
              <p className={`text-xs ${ui.muted}`}>
                {q.customer?.name ?? t('quote.noCustomer')} · {t('quote.validUntil', { date: dayLabel(q.valid_until, lang) })}{q.by ? ` · ${q.by}` : ''}
              </p>
              <p className={`truncate text-xs ${ui.muted}`}>{q.items.map((i) => `${Number(i.qty)} × ${i.name}`).join(', ')}</p>
              <div className="mt-2 flex flex-wrap items-center gap-2">
                {q.status === 'open' && (
                  <>
                    <button type="button" onClick={() => onSell(q)} className={`${ui.btnPrimary} !py-1.5 text-sm`}>{t('quote.sell')}</button>
                    <button type="button" disabled={busy === q.id} onClick={() => cancel(q)} className={`${ui.btnGhost} !py-1.5 text-sm`}>{t('quote.cancel')}</button>
                  </>
                )}
                <QuoteReceiptButtons quoteId={q.id} />
              </div>
            </li>
          ))}
        </ul>
      )}
    </Sheet>
  );
}
