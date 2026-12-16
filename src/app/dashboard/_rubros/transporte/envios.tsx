'use client';
// Transporte (Mixto): registrar un envío de Mensajería (tarifa por zona de Delivery) o un flete de Carga por viaje
// (precio por viaje). Cada empresa usa uno o los dos, según los permisos que da a cada rol. El envío pasa al tablero
// de Delivery y el repartidor cobra al entregar solo lo que paga quien recibe.
import { useCallback, useEffect, useState, type ReactNode } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { money, parseAmount } from '../../_nucleo/datos/format';
import { friendlyError, type ErrorRule, type Translate } from '../../_nucleo/datos/errores';
import { useSoloLectura } from '../../../auth-system';
import { Loading } from '../../_nucleo/interfaz/fit';
import { useManyBranches } from '../../_nucleo/organizacion/many-branches';
import { useNotice } from '../../_nucleo/datos/notice';
import { NoticeBox } from '../../_nucleo/interfaz/aviso';
import { attachPaymentProof, useShiftQr } from '../../_nucleo/ventas/sale-files';
import { PosTabs } from '../../_nucleo/ventas/pos-tabs';
import { ReceiptButtons } from '../../_nucleo/ventas/receipt-buttons';
import { CreditForm, CustomerPick, OpenShiftHere, PayHere } from '../../_nucleo/ventas/punto-de-venta/pedido';
import { addDays, type Branch, type Cust, type PayMethod } from '../../_nucleo/ventas/punto-de-venta/tipos';
import { useLoadOnOpen } from '../../../../lib/hooks';
import { DeliverySetup } from '../delivery/delivery';
import { useOwnerOptional } from '../../owner/owner-context';

type Kind = 'courier' | 'freight';
type Payer = 'sender' | 'recipient' | 'credit';
type Zone = { id: string; name: string; fee: number; eta_min: number | null };
type Form = { delivery_on: boolean; can: { courier: boolean; freight: boolean; credit: boolean }; zones: Zone[] };

const TRANSPORT_ERRORS: ErrorRule[] = [
  { match: 'TRANSPORT_OFF', key: 'ship.e.off' },
  { match: 'COURIER_OFF', key: 'ship.e.courierOff' },
  { match: 'FREIGHT_OFF', key: 'ship.e.freightOff' },
  { match: 'DELIVERY_OFF', key: 'ship.deliveryOff' },
  { match: 'SHIPMENT_INCOMPLETE', key: 'ship.e.incomplete' },
  { match: 'ZONE_REQUIRED', key: 'ship.e.zone' },
  { match: 'PRICE_REQUIRED', key: 'ship.e.price' },
  { match: 'PAY_REQUIRED', key: 'ship.payNoShift' },
];
const trError = (msg: string, t: Translate) => friendlyError(msg, t, TRANSPORT_ERRORS);

/** `switcher`: en una empresa que además vende productos, el botón para pasar a Vender */
export function EnviosScreen({ switcher }: { switcher?: ReactNode }) {
  const { t, lang } = useT();
  const soloLectura = useSoloLectura();
  const manyBranches = useManyBranches();
  const [msg, , flash] = useNotice();
  const [branches, setBranches] = useState<Branch[] | null>(null);
  const [branchId, setBranchId] = useState('');
  const [form, setForm] = useState<Form | null>(null);
  const [formErr, setFormErr] = useState('');
  const [busy, setBusy] = useState(false);
  // El administrador enciende Delivery y arma las zonas y tarifas de Mensajería aquí mismo
  const owner = useOwnerOptional();
  const canSetup = !!owner && !owner.manager;
  const [setupOpen, setSetupOpen] = useState(false);

  // Datos del envío
  const [kindPicked, setKind] = useState<Kind>('courier');
  const [zone, setZone] = useState('');
  const [price, setPrice] = useState('');
  const [cargo, setCargo] = useState('');
  const [recipient, setRecipient] = useState('');
  const [phone, setPhone] = useState('');
  const [drop, setDrop] = useState('');
  const [pickup, setPickup] = useState('');
  const [plate, setPlate] = useState('');
  const [date, setDate] = useState('');
  const [notes, setNotes] = useState('');
  const [payerPicked, setPayer] = useState<Payer>('recipient');

  // Cliente que envía (opcional; obligatorio a crédito)
  const [custQuery, setCustQuery] = useState('');
  const [custs, setCusts] = useState<Cust[]>([]);
  const [customer, setCustomer] = useState<Cust | null>(null);
  const [count, setCount] = useState('1');
  const [every, setEvery] = useState(30);
  const [firstDue, setFirstDue] = useState(addDays(30));

  // Caja propia: paga quien envía y se cobra aquí mismo
  const [myShift, setMyShift] = useState<string | null>(null);
  const [registers, setRegisters] = useState<{ id: string; name: string; busy: boolean }[]>([]);
  const [openReg, setOpenReg] = useState('');
  const [openCash, setOpenCash] = useState('');
  const shiftQr = useShiftQr(myShift ?? '');
  const payMethods: PayMethod[] = ['cash', 'card'];
  const [payNow, setPayNow] = useState<PayMethod>('cash');
  const [proof, setProof] = useState<File | null>(null);
  const [received, setReceived] = useState('');
  const [last, setLast] = useState<{ id: string; paid: boolean } | null>(null);

  useEffect(() => {
    rpc<Branch[]>('transport_branches')
      .then((b) => { setBranches(b ?? []); if (b?.length) setBranchId(b[0].id); })
      .catch(() => setBranches([]));
  }, []);
  const branch = branches?.find((b) => b.id === branchId);
  const fmt = (n: number) => money(Number(n), branch?.currency ?? 'USD', lang);

  const load = useCallback(async () => {
    if (!branchId) return;
    try { setForm(await rpc<Form>('transport_form', { p_branch: branchId })); setFormErr(''); }
    catch (e) { setForm(null); setFormErr(trError((e as Error).message, t)); }
  }, [branchId, t]);
  useLoadOnOpen(load);

  const loadShift = useCallback(() => {
    rpc<{ shift: { id: string } | null; registers?: { id: string; name: string; busy: boolean }[] }>('cashier_home')
      .then((h) => { setMyShift(h?.shift?.id ?? null); setRegisters(h?.registers ?? []); })
      .catch(() => { setMyShift(null); setRegisters([]); });
  }, []);
  useEffect(() => { loadShift(); }, [loadShift, branchId]);
  const freeRegisters = registers.filter((x) => !x.busy);
  const openShiftHere = async () => {
    const reg = openReg || freeRegisters[0]?.id;
    const amount = parseAmount(openCash || '0');
    if (!reg || Number.isNaN(amount) || amount < 0) return flash(false, t('cash.invalidAmount'));
    setBusy(true);
    try { await rpc('open_shift', { p_register: reg, p_opening_cash: amount }); setOpenCash(''); loadShift(); flash(true, t('pos.shiftOpened')); }
    catch (e) { flash(false, trError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  // Formas que la empresa le permite a este usuario: Mensajería, Carga por viaje o las dos
  const kinds: Kind[] = form ? (['courier', 'freight'] as const).filter((k) => form.can[k]) : [];
  const kind: Kind = kinds.includes(kindPicked) ? kindPicked : (kinds[0] ?? 'courier');
  const payers: Payer[] = ['sender', 'recipient', ...(form?.can.credit ? ['credit' as const] : [])];
  const payer: Payer = payers.includes(payerPicked) ? payerPicked : 'recipient';
  const zoneRow = form?.zones.find((z) => z.id === zone);
  const total = kind === 'courier' ? Number(zoneRow?.fee ?? 0) : (parseAmount(price) || 0);
  const nInst = Math.max(1, Math.min(120, parseInt(count, 10) || 1));

  // Clientes de la empresa: a crédito se listan siempre; si no, al buscar
  useEffect(() => {
    if (!branchId || customer || (payer !== 'credit' && !custQuery.trim())) return;
    const id = setTimeout(() => {
      rpc<Cust[]>('customers_list', { p_branch: branchId, p_search: custQuery || null })
        .then((r) => setCusts((r ?? []).slice(0, 8)))
        .catch(() => setCusts([]));
    }, 250);
    return () => clearTimeout(id);
  }, [payer, branchId, custQuery, customer]);

  const reset = () => {
    setZone(''); setPrice(''); setCargo(''); setRecipient(''); setPhone(''); setDrop(''); setPickup('');
    setPlate(''); setDate(''); setNotes(''); setCustomer(null); setCustQuery(''); setReceived(''); setProof(null);
  };

  const register = async () => {
    if (!branchId || !form) return;
    if (soloLectura) return flash(false, t('err.suspended'));
    if (!cargo.trim() || !recipient.trim() || !drop.trim()) return flash(false, t('ship.e.incomplete'));
    if (kind === 'courier' && !zoneRow) return flash(false, t('ship.e.zone'));
    if (kind === 'freight' && !(total > 0)) return flash(false, t('ship.e.price'));
    if (payer === 'credit' && !customer) return flash(false, t('pos.pickCustomer'));
    if (payer === 'sender' && !myShift) return flash(false, t('ship.payNoShift'));
    setBusy(true);
    const payId = crypto.randomUUID();
    try {
      const shipment = {
        kind, payer, cargo, recipient, phone, drop, pickup, notes,
        ...(kind === 'courier' ? { zone_id: zone } : { price: String(Math.round(total * 100) / 100), plate, date }),
      };
      const orderId = await rpc<string>('transport_shipment_create', {
        p_branch: branchId, p_shipment: shipment, p_uuid: crypto.randomUUID(), p_customer: customer?.id ?? null,
        p_pay_method: payer === 'sender' ? payNow : null, p_shift: payer === 'sender' ? myShift : null,
        p_pay_uuid: payer === 'sender' ? payId : null,
        p_credit: payer === 'credit' ? { count: nInst, every_days: every, first_due: firstDue } : null,
      });
      // Cobro por QR: la foto del comprobante queda unida al cobro
      const okProof = payer !== 'sender' || payNow !== 'qr_transfer' || await attachPaymentProof(shiftQr, payId, proof);
      const name = recipient.trim();
      flash(okProof, okProof ? t('ship.sent', { kind: t(kind === 'courier' ? 'ship.courier' : 'ship.freight'), name }) : t('qr.proofFailed'));
      setLast({ id: orderId, paid: payer === 'sender' });
      reset();
    } catch (e) {
      flash(false, trError((e as Error).message, t));
    } finally {
      setBusy(false);
    }
  };

  if (branches === null) return <Loading />;

  const field = (label: string, value: string, set: (v: string) => void, opts: { max?: number; inputMode?: 'decimal' | 'tel'; type?: string } = {}) => (
    <div>
      <label className={ui.label}>{label}</label>
      <input value={value} onChange={(e) => set(e.target.value)} maxLength={opts.max ?? 200} inputMode={opts.inputMode} type={opts.type ?? 'text'} className={ui.input} />
    </div>
  );
  const pill = (on: boolean) => `rounded-xl px-2 py-2.5 text-sm font-bold cursor-pointer ${on ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`;

  return (
    <div className="space-y-5 pb-24 desk:pb-0">
      <PosTabs />
      {switcher}
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div className="min-w-0">
          <h1 className="text-xl font-extrabold sm:text-2xl">🚐 {t('ship.title')}</h1>
          {branch && <p className={`text-sm ${ui.muted}`}>{manyBranches ? `${branch.company} · ${branch.name}` : branch.company}</p>}
        </div>
        {branches.length > 1 && (
          <select aria-label={t('pos.branch')} value={branchId} onChange={(e) => { setBranchId(e.target.value); reset(); }} className={`${ui.input} !w-auto`}>
            {branches.map((b) => <option key={b.id} value={b.id}>{b.company} · {b.name}</option>)}
          </select>
        )}
      </div>
      <NoticeBox msg={msg} />
      {canSetup && form && (setupOpen || !form.delivery_on || (form.can.courier && form.zones.length === 0)) ? (
        <div className="space-y-2">
          <DeliverySetup branchId={branchId} flash={flash} />
          <button type="button" onClick={() => { setSetupOpen(false); void load(); }} className={`${ui.btnPrimary} w-full py-2.5`}>{t('ship.setupDone')}</button>
        </div>
      ) : canSetup && form && (
        <button type="button" onClick={() => setSetupOpen(true)} className={`${ui.btnGhost} !py-1.5 text-sm`}>⚙️ {t('ship.setup')}</button>
      )}

      {branches.length === 0 ? (
        <Card><p className={`text-sm ${ui.muted}`}>{t('ship.noAccess')}</p></Card>
      ) : !form ? (
        formErr ? <Card><p className={`text-sm ${ui.muted}`}>{formErr}</p></Card> : <Loading />
      ) : !form.delivery_on ? (
        canSetup ? null : <Card><p className={`text-sm ${ui.muted}`}>{t('ship.deliveryOff')}</p></Card>
      ) : (
        <Card className="mx-auto max-w-2xl space-y-4">
          {last && (
            <div className="flex flex-wrap items-center gap-2 rounded-xl border border-emerald-300 bg-emerald-50 p-2.5 text-sm dark:border-emerald-500/30 dark:bg-emerald-500/10">
              <span className="min-w-0 flex-1 font-bold text-emerald-700 dark:text-emerald-300">✅ {t('ship.lastOk')}</span>
              {last.paid && <ReceiptButtons orderId={last.id} />}
            </div>
          )}
          {kinds.length > 1 && (
            <div className="grid grid-cols-2 gap-2" role="group" aria-label={t('ship.kind')}>
              {kinds.map((k) => (
                <button key={k} type="button" aria-pressed={kind === k} onClick={() => setKind(k)} className={pill(kind === k)}>
                  {k === 'courier' ? `📦 ${t('ship.courier')}` : `🚛 ${t('ship.freight')}`}
                </button>
              ))}
            </div>
          )}
          {kinds.length === 1 && <p className="font-bold">{kind === 'courier' ? `📦 ${t('ship.courier')}` : `🚛 ${t('ship.freight')}`}</p>}

          {field(t('ship.cargo'), cargo, setCargo)}
          <div className="grid gap-3 sm:grid-cols-2">
            {field(t('ship.recipient'), recipient, setRecipient, { max: 120 })}
            {field(t('ship.phone'), phone, setPhone, { max: 40, inputMode: 'tel' })}
          </div>
          {field(t('ship.drop'), drop, setDrop, { max: 300 })}
          {field(t('ship.pickup'), pickup, setPickup, { max: 300 })}

          {kind === 'courier' ? (
            <div>
              <label className={ui.label}>{t('ship.zone')}</label>
              {form.zones.length === 0 ? (
                <p className={`text-sm ${ui.muted}`}>{t('ship.noZones')}</p>
              ) : (
                <select value={zone} onChange={(e) => setZone(e.target.value)} className={ui.input}>
                  <option value="">{t('ship.pickZone')}</option>
                  {form.zones.map((z) => <option key={z.id} value={z.id}>{z.name} · {fmt(Number(z.fee))}</option>)}
                </select>
              )}
            </div>
          ) : (
            <div className="grid gap-3 sm:grid-cols-3">
              {field(t('ship.price'), price, (v) => setPrice(v.replace(/[^\d.,]/g, '')), { max: 14, inputMode: 'decimal' })}
              {field(t('ship.plate'), plate, setPlate, { max: 20 })}
              {field(t('ship.date'), date, setDate, { type: 'date' })}
            </div>
          )}

          {/* Quién paga */}
          <div>
            <p className={ui.label}>{t('ship.payer')}</p>
            <div className={`grid gap-2 ${payers.length === 3 ? 'grid-cols-3' : 'grid-cols-2'}`}>
              {payers.map((p) => (
                <button key={p} type="button" aria-pressed={payer === p} onClick={() => setPayer(p)} className={pill(payer === p)}>
                  {t(`ship.payer.${p}` as never)}
                </button>
              ))}
            </div>
          </div>
          {payer === 'credit' ? (
            <CreditForm
              customer={customer} onCustomer={setCustomer} custQuery={custQuery} onCustQuery={setCustQuery} custs={custs}
              count={count} onCount={setCount}
              every={every} onEvery={(d) => { setEvery(d); setFirstDue(addDays(d)); }}
              firstDue={firstDue} onFirstDue={setFirstDue}
              installment={total > 0 ? { n: nInst, amount: total / nInst } : null} fmt={fmt} />
          ) : (
            <div>
              <p className={ui.label}>{t('ship.sender')}</p>
              <CustomerPick customer={customer} onCustomer={setCustomer} custQuery={custQuery} onCustQuery={setCustQuery} custs={custs} fmt={fmt} />
            </div>
          )}
          <div>
            <label className={ui.label}>{t('pos.notes')}</label>
            <input value={notes} onChange={(e) => setNotes(e.target.value)} maxLength={200} className={ui.input} />
          </div>

          <div className="flex items-baseline justify-between border-t border-slate-200 pt-3 dark:border-slate-800">
            <span className="font-semibold">{t('pos.total')}</span>
            <span className="text-2xl font-extrabold">{fmt(total)}</span>
          </div>
          {payer === 'recipient' && total > 0 && <p className={`text-sm ${ui.muted}`}>{t('ship.collectOnDelivery', { amount: fmt(total) })}</p>}

          {payer === 'sender' && myShift && (
            <PayHere methods={payMethods} method={payNow} onMethod={setPayNow} qr={shiftQr} proof={proof} onProof={setProof}
              received={received} onReceived={setReceived} total={total} busy={busy} disabled={busy || soloLectura || !(total > 0)}
              onCharge={register} fmt={fmt} />
          )}
          {payer === 'sender' && !myShift && (freeRegisters.length > 0 ? (
            <OpenShiftHere registers={freeRegisters} register={openReg} onRegister={setOpenReg}
              cash={openCash} onCash={setOpenCash} busy={busy} onOpen={openShiftHere} />
          ) : (
            <p className={`text-sm ${ui.muted}`}>{t('ship.payNoShift')}</p>
          ))}
          {payer !== 'sender' && (
            <button type="button" disabled={busy || soloLectura} onClick={register} className={`${ui.btnPrimary} w-full py-3 text-base`}>
              {busy ? t('common.wait') : `${t('ship.register')} →`}
            </button>
          )}
        </Card>
      )}
    </div>
  );
}
