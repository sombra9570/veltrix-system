'use client';
// Hotel: ficha de una estadía. Check-in con la ficha de cada huésped, anticipo, cuenta de la habitación
// (consumos, pedidos del restaurante cargados), check-out con su recibo, cobro del saldo, cancelación y no presentado.
// Cada acción aparece solo si el rol tiene su permiso (la base lo vuelve a revisar).
import { useCallback, useEffect, useState, type ReactNode } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { Loading } from '../../_nucleo/interfaz/fit';
import { parseAmount } from '../../_nucleo/datos/format';
import { PaymentReceiptButtons, ReceiptButtons } from '../../_nucleo/ventas/receipt-buttons';
import { CobroEnCaja } from '../../_nucleo/ventas/cobro-en-caja';
import {
  DOC_TYPES, hotelError, nightsBetween,
  type ChargeableOrder, type Guest, type HotelBranch, type Room, type StayDetail,
} from './tipos';

/** Producto que se puede cargar a la cuenta de la habitación */
type ChargeProduct = { id: string; name: string; price: number };

const emptyGuest = (name = '', country = ''): Guest => ({ full_name: name, doc_type: 'ci', doc_number: '', nationality: country, birth_date: '', profession: '', origin: '', destination: '' });

export function StayPanel({ stayId, branch, rooms, onClose, onChanged, flash, fmt, soloLectura }: {
  stayId: string; branch: HotelBranch; rooms: Room[];
  onClose: () => void; onChanged: () => void;
  flash: (ok: boolean, text: string) => void; fmt: (n: number) => string; soloLectura: boolean;
}) {
  const { t, lang } = useT();
  const [d, setD] = useState<StayDetail | null>(null);
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);
  const [guests, setGuests] = useState<Guest[] | null>(null);
  const [edit, setEdit] = useState<{ room: string; arrival: string; departure: string; adults: string; children: string; notes: string } | null>(null);
  const [rate, setRate] = useState<string | null>(null);
  const [cancel, setCancel] = useState<{ noShow: boolean; keep: boolean; reason: string } | null>(null);
  // Consumos
  const [desc, setDesc] = useState('');
  const [qty, setQty] = useState('1');
  const [price, setPrice] = useState('');
  const [productId, setProductId] = useState('');
  const [orders, setOrders] = useState<ChargeableOrder[] | null>(null);

  const load = useCallback(() => {
    rpc<StayDetail>('hotel_stay_detail', { p_stay: stayId })
      .then((x) => { setD(x); setErr(''); })
      .catch((e) => setErr(hotelError((e as Error).message, t)));
  }, [stayId, t]);
  useEffect(() => { load(); }, [load]);

  const p = d?.perms ?? {};
  const canCharge = !!p['hotel.charge'];
  const s = d?.stay;
  const status = s?.status;
  const today = branch.today;

  // Productos que se pueden cargar a la habitación: la lista la da la base con la misma regla que valida el cargo (_hotel_chargeable)
  const [catalog, setCatalog] = useState<ChargeProduct[]>([]);
  useEffect(() => {
    if (status !== 'in_house' || !canCharge) return;
    let alive = true;
    rpc<ChargeProduct[]>('hotel_charge_products', { p_stay: stayId })
      .then((list) => { if (alive) setCatalog(list ?? []); })
      .catch(() => { if (alive) setCatalog([]); });
    return () => { alive = false; };
  }, [status, canCharge, stayId]);

  const run = async (fn: () => Promise<unknown>, ok: string, after?: () => void) => {
    setBusy(true);
    try { await fn(); flash(true, ok); after?.(); load(); onChanged(); }
    catch (e) { flash(false, hotelError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  if (err) return <Card><p className="text-sm text-red-600 dark:text-red-400">{err}</p><button type="button" onClick={onClose} className={`${ui.btnGhost} mt-3`}>{t('common.back')}</button></Card>;
  if (!d || !s) return <Loading />;

  const date = (x: string) => new Date(`${x}T12:00:00`).toLocaleDateString(lang, { day: 'numeric', month: 'short' });
  const when = (x: string) => new Date(x).toLocaleString(lang, { dateStyle: 'short', timeStyle: 'short' });
  const open = status === 'reserved' || status === 'in_house';
  const canCheckin = !!p['hotel.checkin'] && (status === 'in_house' || (status === 'reserved' && s.arrival <= today));
  const guestList = guests ?? (d.guests.length ? d.guests : [emptyGuest(d.customer.name, branch.country)]);
  const setGuest = (i: number, patch: Partial<Guest>) => setGuests(guestList.map((g, j) => (j === i ? { ...g, ...patch } : g)));
  const activeDeposit = d.deposit;
  const due = status === 'in_house' ? d.lodging + d.charges - activeDeposit : (d.balance ?? 0);

  const saveGuests = () => run(() => rpc('hotel_checkin', {
    p_stay: s.id,
    p_guests: guestList.map((g) => ({ ...g, nationality: g.nationality.trim().toUpperCase(), full_name: g.full_name.trim(), doc_number: g.doc_number.trim() })),
  }), status === 'reserved' ? t('hotel.checkedIn', { room: d.room.number }) : t('hotel.guestsSaved'), () => setGuests(null));

  const addCharge = () => {
    const q = parseAmount(qty || '');
    if (!(q > 0)) return flash(false, t('cash.invalidAmount'));
    const pr = parseAmount(price || '');
    if (!productId && (!desc.trim() || !(pr > 0))) return flash(false, t('hotel.e.chargeDescription'));
    void run(() => rpc('hotel_add_charge', {
      p_stay: s.id, p_product: productId || null, p_description: productId ? null : desc.trim(), p_qty: q, p_price: productId ? null : pr,
    }), t('hotel.chargeAdded'), () => { setDesc(''); setQty('1'); setPrice(''); setProductId(''); });
  };

  const loadOrders = () => {
    rpc<ChargeableOrder[]>('hotel_chargeable_orders', { p_branch: branch.id })
      .then((x) => setOrders(x ?? []))
      .catch((e) => { setOrders(null); flash(false, hotelError((e as Error).message, t)); });
  };

  const checkout = () => {
    if (!window.confirm(t('hotel.checkoutAsk', { room: d.room.number, nights: Math.max(1, nightsBetween(s.arrival, today)) }))) return;
    void run(() => rpc('hotel_checkout', { p_stay: s.id }), t('hotel.checkedOut', { room: d.room.number }));
  };

  const saveEdit = () => {
    if (!edit) return;
    void run(() => rpc('hotel_stay_update', {
      p_stay: s.id, p_room: edit.room, p_arrival: edit.arrival, p_departure: edit.departure,
      p_adults: Number(edit.adults) || 1, p_children: Number(edit.children) || 0, p_notes: edit.notes,
    }), t('hotel.staySaved'), () => setEdit(null));
  };

  const saveRate = () => {
    const r = parseAmount(rate ?? '');
    if (Number.isNaN(r) || r < 0) return flash(false, t('cash.invalidAmount'));
    void run(() => rpc('hotel_set_rate', { p_stay: s.id, p_rate: r }), t('hotel.staySaved'), () => setRate(null));
  };

  const doCancel = () => {
    if (!cancel) return;
    void run(() => rpc('hotel_cancel', { p_stay: s.id, p_no_show: cancel.noShow, p_keep_deposit: cancel.keep, p_reason: cancel.reason }),
      cancel.noShow ? t('hotel.noShowDone') : t('hotel.cancelled'), () => setCancel(null));
  };

  const section = 'space-y-2 border-t border-slate-200 pt-3 dark:border-slate-800';
  const field = (label: string, node: ReactNode) => <div><label className={ui.label}>{label}</label>{node}</div>;

  return (
    <Card className="space-y-4">
      <div className="flex items-start justify-between gap-3">
        <div className="min-w-0">
          <h2 className="text-lg font-extrabold">🛏️ {t('hotel.roomN', { n: d.room.number })} · {d.customer.name}</h2>
          <p className={`text-sm ${ui.muted}`}>
            {t(`hotel.st.${status}` as DictKey)} · {date(s.arrival)} → {date(s.departure)} · {t('hotel.nightsN', { n: nightsBetween(s.arrival, s.departure) })}
            {' · '}{s.adults + s.children} 👤 · {t(`hotel.ch.${s.channel}` as DictKey)}
          </p>
          <p className={`text-sm ${ui.muted}`}>{d.room.type} · {t('hotel.ratePerNight', { amount: fmt(s.rate) })}{d.customer.phone ? ` · ${d.customer.phone}` : ''}</p>
          {s.notes && <p className="text-sm">📝 {s.notes}</p>}
          {s.cancel_reason && <p className={`text-sm ${ui.muted}`}>{s.cancel_reason}</p>}
        </div>
        <button type="button" onClick={onClose} className={`${ui.btnGhost} shrink-0 !py-1.5 text-sm`}>✕</button>
      </div>

      {open && !soloLectura && (
        <div className="flex flex-wrap gap-2">
          {p['hotel.reserve'] && !edit && (
            <button type="button" onClick={() => setEdit({ room: s.room_id, arrival: s.arrival, departure: s.departure, adults: String(s.adults), children: String(s.children), notes: s.notes ?? '' })}
              className={`${ui.btnGhost} !py-2 text-sm`}>✏️ {t('hotel.editStay')}</button>
          )}
          {p['hotel.rate'] && rate === null && <button type="button" onClick={() => setRate(String(s.rate))} className={`${ui.btnGhost} !py-2 text-sm`}>💲 {t('hotel.changeRate')}</button>}
          {status === 'reserved' && p['hotel.cancel'] && !cancel && (
            <>
              <button type="button" onClick={() => setCancel({ noShow: false, keep: false, reason: '' })} className={`${ui.btnGhost} !py-2 text-sm`}>🚫 {t('hotel.cancel')}</button>
              {s.arrival <= today && <button type="button" onClick={() => setCancel({ noShow: true, keep: activeDeposit > 0, reason: '' })} className={`${ui.btnGhost} !py-2 text-sm`}>⌛ {t('hotel.noShow')}</button>}
            </>
          )}
        </div>
      )}

      {edit && (
        <div className={section}>
          <div className="grid grid-cols-2 gap-2">
            {field(t('hotel.room'), (
              <select value={edit.room} onChange={(e) => setEdit({ ...edit, room: e.target.value })} className={ui.input}>
                {rooms.filter((r) => r.id === s.room_id || r.hk_status !== 'out_of_service').map((r) => <option key={r.id} value={r.id}>{r.number} · {r.type}</option>)}
              </select>
            ))}
            {status === 'reserved' ? field(t('hotel.arrival'), <input type="date" min={today} value={edit.arrival} onChange={(e) => setEdit({ ...edit, arrival: e.target.value })} className={ui.input} />) : <div />}
            {field(t('hotel.departure'), <input type="date" min={status === 'in_house' ? today : edit.arrival} value={edit.departure} onChange={(e) => setEdit({ ...edit, departure: e.target.value })} className={ui.input} />)}
            <div className="grid grid-cols-2 gap-2">
              {field(t('hotel.adults'), <input inputMode="numeric" value={edit.adults} onChange={(e) => setEdit({ ...edit, adults: e.target.value })} className={ui.input} />)}
              {field(t('hotel.children'), <input inputMode="numeric" value={edit.children} onChange={(e) => setEdit({ ...edit, children: e.target.value })} className={ui.input} />)}
            </div>
          </div>
          {field(t('pos.notes'), <input value={edit.notes} maxLength={500} onChange={(e) => setEdit({ ...edit, notes: e.target.value })} className={ui.input} />)}
          <div className="flex gap-2">
            <button type="button" disabled={busy} onClick={saveEdit} className={`${ui.btnPrimary} flex-1`}>{busy ? t('common.wait') : t('prod.save')}</button>
            <button type="button" onClick={() => setEdit(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
          </div>
        </div>
      )}

      {rate !== null && (
        <div className={`${section} flex items-end gap-2`}>
          <div className="flex-1">{field(t('hotel.rateNight'), <input inputMode="decimal" value={rate} onChange={(e) => setRate(e.target.value)} className={ui.input} />)}</div>
          <button type="button" disabled={busy} onClick={saveRate} className={ui.btnPrimary}>{t('prod.save')}</button>
          <button type="button" onClick={() => setRate(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
        </div>
      )}

      {cancel && (
        <div className={section}>
          <p className="font-bold">{cancel.noShow ? t('hotel.noShow') : t('hotel.cancel')}</p>
          {field(t('hotel.reason'), <input value={cancel.reason} maxLength={200} onChange={(e) => setCancel({ ...cancel, reason: e.target.value })} className={ui.input} />)}
          {activeDeposit > 0 && (
            <div className="space-y-1">
              <label className="flex items-center gap-2 text-sm"><input type="radio" checked={!cancel.keep} onChange={() => setCancel({ ...cancel, keep: false })} /> {t('hotel.refundDeposit', { amount: fmt(activeDeposit) })}</label>
              <label className="flex items-center gap-2 text-sm"><input type="radio" checked={cancel.keep} onChange={() => setCancel({ ...cancel, keep: true })} /> {t('hotel.keepDeposit', { amount: fmt(activeDeposit) })}</label>
            </div>
          )}
          <div className="flex gap-2">
            <button type="button" disabled={busy} onClick={doCancel} className={`${ui.btnPrimary} flex-1 !bg-red-600`}>{busy ? t('common.wait') : cancel.noShow ? t('hotel.noShow') : t('hotel.cancel')}</button>
            <button type="button" onClick={() => setCancel(null)} className={ui.btnGhost}>{t('common.back')}</button>
          </div>
        </div>
      )}

      {/* Ficha de los huéspedes: la llena recepción en el check-in (registro de huéspedes) */}
      {(canCheckin || d.guests.length > 0) && (
        <div className={section}>
          <h3 className="font-bold">🪪 {t('hotel.guests')}</h3>
          {canCheckin && !soloLectura ? (
            <>
              {guestList.map((g, i) => (
                <div key={i} className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
                  <div className="flex items-center justify-between">
                    <p className="text-sm font-semibold">{i === 0 ? t('hotel.mainGuest') : t('hotel.guestN', { n: i + 1 })}</p>
                    {i > 0 && <button type="button" onClick={() => setGuests(guestList.filter((_, j) => j !== i))} className={`text-xs ${ui.muted} hover:underline`}>{t('pos.removeItem')}</button>}
                  </div>
                  <div className="grid grid-cols-2 gap-2">
                    <div className="col-span-2">{field(t('hotel.fullName'), <input value={g.full_name} maxLength={120} onChange={(e) => setGuest(i, { full_name: e.target.value })} className={ui.input} />)}</div>
                    {field(t('hotel.docType'), (
                      <select value={g.doc_type} onChange={(e) => setGuest(i, { doc_type: e.target.value as Guest['doc_type'] })} className={ui.input}>
                        {DOC_TYPES.map((x) => <option key={x} value={x}>{t(`hotel.doc.${x}` as DictKey)}</option>)}
                      </select>
                    ))}
                    {field(t('hotel.docNumber'), <input value={g.doc_number} maxLength={30} onChange={(e) => setGuest(i, { doc_number: e.target.value })} className={ui.input} />)}
                    {field(t('hotel.nationality'), <input value={g.nationality} maxLength={2} placeholder="BO" onChange={(e) => setGuest(i, { nationality: e.target.value.toUpperCase() })} className={ui.input} />)}
                    {field(t('hotel.birthDate'), <input type="date" value={g.birth_date ?? ''} max={today} onChange={(e) => setGuest(i, { birth_date: e.target.value })} className={ui.input} />)}
                    {field(t('hotel.profession'), <input value={g.profession ?? ''} maxLength={60} onChange={(e) => setGuest(i, { profession: e.target.value })} className={ui.input} />)}
                    {field(t('hotel.origin'), <input value={g.origin ?? ''} maxLength={80} onChange={(e) => setGuest(i, { origin: e.target.value })} className={ui.input} />)}
                    <div className="col-span-2">{field(t('hotel.destination'), <input value={g.destination ?? ''} maxLength={80} onChange={(e) => setGuest(i, { destination: e.target.value })} className={ui.input} />)}</div>
                  </div>
                </div>
              ))}
              <div className="flex flex-wrap gap-2">
                {guestList.length < 20 && <button type="button" onClick={() => setGuests([...guestList, emptyGuest('', branch.country)])} className={`${ui.btnGhost} !py-2 text-sm`}>➕ {t('hotel.addGuest')}</button>}
                <button type="button" disabled={busy} onClick={saveGuests} className={`${ui.btnPrimary} flex-1 !bg-emerald-600`}>
                  {busy ? t('common.wait') : status === 'reserved' ? `🔑 ${t('hotel.checkin')}` : t('hotel.saveGuests')}
                </button>
              </div>
              {status === 'reserved' && d.room.hk_status !== 'clean' && d.room.hk_status !== 'inspected' && (
                <p className="text-sm text-amber-600 dark:text-amber-400">{t('hotel.e.roomNotReady')}</p>
              )}
            </>
          ) : (
            <ul className="space-y-1 text-sm">
              {d.guests.map((g, i) => <li key={g.id ?? i}>{g.full_name} · {t(`hotel.doc.${g.doc_type}` as DictKey)} {g.doc_number} · {g.nationality}</li>)}
            </ul>
          )}
        </div>
      )}

      {/* Anticipo: se cobra en la caja propia y queda a cuenta de la estadía */}
      {(d.deposits.length > 0 || (open && p['hotel.deposit'])) && (
        <div className={section}>
          <h3 className="font-bold">💵 {t('hotel.deposit')}</h3>
          {d.deposits.map((x) => (
            <div key={x.id} className={`flex items-center justify-between gap-2 text-sm ${x.refunded ? 'opacity-60' : ''}`}>
              <span>{when(x.at)} · {t(`cash.m.${x.method}` as DictKey)} · <b>{fmt(x.amount)}</b>{x.refunded ? ` · ${t('hotel.refunded')}` : ''}</span>
              <PaymentReceiptButtons paymentId={x.id} />
            </div>
          ))}
          {open && p['hotel.deposit'] && !soloLectura && (
            <CobroEnCaja errorText={hotelError} suggested={0} disabled={busy} fmt={fmt} flash={flash} onDone={() => { load(); onChanged(); }}
              onPay={(method, amount, uuid) => rpc('hotel_deposit', { p_stay: s.id, p_method: method, p_amount: amount, p_uuid: uuid })} />
          )}
        </div>
      )}

      {/* Cuenta de la habitación: noches, consumos y pedidos del restaurante */}
      {(status === 'in_house' || status === 'checked_out' || d.lines.length > 0) && (
        <div className={section}>
          <h3 className="font-bold">🧾 {t('hotel.folio')}</h3>
          {status === 'in_house' && s.rate > 0 && (
            <div className="flex justify-between text-sm"><span>{t('hotel.lodgingSoFar', { n: d.nights })}</span><b>{fmt(d.lodging)}</b></div>
          )}
          {d.lines.map((l) => (
            <div key={l.id} className="flex items-center justify-between gap-2 text-sm">
              <span className="min-w-0 truncate">{l.qty !== 1 ? `${l.qty} × ` : ''}{l.description}</span>
              <span className="flex shrink-0 items-center gap-2">
                <b>{fmt(l.total)}</b>
                {status === 'in_house' && p['hotel.charge_remove'] && !soloLectura && (
                  <button type="button" disabled={busy} onClick={() => run(() => rpc('hotel_remove_charge', { p_item: l.id }), t('hotel.chargeRemoved'))} aria-label={t('pos.removeItem')} className={`text-xs ${ui.muted} hover:underline`}>✕</button>
                )}
              </span>
            </div>
          ))}
          {d.orders.map((o) => (
            <div key={o.id} className="flex items-center justify-between gap-2 text-sm">
              <span>🍽️ {t('hotel.orderN', { n: o.ticket_no ?? '—' })} · {when(o.at)}</span>
              <span className="flex shrink-0 items-center gap-2">
                <b>{fmt(o.total)}</b>
                {status === 'in_house' && p['hotel.charge_remove'] && !soloLectura && (
                  <button type="button" disabled={busy} onClick={() => run(() => rpc('hotel_uncharge_order', { p_stay: s.id, p_order: o.id }), t('hotel.chargeRemoved'))} aria-label={t('pos.removeItem')} className={`text-xs ${ui.muted} hover:underline`}>✕</button>
                )}
              </span>
            </div>
          ))}

          {status === 'in_house' && p['hotel.charge'] && !soloLectura && (
            <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
              {catalog.length > 0 && field(t('inv.product'), (
                <select value={productId} onChange={(e) => setProductId(e.target.value)} className={ui.input}>
                  <option value="">{t('hotel.freeCharge')}</option>
                  {catalog.map((x) => <option key={x.id} value={x.id}>{x.name} · {fmt(x.price)}</option>)}
                </select>
              ))}
              <div className="grid grid-cols-4 gap-2">
                {!productId && <div className="col-span-2">{field(t('hotel.description'), <input value={desc} maxLength={200} onChange={(e) => setDesc(e.target.value)} className={ui.input} />)}</div>}
                {field(t('inv.qty'), <input inputMode="decimal" value={qty} onChange={(e) => setQty(e.target.value)} className={ui.input} />)}
                {!productId && field(t('hotel.price'), <input inputMode="decimal" value={price} onChange={(e) => setPrice(e.target.value)} className={ui.input} />)}
              </div>
              <div className="flex flex-wrap gap-2">
                <button type="button" disabled={busy} onClick={addCharge} className={`${ui.btnPrimary} flex-1 !py-2 text-sm`}>➕ {t('hotel.addCharge')}</button>
                <button type="button" onClick={loadOrders} className={`${ui.btnGhost} !py-2 text-sm`}>🍽️ {t('hotel.chargeOrder')}</button>
              </div>
              {orders && (orders.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('hotel.noOrders')}</p> : (
                <ul className="space-y-1">
                  {orders.map((o) => (
                    <li key={o.id} className="flex items-center justify-between gap-2 text-sm">
                      <span className="min-w-0 truncate">{t('hotel.orderN', { n: o.ticket_no ?? '—' })} · {o.label ?? ''} · {when(o.at)}</span>
                      <button type="button" disabled={busy} onClick={() => run(() => rpc('hotel_charge_order', { p_stay: s.id, p_order: o.id }), t('hotel.orderCharged'), () => setOrders(null))}
                        className={`${ui.btnGhost} shrink-0 !py-1 text-xs`}>{fmt(o.total)} →</button>
                    </li>
                  ))}
                </ul>
              ))}
            </div>
          )}

          <div className="space-y-1 border-t border-dashed border-slate-300 pt-2 text-sm dark:border-slate-700">
            {activeDeposit > 0 && <div className="flex justify-between"><span>{t('hotel.deposit')}</span><b>− {fmt(activeDeposit)}</b></div>}
            {(status === 'in_house' || status === 'checked_out') && (
              <div className="flex items-baseline justify-between"><span className="font-semibold">{t('hotel.balance')}</span><span className="text-xl font-extrabold">{fmt(Math.max(0, due))}</span></div>
            )}
          </div>

          {status === 'in_house' && p['hotel.checkout'] && !soloLectura && (
            <button type="button" disabled={busy} onClick={checkout} className={`${ui.btnPrimary} w-full py-3 text-base`}>{busy ? t('common.wait') : `🧳 ${t('hotel.checkout')}`}</button>
          )}
          {status === 'checked_out' && (d.balance ?? 0) > 0 && p['hotel.checkout'] && !soloLectura && (
            <CobroEnCaja errorText={hotelError} max={d.balance ?? 0} suggested={d.balance ?? 0} disabled={busy} fmt={fmt} flash={flash} onDone={() => { load(); onChanged(); }}
              onPay={(method, amount, uuid) => rpc('hotel_folio_pay', { p_stay: s.id, p_method: method, p_amount: amount, p_uuid: uuid })} />
          )}
          {d.order_status === 'confirmed' && <ReceiptButtons orderId={s.order_id} />}
        </div>
      )}
    </Card>
  );
}
