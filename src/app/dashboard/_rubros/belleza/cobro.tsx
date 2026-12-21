'use client';
// Belleza: cobrar una cita. Arma la cuenta con sus servicios (el precio se cambia solo con el permiso "Cambiar el precio"),
// la sesión del paquete del cliente, los productos que se venden con quién los vendió (para su comisión), la propina
// para un profesional y el saldo de una tarjeta de regalo; la seña ya pagada se descuenta. Al confirmar quedan las
// comisiones y la cuenta se cobra ahí mismo, en la caja propia, o en la caja.
import { useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import { ui } from '../../../site-header';
import { parseAmount } from '../../_nucleo/datos/format';
import { CobroEnCaja } from '../../_nucleo/ventas/cobro-en-caja';
import { Card } from '../../_nucleo/interfaz/shell';
import { slError, type Appointment, type ClientFile, type ScreenProps, type Setup } from './tipos';

type Gift = { code: string; balance: number; expires_on: string; paid: boolean; expired: boolean };
type Done = { order_id: string | null; total: number; deposit: number; gift: number; balance: number };

export function Cobro({ a, branch, setup, flash, fmt, onCancel, onDone }: {
  a: Appointment; branch: ScreenProps['branch']; setup: Setup; flash: (ok: boolean, text: string) => void; fmt: (n: number) => string;
  onCancel: () => void; onDone: () => void;
}) {
  const { t } = useT();
  const p = branch.perms;
  const [prices, setPrices] = useState<Record<string, string>>(() => Object.fromEntries(a.items.map((i) => [i.id, String(i.price)])));
  const [usePack, setUsePack] = useState<Record<string, string>>({});
  const [packs, setPacks] = useState<ClientFile['packages']>([]);
  const [products, setProducts] = useState<{ product_id: string; qty: string; staff_id: string }[]>([]);
  const [tip, setTip] = useState('');
  const [tipStaff, setTipStaff] = useState(a.items[0]?.staff_id ?? '');
  const [code, setCode] = useState('');
  const [gift, setGift] = useState<Gift | null>(null);
  const [busy, setBusy] = useState(false);
  const [done, setDone] = useState<Done | null>(null);
  const sellable = setup.products.filter((x) => x.type !== 'ingredient');
  const staffIds = [...new Set(a.items.map((i) => i.staff_id))];

  // Paquetes ya pagados del cliente que sirven para alguno de los servicios de la cita
  useEffect(() => {
    rpc<ClientFile>('sl_client', { p_branch: branch.id, p_customer: a.customer_id })
      .then((c) => setPacks((c?.packages ?? []).filter((k) => Number(k.balance) <= 0.004 && a.items.some((i) => i.product_id === k.product_id))))
      .catch(() => setPacks([]));
  }, [branch.id, a.customer_id, a.items]);

  const priceOf = (id: string) => (usePack[id] ? 0 : parseAmount(prices[id] ?? '0'));
  const services = a.items.reduce((n, i) => n + (Number.isNaN(priceOf(i.id)) ? 0 : priceOf(i.id)), 0);
  const prodTotal = products.reduce((n, x) => n + (sellable.find((y) => y.id === x.product_id)?.price ?? 0) * (parseAmount(x.qty) || 0), 0);
  const tipN = tip.trim() ? parseAmount(tip) : 0;
  const giftN = gift && gift.paid && !gift.expired ? Math.min(Number(gift.balance), services) : 0;
  const due = Math.max(0, services + prodTotal + (Number.isNaN(tipN) ? 0 : tipN) - giftN - Number(a.deposit));

  const checkGift = () => {
    if (!code.trim()) return;
    rpc<Gift>('sl_gift_card_check', { p_branch: branch.id, p_code: code.trim() })
      .then((g) => { setGift(g); if (!g.paid) flash(false, t('sl.e.giftUnpaid')); else if (g.expired || Number(g.balance) <= 0) flash(false, t('sl.e.giftEmpty')); })
      .catch((e) => { setGift(null); flash(false, slError((e as Error).message, t)); });
  };

  const confirm = async () => {
    if (a.items.some((i) => Number.isNaN(priceOf(i.id)) || priceOf(i.id) < 0) || Number.isNaN(tipN) || tipN < 0
        || products.some((x) => !x.product_id || !(parseAmount(x.qty) > 0))) return flash(false, t('cash.invalidAmount'));
    setBusy(true);
    try {
      const r = await rpc<Done>('sl_checkout', {
        p_appointment: a.id,
        p_items: a.items.map((i) => ({ id: i.id, price: usePack[i.id] || !p['salon.price'] ? null : priceOf(i.id), client_package_id: usePack[i.id] || null })),
        p_products: products.map((x) => ({ product_id: x.product_id, qty: parseAmount(x.qty), staff_id: x.staff_id || null })),
        p_tip: tipN, p_tip_staff: tipN > 0 ? tipStaff || null : null,
        p_gift_code: giftN > 0 ? gift?.code : null, p_gift_amount: null,
      });
      flash(true, t('sl.checkedOut'));
      if (r.order_id && Number(r.balance) > 0.004) setDone(r); else onDone();
    } catch (e) { flash(false, slError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  if (done) {
    return (
      <Card className="space-y-3">
        <h3 className="font-bold">💵 {t('sl.checkout')} · {a.customer}</h3>
        <p className="text-sm">{t('sl.balanceDue', { amount: fmt(done.balance) })}</p>
        <CobroEnCaja errorText={slError} max={Number(done.balance)} suggested={Number(done.balance)} disabled={busy} fmt={fmt} flash={flash} onDone={onDone}
          onPay={(method, amount, uuid) => rpc('sl_pay', { p_order: done.order_id, p_method: method, p_amount: amount, p_uuid: uuid })} />
        <button type="button" onClick={onDone} className={`${ui.btnGhost} w-full text-sm`}>{t('sl.payLater')}</button>
      </Card>
    );
  }

  return (
    <Card className="space-y-3">
      <h3 className="font-bold">💵 {t('sl.checkout')} · {a.customer}</h3>
      {a.items.map((i) => {
        const opts = packs.filter((k) => k.product_id === i.product_id);
        return (
          <div key={i.id} className="grid grid-cols-2 gap-2 sm:grid-cols-4">
            <p className="col-span-2 self-center text-sm">{i.service} · {i.staff}</p>
            <div><label className={ui.label}>{t('sl.price')}</label>
              <input inputMode="decimal" disabled={!p['salon.price'] || !!usePack[i.id]} value={usePack[i.id] ? '0' : prices[i.id] ?? ''} onChange={(e) => setPrices({ ...prices, [i.id]: e.target.value })} className={ui.input} /></div>
            {opts.length > 0 && (
              <div><label className={ui.label}>{t('sl.usePackage')}</label>
                <select value={usePack[i.id] ?? ''} onChange={(e) => setUsePack({ ...usePack, [i.id]: e.target.value })} className={ui.input}>
                  <option value="">—</option>
                  {opts.map((k) => <option key={k.id} value={k.id}>{k.name} · {t('sl.sessionsLeft', { n: k.sessions_left })}</option>)}
                </select></div>
            )}
          </div>
        );
      })}

      <div className="space-y-2">
        <p className="text-sm font-bold">{t('sl.productsSold')}</p>
        {products.map((x, k) => (
          <div key={k} className="grid grid-cols-6 gap-2">
            <select value={x.product_id} aria-label={t('sl.product')} onChange={(e) => setProducts(products.map((y, j) => (j === k ? { ...y, product_id: e.target.value } : y)))} className={`${ui.input} col-span-3`}>
              <option value="">—</option>
              {sellable.map((y) => <option key={y.id} value={y.id}>{y.name} · {fmt(y.price)}</option>)}
            </select>
            <input inputMode="decimal" value={x.qty} aria-label={t('sl.qty')} onChange={(e) => setProducts(products.map((y, j) => (j === k ? { ...y, qty: e.target.value } : y)))} className={ui.input} />
            <select value={x.staff_id} aria-label={t('sl.soldBy')} onChange={(e) => setProducts(products.map((y, j) => (j === k ? { ...y, staff_id: e.target.value } : y)))} className={`${ui.input} col-span-2`}>
              <option value="">{t('sl.soldByNone')}</option>
              {setup.staff.map((y) => <option key={y.id} value={y.id}>{y.name}</option>)}
            </select>
          </div>
        ))}
        {sellable.length > 0 && <button type="button" onClick={() => setProducts([...products, { product_id: '', qty: '1', staff_id: a.items[0]?.staff_id ?? '' }])} className={`${ui.btnGhost} !py-1 text-sm`}>➕ {t('sl.addProduct')}</button>}
      </div>

      {p['salon.tips'] && (
        <div className="grid grid-cols-2 gap-2">
          <div><label className={ui.label}>{t('sl.tip')}</label><input inputMode="decimal" value={tip} onChange={(e) => setTip(e.target.value)} className={ui.input} /></div>
          {staffIds.length > 1 && (
            <div><label className={ui.label}>{t('sl.tipFor')}</label>
              <select value={tipStaff} onChange={(e) => setTipStaff(e.target.value)} className={ui.input}>
                {staffIds.map((id) => <option key={id} value={id}>{a.items.find((i) => i.staff_id === id)?.staff}</option>)}
              </select></div>
          )}
        </div>
      )}

      <div className="flex items-end gap-2">
        <div className="min-w-0 flex-1"><label className={ui.label}>{t('sl.giftCode')}</label><input value={code} maxLength={20} onChange={(e) => { setCode(e.target.value); setGift(null); }} className={ui.input} /></div>
        <button type="button" disabled={!code.trim()} onClick={checkGift} className={ui.btnGhost}>{t('sl.giftCheck')}</button>
      </div>
      {gift && gift.paid && !gift.expired && <p className={`text-sm ${ui.muted}`}>{t('sl.giftBalance', { amount: fmt(gift.balance), date: gift.expires_on })}</p>}

      <div className="space-y-1 text-sm">
        <div className="flex justify-between"><span>{t('sl.services')}</span><span>{fmt(services)}</span></div>
        {prodTotal > 0 && <div className="flex justify-between"><span>{t('sl.productsSold')}</span><span>{fmt(prodTotal)}</span></div>}
        {tipN > 0 && <div className="flex justify-between"><span>{t('sl.tip')}</span><span>{fmt(tipN)}</span></div>}
        {giftN > 0 && <div className="flex justify-between"><span>{t('sl.giftUsed')}</span><span>−{fmt(giftN)}</span></div>}
        {Number(a.deposit) > 0 && <div className="flex justify-between"><span>{t('sl.depositPaid')}</span><span>−{fmt(a.deposit)}</span></div>}
        <div className="flex justify-between text-base font-extrabold"><span>{t('sl.toPay')}</span><span>{fmt(due)}</span></div>
      </div>
      <div className="flex gap-2">
        <button type="button" disabled={busy} onClick={() => void confirm()} className={`${ui.btnPrimary} flex-1`}>{busy ? t('common.wait') : t('sl.checkoutConfirm')}</button>
        <button type="button" onClick={onCancel} className={ui.btnGhost}>{t('prod.cancel')}</button>
      </div>
    </Card>
  );
}
