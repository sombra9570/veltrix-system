'use client';
import { useState } from 'react';
import { ui } from '../../../../site-header';
import { useT } from '../../../../i18n';
import type { DictKey } from '../../../../i18n/es';
import { QrPayBox, type useShiftQr } from '../sale-files';
import { addDays, FREQS, lkey, lpack, lprice, rxMissing, type Cust, type Line, type PayMethod, type SaleType } from './tipos';
import { parseAmount, parseOptionalAmount } from '../../datos/format';

/** Piezas del pedido del punto de venta. Solo muestran y avisan: las decisiones las toma PosScreen. */

/** Restaurante: para mesa (con número de mesa opcional) o para llevar */
export function ServeKind({ serve, onServe, tables, table, onTable }: {
  serve: 'counter' | 'takeaway'; onServe: (v: 'counter' | 'takeaway') => void;
  tables: { id: string; name: string }[]; table: string; onTable: (id: string) => void;
}) {
  const { t } = useT();
  return (
    <div className="grid grid-cols-2 gap-2" role="group" aria-label={t('rest.kindLabel')}>
      {(['counter', 'takeaway'] as const).map((v) => (
        <button key={v} type="button" aria-pressed={serve === v} onClick={() => onServe(v)}
          className={`rounded-xl px-2 py-2.5 text-sm font-bold cursor-pointer ${serve === v ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
          {v === 'counter' ? `🍽️ ${t('rest.forTable')}` : `🥡 ${t('rest.toGo')}`}
        </button>
      ))}
      {serve === 'counter' && tables.length > 0 && (
        <select value={table} onChange={(e) => onTable(e.target.value)} aria-label={t('pos.tableNo')} className={`${ui.input} col-span-2 !py-2 text-sm`}>
          <option value="">{t('pos.ticketNo')}</option>
          {tables.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
        </select>
      )}
    </div>
  );
}

/** Distribuidora: Autoventa (se entrega en la visita) o Preventa (se entrega después, desde Despacho) */
export function SaleKind({ kinds, kind, onKind }: {
  kinds: SaleType[]; kind: SaleType; onKind: (v: SaleType) => void;
}) {
  const { t } = useT();
  if (kinds.length < 2) return null;
  return (
    <div className="grid grid-cols-2 gap-2" role="group" aria-label={t('pos.saleKind')}>
      {kinds.map((v) => (
        <button key={v} type="button" aria-pressed={kind === v} onClick={() => onKind(v)}
          className={`rounded-xl px-2 py-2.5 text-sm font-bold cursor-pointer ${kind === v ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
          {v === 'counter' ? `🚚 ${t('perm.sales.van_sale')}` : `📝 ${t('perm.sales.presale')}`}
        </button>
      ))}
    </div>
  );
}

/** Renglones del pedido con − y + */
export function CartLines({ cart, fmt, onChange, onSet, onPack, onRx }: {
  cart: Line[]; fmt: (n: number) => string; onChange: (key: string, delta: number) => void;
  /** Venta fraccionada: cantidad escrita con decimales (2,5 m) */
  onSet: (key: string, qty: number) => void;
  /** Farmacia: vender el renglón por caja o por unidad */
  onPack: (key: string, pack: boolean) => void;
  /** Farmacia: abrir la receta del renglón */
  onRx: (key: string) => void;
}) {
  const { t } = useT();
  return (
    <ul className="space-y-2">
      {cart.map((l) => (
        <li key={lkey(l)} className="flex items-center gap-2">
          <div className="min-w-0 flex-1">
            <p className="truncate text-sm font-semibold">{l.product.name}</p>
            {l.opts?.label && <p className={`truncate text-xs ${ui.muted}`}>{l.opts.label}</p>}
            {l.unit && <p className="truncate font-mono text-xs font-semibold text-blue-700 dark:text-blue-300">{l.unit.identifier}</p>}
            <p className={`text-xs ${ui.muted}`}>
              {fmt(lprice(l))}{l.tier === 'pack' ? ` / ${t('pos.packOf', { n: lpack(l) })}` : l.product.fractional && l.product.unit ? ` / ${l.product.unit}` : ''}
              {l.tier === 'wholesale' && <b> · {t('pos.wholesale')}</b>}
              {l.quoteLine && <b> · {t('quote.tag')}</b>}
            </p>
            {((l.product.pack && !l.quoteLine && !l.unit) || l.product.rx || l.product.controlled) && (
              <div className="mt-1 flex flex-wrap gap-1">
                {l.product.pack && !l.quoteLine && !l.unit && (
                  <button type="button" aria-pressed={l.tier === 'pack'} onClick={() => onPack(lkey(l), l.tier !== 'pack')}
                    className={`rounded-lg px-2 py-0.5 text-xs font-bold cursor-pointer ${l.tier === 'pack' ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
                    📦 {t('pos.packOf', { n: l.product.pack.units })}
                  </button>
                )}
                {(l.product.rx || l.product.controlled) && (
                  <button type="button" onClick={() => onRx(lkey(l))}
                    className={`max-w-full truncate rounded-lg px-2 py-0.5 text-xs font-bold cursor-pointer ${rxMissing(l) ? 'border border-red-400 text-red-700 dark:text-red-300' : 'border border-emerald-400 text-emerald-700 dark:text-emerald-300'}`}>
                    ℞ {rxMissing(l) ? t('rx.add') : `${l.rx?.no} · ${l.rx?.doctor}`}
                  </button>
                )}
              </div>
            )}
          </div>
          <div className="flex items-center gap-1">
            <button type="button" onClick={() => onChange(lkey(l), -1)} aria-label="−" className="grid h-9 w-9 place-items-center rounded-lg border border-slate-300 font-bold cursor-pointer dark:border-slate-700">−</button>
            {l.product.fractional && l.tier !== 'pack'
              ? <QtyInput qty={l.qty} label={l.product.name} onSet={(q) => onSet(lkey(l), q)} />
              : <span className="w-8 text-center font-bold">{l.qty}</span>}
            {/* Un equipo con IMEI es un renglón por equipo: no se suma, se elige otro desde el producto */}
            <button type="button" disabled={!!l.unit} onClick={() => onChange(lkey(l), 1)} aria-label="+" className="grid h-9 w-9 place-items-center rounded-lg border border-slate-300 font-bold cursor-pointer disabled:opacity-30 dark:border-slate-700">+</button>
          </div>
          <span className="w-20 shrink-0 text-right text-sm font-bold">{fmt(l.qty * lprice(l))}</span>
        </li>
      ))}
    </ul>
  );
}

/** Cantidad con decimales: se escribe libre (2,5) y se toma al quedar un número mayor a cero */
function QtyInput({ qty, label, onSet }: { qty: number; label: string; onSet: (q: number) => void }) {
  const [text, setText] = useState<string | null>(null);
  return (
    <input inputMode="decimal" aria-label={label} value={text ?? String(qty)}
      onChange={(e) => {
        setText(e.target.value);
        const q = parseOptionalAmount(e.target.value);
        if (q != null && q > 0) onSet(q);
      }}
      onBlur={() => setText(null)}
      className="h-9 w-16 rounded-lg border border-slate-300 bg-transparent text-center font-bold dark:border-slate-700" />
  );
}

/**
 * Cliente de la venta: se busca y elige de los clientes de la sucursal.
 * A crédito es obligatorio; al contado es opcional (sin elegir, la venta queda como Consumidor final).
 */
export function CustomerPick({ customer, onCustomer, custQuery, onCustQuery, custs, fmt, credit = false }: {
  customer: Cust | null; onCustomer: (c: Cust | null) => void;
  custQuery: string; onCustQuery: (q: string) => void; custs: Cust[];
  fmt: (n: number) => string;
  /** A crédito: muestra saldo y límite, y la lista aunque no se haya escrito nada */
  credit?: boolean;
}) {
  const { t } = useT();
  if (customer) {
    return (
      <div className="flex items-center justify-between gap-2">
        <div className="min-w-0">
          <p className="truncate font-semibold">{customer.name}</p>
          {credit && <p className={`text-xs ${ui.muted}`}>{t('cust.balance')}: {fmt(customer.balance)} · {t('cust.limit')}: {fmt(customer.credit_limit)}</p>}
        </div>
        <button type="button" onClick={() => onCustomer(null)} className={`text-xs font-semibold ${ui.muted} hover:underline cursor-pointer`}>{t('pos.change')}</button>
      </div>
    );
  }
  const list = credit || custQuery.trim() !== '';
  return (
    <div>
      <label className={ui.label}>{t('cash.customer')}</label>
      <input type="search" value={custQuery} onChange={(e) => onCustQuery(e.target.value)} placeholder={credit ? t('cust.search') : t('sales.walkIn')} className={ui.input} />
      {list && (
        <ul className="mt-2 max-h-48 space-y-1 overflow-y-auto">
          {custs.map((c) => (
            <li key={c.id}>
              <button type="button" onClick={() => onCustomer(c)} className="flex w-full justify-between gap-2 rounded-lg px-2 py-1.5 text-left text-sm hover:bg-white cursor-pointer dark:hover:bg-slate-800">
                <span className="truncate">{c.name}</span>
                <span className={`shrink-0 text-xs ${ui.muted}`}>{c.tax_id ?? ''}</span>
              </button>
            </li>
          ))}
          {custs.length === 0 && <li className={`px-2 text-xs ${ui.muted}`}>{t('pos.noCustomers')}</li>}
        </ul>
      )}
    </div>
  );
}

/** Venta a crédito: cliente, cuotas, frecuencia y primer vencimiento */
export function CreditForm({ customer, onCustomer, custQuery, onCustQuery, custs, count, onCount, every, onEvery, firstDue, onFirstDue, installment, fmt }: {
  customer: Cust | null; onCustomer: (c: Cust | null) => void;
  custQuery: string; onCustQuery: (q: string) => void; custs: Cust[];
  count: string; onCount: (v: string) => void;
  every: number; onEvery: (days: number) => void;
  firstDue: string; onFirstDue: (d: string) => void;
  /** Cuota calculada (solo si hay productos en el pedido) */
  installment: { n: number; amount: number } | null;
  fmt: (n: number) => string;
}) {
  const { t } = useT();
  return (
    <div className="space-y-3 rounded-xl border border-blue-200 bg-blue-50/50 p-3 dark:border-blue-500/20 dark:bg-blue-500/5">
      <CustomerPick customer={customer} onCustomer={onCustomer} custQuery={custQuery} onCustQuery={onCustQuery} custs={custs} fmt={fmt} credit />
      <div className="grid grid-cols-2 gap-2">
        <div>
          <label className={ui.label}>{t('pos.installments')}</label>
          <input inputMode="numeric" value={count} onChange={(e) => onCount(e.target.value.replace(/\D/g, ''))} className={ui.input} />
        </div>
        <div>
          <label className={ui.label}>{t('pos.every')}</label>
          <select value={every} onChange={(e) => onEvery(Number(e.target.value))} className={ui.input}>
            {FREQS.map((f) => <option key={f.days} value={f.days}>{t(f.label)}</option>)}
          </select>
        </div>
      </div>
      <div>
        <label className={ui.label}>{t('pos.firstDue')}</label>
        <input type="date" value={firstDue} min={addDays(0)} onChange={(e) => onFirstDue(e.target.value)} className={ui.input} />
      </div>
      {installment && (
        <p className={`text-xs ${ui.muted}`}>{t('pos.installmentOf', { n: installment.n, amount: fmt(installment.amount) })}</p>
      )}
      <p className={`text-[11px] ${ui.muted}`}>⚖️ {t('legal.creditNotice')}</p>
    </div>
  );
}

/** Cobrar en la caja propia: forma de pago, QR con comprobante o efectivo con vuelto */
export function PayHere({ methods, method, onMethod, qr, proof, onProof, received, onReceived, total, busy, disabled, onCharge, fmt }: {
  methods: PayMethod[]; method: PayMethod; onMethod: (m: PayMethod) => void;
  qr: ReturnType<typeof useShiftQr>; proof: File | null; onProof: (f: File | null) => void;
  received: string; onReceived: (v: string) => void;
  total: number; busy: boolean; disabled: boolean; onCharge: () => void; fmt: (n: number) => string;
}) {
  const { t } = useT();
  return (
    <div className="space-y-2 rounded-xl border border-emerald-300 p-3 dark:border-emerald-500/30">
      <div className={`grid gap-2 ${methods.length === 3 ? 'grid-cols-3' : 'grid-cols-2'}`}>
        {methods.map((m) => (
          <button key={m} type="button" onClick={() => onMethod(m)}
            className={`rounded-xl px-2 py-2 text-sm font-bold cursor-pointer ${method === m ? 'bg-emerald-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
            {t(`cash.m.${m}` as DictKey)}
          </button>
        ))}
      </div>
      {method === 'qr_transfer' && <QrPayBox info={qr} photo={proof} onPhoto={onProof} disabled={busy} />}
      {method === 'cash' && (
        <div className="grid grid-cols-2 items-center gap-2">
          <input inputMode="decimal" value={received} onChange={(e) => onReceived(e.target.value)} placeholder={t('cash.received')} aria-label={t('cash.received')} className={`${ui.input} !py-2`} />
          <p className="text-end text-sm">{t('cash.change')}: <b className="text-base text-emerald-600 dark:text-emerald-400">{fmt(Math.max(0, (parseAmount(received) || 0) - total))}</b></p>
        </div>
      )}
      <button type="button" disabled={disabled} onClick={onCharge} className={`${ui.btnPrimary} w-full !bg-emerald-600 py-3 text-base`}>
        {busy ? t('common.wait') : `💵 ${t('pos.chargeHere')} · ${fmt(total)}`}
      </button>
    </div>
  );
}

/** Abrir la caja aquí mismo para poder cobrar en el punto de venta */
export function OpenShiftHere({ registers, register, onRegister, cash, onCash, busy, onOpen }: {
  registers: { id: string; name: string }[]; register: string; onRegister: (id: string) => void;
  cash: string; onCash: (v: string) => void; busy: boolean; onOpen: () => void;
}) {
  const { t } = useT();
  return (
    <div className="space-y-2 rounded-xl border border-dashed border-emerald-400 p-3">
      <p className="text-sm font-bold">🔓 {t('pos.openHere')}</p>
      <div className="flex gap-2">
        {registers.length > 1 && (
          <select value={register} onChange={(e) => onRegister(e.target.value)} aria-label={t('cash.register')} className={`${ui.input} !py-2 text-sm`}>
            {registers.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
          </select>
        )}
        <input inputMode="decimal" value={cash} onChange={(e) => onCash(e.target.value)} placeholder={t('pos.openingCash')} aria-label={t('pos.openingCash')} className={`${ui.input} !py-2 text-sm`} />
        <button type="button" disabled={busy} onClick={onOpen} className={`${ui.btnPrimary} shrink-0 !bg-emerald-600 !py-2 text-sm`}>{t('pos.open')}</button>
      </div>
    </div>
  );
}
