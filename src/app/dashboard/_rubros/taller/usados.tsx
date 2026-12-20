'use client';
// Servicio técnico: compra de un equipo usado.
// 1) Vendedor (se busca por su carnet: si ya es cliente no se duplica), foto de su carnet y foto del vendedor, con su autorización.
// 2) Verificación ATT: se abre att.gob.bo/verificacion con el IMEI copiado y se anota el resultado (la base guarda quién y cuándo).
//    Un IMEI reportado no se compra.
// 3) Segundo IMEI, estado (un usado nunca entra como nuevo) y color; prueba de funciones y precio pagado.
//    En efectivo sale de la caja abierta de quien compra.
// Todas las reglas las aplica la base (used_seller, used_purchase); el equipo entra al inventario por IMEI.
import { useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { parseAmount } from '../../_nucleo/datos/format';
import { PhotoPicker, photoErrorKey } from '../../_nucleo/interfaz/photo-picker';
import { uploadCustomerFile } from '../../_nucleo/clientes/archivos';
import { TestsChecklist } from './servicio';
import { woError, type TestResult } from './tipos';
import { CONDITIONS, conditionKey, type Condition } from '../../_nucleo/ventas/equipos';

/** Página oficial de la ATT para verificar si un IMEI está reportado (pide el IMEI y aceptar sus términos) */
const ATT_URL = 'https://att.gob.bo/verificacion';
type Method = 'cash' | 'qr_transfer' | 'card';
/** Un usado se compra como reacondicionado o usado A/B/C */
const USED_CONDITIONS = CONDITIONS.filter((c) => c !== 'new');

export function UsedPurchase({ branchId, products, fmt, flash, onDone, onCancel }: {
  branchId: string; products: { id: string; name: string; price: number }[]; fmt: (n: number) => string;
  flash: (ok: boolean, text: string) => void; onDone: () => void; onCancel: () => void;
}) {
  const { t } = useT();
  const [f, setF] = useState({ product: '', imei: '', imei2: '', color: '', name: '', doc: '', phone: '', notes: '', price: '' });
  const [condition, setCondition] = useState<Condition>('used_a');
  const [face, setFace] = useState<File | null>(null);
  const [att, setAtt] = useState<'clear' | 'reported' | null>(null);
  const [front, setFront] = useState<File | null>(null);
  const [back, setBack] = useState<File | null>(null);
  const [consent, setConsent] = useState(false);
  const [tests, setTests] = useState<Record<string, TestResult>>({});
  const [method, setMethod] = useState<Method>('cash');
  const [busy, setBusy] = useState(false);
  const set = (k: keyof typeof f, v: string) => setF((x) => ({ ...x, [k]: v }));
  const price = f.price.trim() === '' ? NaN : parseAmount(f.price);

  const openAtt = () => {
    void navigator.clipboard?.writeText(f.imei.replace(/[\s\-./]/g, '')).catch(() => undefined);
    window.open(ATT_URL, '_blank', 'noopener');
  };

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (Number.isNaN(price) || price <= 0) return flash(false, t('used.e.price'));
    if (!front) return flash(false, t('used.e.doc'));
    if (!consent) return flash(false, t('used.e.consent'));
    setBusy(true);
    try {
      const seller = await rpc<{ id: string; org: string }>('used_seller', { p_branch: branchId, p_name: f.name, p_tax_id: f.doc, p_phone: f.phone || null });
      let docFront: string; let docBack: string | null = null; let sellerPhoto: string | null = null;
      try {
        docFront = await uploadCustomerFile(seller.org, seller.id, front, 'used-doc');
        if (back) docBack = await uploadCustomerFile(seller.org, seller.id, back, 'used-docback');
        if (face) sellerPhoto = await uploadCustomerFile(seller.org, seller.id, face, 'used-face');
      } catch (err) { flash(false, t(photoErrorKey((err as Error).message))); return; }
      await rpc('used_purchase', {
        p_branch: branchId, p_seller: seller.id, p_product: f.product, p_identifier: f.imei, p_identifier2: f.imei2.trim() || null,
        p_condition: condition, p_color: f.color.trim() || null, p_att: att,
        p_doc_front: docFront, p_doc_back: docBack, p_seller_photo: sellerPhoto, p_consent: consent, p_tests: tests, p_notes: f.notes || null,
        p_price: price, p_method: method,
      });
      flash(true, t('used.bought'));
      onDone();
    } catch (err) { flash(false, woError((err as Error).message, t)); } finally { setBusy(false); }
  };

  return (
    <Card>
      <form onSubmit={submit} className="grid gap-3 sm:grid-cols-2">
        <h3 className="font-bold sm:col-span-2">♻️ {t('units.buyUsed')}</h3>
        {/* Equipo */}
        <select required value={f.product} onChange={(e) => set('product', e.target.value)} aria-label={t('units.pickProduct')} className={ui.input}>
          <option value="">{t('units.pickProduct')}</option>
          {products.map((p) => <option key={p.id} value={p.id}>{p.name} · {fmt(p.price)}</option>)}
        </select>
        <input required value={f.imei} onChange={(e) => { set('imei', e.target.value); setAtt(null); }} inputMode="numeric" maxLength={40}
          placeholder={t('shop.imei')} aria-label={t('shop.imei')} className={`${ui.input} font-mono`} />
        <input value={f.imei2} onChange={(e) => set('imei2', e.target.value)} inputMode="numeric" maxLength={40}
          placeholder={t('unit.imei2')} aria-label={t('unit.imei2')} className={`${ui.input} font-mono`} />
        <div className="grid grid-cols-2 gap-2">
          <select value={condition} onChange={(e) => setCondition(e.target.value as Condition)} aria-label={t('unit.condition')} className={ui.input}>
            {USED_CONDITIONS.map((c) => <option key={c} value={c}>{t(conditionKey(c))}</option>)}
          </select>
          <input value={f.color} onChange={(e) => set('color', e.target.value)} maxLength={40} placeholder={t('unit.color')} aria-label={t('unit.color')} className={ui.input} />
        </div>
        {products.length === 0 && <p className={`text-xs ${ui.muted} sm:col-span-2`}>{t('units.noSerial')}</p>}

        {/* Verificación ATT: se abre la página oficial con el IMEI copiado y se anota el resultado */}
        <div className="space-y-2 rounded-xl border border-slate-200 p-3 sm:col-span-2 dark:border-slate-800">
          <div className="flex items-center justify-between gap-2">
            <p className="text-sm font-bold">{t('used.att')}</p>
            <button type="button" disabled={!f.imei.trim()} onClick={openAtt} className={`${ui.btnGhost} !px-3 !py-1.5 text-sm`}>🔎 {t('used.attOpen')}</button>
          </div>
          <p className={`text-xs ${ui.muted}`}>{t('used.attHint')}</p>
          <div className="grid grid-cols-2 gap-2">
            {(['clear', 'reported'] as const).map((r) => (
              <button key={r} type="button" onClick={() => setAtt(r)}
                className={`rounded-xl px-3 py-2 text-sm font-semibold cursor-pointer ${att === r
                  ? (r === 'clear' ? 'bg-emerald-600 text-white' : 'bg-red-600 text-white')
                  : 'border border-slate-300 dark:border-slate-700'}`}>
                {r === 'clear' ? `✅ ${t('used.attClear')}` : `⛔ ${t('used.attReported')}`}
              </button>
            ))}
          </div>
          {att === 'reported' && <p className="text-sm font-semibold text-red-600 dark:text-red-400">{t('used.e.reported')}</p>}
        </div>

        {/* Vendedor y su carnet */}
        <input required value={f.name} onChange={(e) => set('name', e.target.value)} maxLength={120} placeholder={t('used.sellerName')} aria-label={t('used.sellerName')} className={ui.input} />
        <input required value={f.doc} onChange={(e) => set('doc', e.target.value)} maxLength={30} placeholder={t('used.sellerDoc')} aria-label={t('used.sellerDoc')} className={ui.input} />
        <input value={f.phone} onChange={(e) => set('phone', e.target.value)} inputMode="tel" maxLength={30} placeholder={t('used.sellerPhone')} aria-label={t('used.sellerPhone')} className={`${ui.input} sm:col-span-2`} />
        <div className="space-y-1">
          <p className="text-xs font-semibold">{t('used.docFront')}</p>
          <PhotoPicker value={front} onChange={setFront} disabled={busy} />
        </div>
        <div className="space-y-1">
          <p className="text-xs font-semibold">{t('used.docBack')}</p>
          <PhotoPicker value={back} onChange={setBack} disabled={busy} />
        </div>
        <div className="space-y-1 sm:col-span-2">
          <p className="text-xs font-semibold">{t('used.sellerPhoto')}</p>
          <PhotoPicker value={face} onChange={setFace} disabled={busy} facing="user" />
        </div>
        <label className="flex items-start gap-2 text-sm cursor-pointer sm:col-span-2">
          <input type="checkbox" checked={consent} onChange={(e) => setConsent(e.target.checked)} className="mt-0.5 h-4 w-4 accent-blue-600" />
          {t('used.consent')}
        </label>

        {/* Prueba de funciones y estado */}
        <div className="sm:col-span-2">
          <p className="text-sm font-bold">🧪 {t('shop.tests')}</p>
          <TestsChecklist value={tests} onChange={setTests} />
        </div>
        <input value={f.notes} onChange={(e) => set('notes', e.target.value)} maxLength={500} placeholder={t('used.notes')} aria-label={t('used.notes')} className={`${ui.input} sm:col-span-2`} />

        {/* Precio y pago */}
        <input required inputMode="decimal" value={f.price} onChange={(e) => set('price', e.target.value)} placeholder={t('used.price')} aria-label={t('used.price')} className={ui.input} />
        <div className="grid grid-cols-3 gap-1.5" role="radiogroup" aria-label={t('cash.method')}>
          {(['cash', 'qr_transfer', 'card'] as Method[]).map((m) => (
            <button key={m} type="button" role="radio" aria-checked={method === m} onClick={() => setMethod(m)}
              className={`rounded-xl px-2 py-2 text-xs font-semibold cursor-pointer ${method === m ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
              {t(`cash.m.${m}`)}
            </button>
          ))}
        </div>

        <div className="grid grid-cols-2 gap-2 pt-1 sm:col-span-2">
          <button type="button" onClick={onCancel} className={ui.btnGhost}>{t('prod.cancel')}</button>
          <button type="submit" disabled={busy || !f.product || !f.imei.trim() || att === 'reported'} className={ui.btnPrimary}>
            {busy ? t('common.wait') : t('units.buyUsed')}
          </button>
        </div>
      </form>
    </Card>
  );
}
