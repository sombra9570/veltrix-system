'use client';
// Hotel: cobro en la caja propia (anticipo de la reserva y saldo de la cuenta de la habitación).
// Usa el mismo cobro que el punto de venta: efectivo, QR con foto del comprobante o tarjeta, en el turno abierto de quien cobra.
import { useCallback, useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import { ui } from '../../../site-header';
import { parseAmount } from '../../_nucleo/datos/format';
import { attachPaymentProof, useShiftQr } from '../../_nucleo/ventas/sale-files';
import { OpenShiftHere, PayHere } from '../../_nucleo/ventas/punto-de-venta/pedido';
import type { PayMethod } from '../../_nucleo/ventas/punto-de-venta/tipos';
import { hotelError } from './tipos';

type Home = { shift: { id: string } | null; registers?: { id: string; name: string; busy: boolean }[] };
const METHODS: PayMethod[] = ['cash', 'qr_transfer', 'card'];

/**
 * `max`: lo más que se puede cobrar (el saldo); sin `max` el monto es libre (anticipo).
 * `onPay` registra el cobro en la base y devuelve el código del cobro; si falla, lanza el error.
 */
export function HotelPay({ max, suggested, disabled, onPay, onDone, flash, fmt }: {
  max?: number; suggested: number; disabled: boolean;
  onPay: (method: PayMethod, amount: number, uuid: string) => Promise<unknown>;
  onDone: () => void; flash: (ok: boolean, text: string) => void; fmt: (n: number) => string;
}) {
  const { t } = useT();
  const [home, setHome] = useState<Home | null>(null);
  const [openReg, setOpenReg] = useState('');
  const [openCash, setOpenCash] = useState('');
  const [amount, setAmount] = useState(suggested > 0 ? String(suggested) : '');
  const [method, setMethod] = useState<PayMethod>('cash');
  const [proof, setProof] = useState<File | null>(null);
  const [received, setReceived] = useState('');
  const [busy, setBusy] = useState(false);
  const shiftId = home?.shift?.id ?? '';
  const qr = useShiftQr(shiftId);

  const loadHome = useCallback(() => {
    rpc<Home>('cashier_home').then((h) => setHome(h ?? { shift: null })).catch(() => setHome({ shift: null }));
  }, []);
  useEffect(() => { loadHome(); }, [loadHome]);
  const free = (home?.registers ?? []).filter((r) => !r.busy);

  const openHere = async () => {
    const reg = openReg || free[0]?.id;
    const cash = parseAmount(openCash || '0');
    if (!reg || Number.isNaN(cash) || cash < 0) return flash(false, t('cash.invalidAmount'));
    setBusy(true);
    try { await rpc('open_shift', { p_register: reg, p_opening_cash: cash }); setOpenCash(''); loadHome(); flash(true, t('pos.shiftOpened')); }
    catch (e) { flash(false, hotelError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  const value = parseAmount(amount || '');
  const valid = value > 0 && (max === undefined || value <= max + 0.004);
  const charge = async () => {
    if (!valid) return flash(false, max !== undefined && value > max ? t('cash.exceeds') : t('cash.invalidAmount'));
    const uuid = crypto.randomUUID();
    setBusy(true);
    try {
      await onPay(method, Math.round(value * 100) / 100, uuid);
      const okProof = method !== 'qr_transfer' || await attachPaymentProof(qr, uuid, proof);
      flash(okProof, okProof ? t('hotel.paid', { amount: fmt(value) }) : t('qr.proofFailed'));
      setProof(null); setReceived(''); setAmount('');
      onDone();
    } catch (e) {
      flash(false, hotelError((e as Error).message, t));
    } finally {
      setBusy(false);
    }
  };

  if (home === null) return null;
  if (!shiftId) {
    return free.length > 0 ? (
      <OpenShiftHere registers={free} register={openReg} onRegister={setOpenReg} cash={openCash} onCash={setOpenCash} busy={busy} onOpen={openHere} />
    ) : <p className={`text-sm ${ui.muted}`}>{t('hotel.payNoShift')}</p>;
  }
  return (
    <div className="space-y-2">
      <div>
        <label className={ui.label}>{t('hotel.amount')}</label>
        <input inputMode="decimal" value={amount} onChange={(e) => setAmount(e.target.value)} className={ui.input} />
      </div>
      <PayHere methods={METHODS} method={method} onMethod={setMethod} qr={qr} proof={proof} onProof={setProof}
        received={received} onReceived={setReceived} total={valid ? value : 0} busy={busy}
        disabled={busy || disabled || !valid} onCharge={charge} fmt={fmt} />
    </div>
  );
}
