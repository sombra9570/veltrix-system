'use client';
// Salud: cobrar la consulta. El precio del servicio (cambiarlo es un permiso aparte), una sesión del paquete del paciente o
// su convenio (el seguro cubre su porcentaje y queda pendiente de cobro al seguro) y los productos vendidos. La cuenta se
// cobra ahí mismo en la caja propia o queda para cobrarla en la caja.
import { useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { parseAmount } from '../../_nucleo/datos/format';
import { CobroEnCaja } from '../../_nucleo/ventas/cobro-en-caja';
import { clError, type Appointment, type PatientFile, type ScreenProps, type Setup } from './tipos';

export function Cobro({ a, branch, setup, flash, fmt, onCancel, onDone }: {
  a: Appointment; branch: ScreenProps['branch']; setup: Setup; flash: (ok: boolean, text: string) => void; fmt: (n: number) => string;
  onCancel: () => void; onDone: () => void;
}) {
  const { t } = useT();
  const p = branch.perms;
  const [price, setPrice] = useState(String(a.price));
  const [how, setHow] = useState<'normal' | 'package' | 'plan'>('normal');
  const [pkg, setPkg] = useState('');
  const [plan, setPlan] = useState('');
  const [items, setItems] = useState<{ product: string; qty: string }[]>([]);
  const [file, setFile] = useState<PatientFile | null>(null);
  const [busy, setBusy] = useState(false);
  const [result, setResult] = useState<{ order_id: string | null; total: number; covered: number; balance: number } | null>(null);

  useEffect(() => {
    rpc<PatientFile>('cl_patient', { p_branch: branch.id, p_customer: a.customer_id }).then(setFile).catch(() => setFile(null));
  }, [branch.id, a.customer_id]);

  const packages = (file?.packages ?? []).filter((k) => k.product_id === a.product_id && Number(k.balance) <= 0.004);
  const plans = (file?.plans ?? []).filter((x) => !x.valid_until || x.valid_until >= branch.today)
    .map((x) => ({ ...x, pct: setup.plans.find((y) => y.id === x.plan_id)?.prices.find((z) => z.product_id === a.product_id)?.covered_pct ?? null }))
    .filter((x) => x.pct !== null);
  const base = parseAmount(price);
  const chosen = plans.find((x) => x.plan_id === plan);
  const covered = how === 'plan' && chosen ? Math.round(base * Number(chosen.pct)) / 100 : 0;
  const serviceDue = how === 'package' ? 0 : base - covered;
  const productsTotal = items.reduce((n, i) => n + (setup.products.find((x) => x.id === i.product)?.price ?? 0) * parseAmount(i.qty), 0);
  const total = serviceDue + productsTotal;
  const ok = !Number.isNaN(base) && base >= 0 && (how !== 'package' || pkg) && (how !== 'plan' || plan) && items.every((i) => i.product && parseAmount(i.qty) > 0);

  const save = async () => {
    setBusy(true);
    try {
      const r = await rpc<{ order_id: string | null; total: number; covered: number; balance: number }>('cl_checkout', {
        p_appointment: a.id, p_price: base, p_package: how === 'package' ? pkg : null, p_plan: how === 'plan' ? plan : null,
        p_products: items.map((i) => ({ product_id: i.product, qty: parseAmount(i.qty) })),
      });
      flash(true, t('cl.checkedOut'));
      if (r?.order_id && Number(r.balance) > 0.004) setResult(r); else onDone();
    } catch (e) { flash(false, clError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  if (result?.order_id) {
    return (
      <Card className="space-y-3">
        <h3 className="font-bold">💵 {t('cl.checkout')} · {a.customer}</h3>
        <p className="text-sm">{t('cl.balanceDue', { amount: fmt(Number(result.balance)) })}</p>
        {Number(result.covered) > 0 && <p className={`text-sm ${ui.muted}`}>{t('cl.claimPending', { amount: fmt(Number(result.covered)) })}</p>}
        <CobroEnCaja errorText={clError} max={Number(result.balance)} suggested={Number(result.balance)} disabled={busy} fmt={fmt} flash={flash} onDone={onDone}
          onPay={(method, amount, uuid) => rpc('cl_pay', { p_order: result.order_id, p_method: method, p_amount: amount, p_uuid: uuid })} />
        <button type="button" onClick={onDone} className={`${ui.btnGhost} w-full text-sm`}>{t('cl.payLater')}</button>
      </Card>
    );
  }
  return (
    <Card className="space-y-3">
      <h3 className="font-bold">💵 {t('cl.checkout')} · {a.customer}</h3>
      <div className="grid grid-cols-2 gap-2">
        <div><label className={ui.label}>{a.service}</label>
          <input value={price} inputMode="decimal" disabled={!p['clinic.price'] || how === 'package'} onChange={(e) => setPrice(e.target.value)} className={ui.input} /></div>
        {(packages.length > 0 || (p['clinic.plans'] && plans.length > 0)) && (
          <div><label className={ui.label}>{t('cl.payWith')}</label>
            <select value={how} onChange={(e) => setHow(e.target.value as typeof how)} className={ui.input}>
              <option value="normal">{t('cl.payNormal')}</option>
              {packages.length > 0 && <option value="package">{t('cl.payPackage')}</option>}
              {p['clinic.plans'] && plans.length > 0 && <option value="plan">{t('cl.payPlan')}</option>}
            </select></div>
        )}
      </div>
      {how === 'package' && (
        <select value={pkg} onChange={(e) => setPkg(e.target.value)} aria-label={t('cl.payPackage')} className={ui.input}>
          <option value="">—</option>
          {packages.map((k) => <option key={k.id} value={k.id}>{k.name} · {t('cl.sessionsLeft', { n: k.sessions_left, total: k.sessions_total })}</option>)}
        </select>
      )}
      {how === 'plan' && (
        <select value={plan} onChange={(e) => setPlan(e.target.value)} aria-label={t('cl.payPlan')} className={ui.input}>
          <option value="">—</option>
          {plans.map((x) => <option key={x.plan_id} value={x.plan_id}>{x.name}{x.member_no ? ` · ${x.member_no}` : ''} · {t('cl.coversPct', { pct: x.pct ?? 0 })}</option>)}
        </select>
      )}
      {setup.products.length > 0 && (
        <div className="space-y-2">
          {items.map((i, k) => (
            <div key={k} className="flex gap-2">
              <select value={i.product} onChange={(e) => setItems(items.map((x, j) => (j === k ? { ...x, product: e.target.value } : x)))} aria-label={t('cl.product')} className={`${ui.input} min-w-0 flex-1`}>
                <option value="">—</option>
                {setup.products.map((x) => <option key={x.id} value={x.id}>{x.name} · {fmt(x.price)}</option>)}
              </select>
              <input value={i.qty} inputMode="decimal" aria-label={t('cl.qty')} onChange={(e) => setItems(items.map((x, j) => (j === k ? { ...x, qty: e.target.value } : x)))} className={`${ui.input} !w-20`} />
              <button type="button" onClick={() => setItems(items.filter((_, j) => j !== k))} aria-label={t('pos.removeItem')} className={`${ui.btnGhost} !px-2`}>✕</button>
            </div>
          ))}
          <button type="button" onClick={() => setItems([...items, { product: '', qty: '1' }])} className={`${ui.btnGhost} !py-1 text-sm`}>➕ {t('cl.addProduct')}</button>
        </div>
      )}
      <div className="space-y-1 text-sm">
        {covered > 0 && <div className="flex justify-between"><span>{t('cl.coveredByPlan')}</span><span>{fmt(covered)}</span></div>}
        <div className="flex justify-between font-bold"><span>{t('cl.patientPays')}</span><span>{fmt(Math.max(0, total))}</span></div>
      </div>
      <div className="flex gap-2">
        <button type="button" disabled={busy || !ok} onClick={() => void save()} className={`${ui.btnPrimary} flex-1`}>{busy ? t('common.wait') : t('cl.checkoutConfirm')}</button>
        <button type="button" onClick={onCancel} className={ui.btnGhost}>{t('prod.cancel')}</button>
      </div>
    </Card>
  );
}
