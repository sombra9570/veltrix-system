'use client';
// Taller: repuestos que faltan. Se piden al proveedor por WhatsApp, se sigue su estado y, cuando llegan, el almacén
// los recibe: entran al inventario (como compra al proveedor, con su costo) y se agregan solos a la orden si sigue abierta.
import { useCallback, useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { parseAmount } from '../../_nucleo/datos/format';
import { useLoadOnOpen } from '../../_nucleo/datos/sync';
import { Loading } from '../../_nucleo/interfaz/fit';
import { IconClose } from '../../../icons';
import { openWa, woError, type Call, type CatalogItem, type Detail, type Part, type Perms } from './tipos';

type Supplier = { id: string; name: string; phone: string | null };
type Pending = Part & { work_order_id: string; no: string; asset: string | null };

/** Catálogo de productos con inventario (los repuestos que se pueden recibir) */
function useGoods(branchId: string, on: boolean) {
  const [goods, setGoods] = useState<CatalogItem[]>([]);
  useEffect(() => {
    if (!on) return;
    rpc<CatalogItem[]>('pos_catalog', { p_branch: branchId }).then((c) => setGoods((c ?? []).filter((x) => x.type === 'good'))).catch(() => setGoods([]));
  }, [branchId, on]);
  return goods;
}

/** Llegó el repuesto: qué producto es (si se pidió por descripción), cuánto costó y la factura del proveedor */
function ReceiveForm({ part, goods, busy, onReceive, onCancel }: {
  part: Part; goods: CatalogItem[]; busy: boolean; onCancel: () => void;
  onReceive: (args: { p_product: string | null; p_cost: number; p_doc_ref: string }) => void;
}) {
  const { t } = useT();
  const [product, setProduct] = useState(part.product_id ?? '');
  const [cost, setCost] = useState('');
  const [doc, setDoc] = useState('');
  const n = parseAmount(cost);
  const bad = cost.trim() === '' || Number.isNaN(n) || n < 0 || !product;
  return (
    <div className="grid w-full gap-2 rounded-xl border border-slate-200 p-3 sm:grid-cols-2 dark:border-slate-800">
      {!part.product_id && (
        <select value={product} onChange={(e) => setProduct(e.target.value)} className={`${ui.input} sm:col-span-2`} aria-label={t('shop.pr.product')}>
          <option value="">{t('shop.pr.product')}</option>
          {goods.map((g) => <option key={g.id} value={g.id}>{g.name}</option>)}
        </select>
      )}
      <input inputMode="decimal" value={cost} onChange={(e) => setCost(e.target.value)} placeholder={t('shop.pr.cost')} className={ui.input} />
      <input value={doc} onChange={(e) => setDoc(e.target.value)} maxLength={120} placeholder={t('shop.pr.doc')} className={ui.input} />
      <p className={`text-xs sm:col-span-2 ${ui.muted}`}>{t('shop.pr.hint')}</p>
      <div className="grid grid-cols-2 gap-2 sm:col-span-2">
        <button type="button" onClick={onCancel} className={ui.btnGhost}>{t('prod.cancel')}</button>
        <button type="button" disabled={busy || bad} onClick={() => onReceive({ p_product: product || null, p_cost: n, p_doc_ref: doc })} className={ui.btnPrimary}>📥 {t('shop.pr.receive')}</button>
      </div>
    </div>
  );
}

/** Mensaje al proveedor por WhatsApp (se abre al tocar) */
function askSupplier(t: ReturnType<typeof useT>['t'], p: { description: string; qty: number }, phone: string | null, vehicle: string) {
  openWa(phone, [t('shop.partsWaHello'), `• ${Number(p.qty)} × ${p.description}`, vehicle ? `🔧 ${vehicle}` : ''].filter(Boolean).join('\n'));
}

/** En la orden: pedir lo que falta, seguir el pedido y recibirlo */
export function PartsOrder({ d, branchId, perms, open, busy, call }: { d: Detail; branchId: string; perms: Perms; open: boolean; busy: boolean; call: Call }) {
  const { t } = useT();
  const [suppliers, setSuppliers] = useState<Supplier[]>([]);
  const goods = useGoods(branchId, open);
  const [product, setProduct] = useState('');
  const [desc, setDesc] = useState('');
  const [qty, setQty] = useState('1');
  const [sup, setSup] = useState('');
  const [receiving, setReceiving] = useState<string | null>(null);
  useEffect(() => {
    if (!open || !perms.parts_order) return;
    rpc<Supplier[]>('wo_suppliers', { p_branch: branchId }).then((r) => setSuppliers(r ?? [])).catch(() => setSuppliers([]));
  }, [branchId, open, perms.parts_order]);
  const a = d.asset;
  const vehicle = a ? [a.brand, a.model, a.year].filter(Boolean).join(' ') : '';
  const name = product ? goods.find((g) => g.id === product)?.name ?? '' : desc.trim();
  const add = async () => {
    const supplier = suppliers.find((x) => x.id === sup) ?? null;
    const q = parseAmount(qty) || 1;
    if (supplier?.phone) askSupplier(t, { description: name, qty: q }, supplier.phone, vehicle);
    const ok = await call('wo_part_request', { p_wo: d.id, p_product: product || null, p_description: desc, p_qty: q, p_supplier: sup || null }, t('shop.partsAsked'));
    if (ok) { setProduct(''); setDesc(''); setQty('1'); }
  };
  return (
    <Card className="space-y-3">
      <h3 className="font-bold">📦 {t('shop.partsOrder')}</h3>
      {d.parts.length > 0 && (
        <ul className="divide-y divide-slate-100 text-sm dark:divide-slate-800">
          {d.parts.map((p) => (
            <li key={p.id} className="flex flex-wrap items-center gap-2 py-2">
              <span className="min-w-0 flex-1 truncate">{Number(p.qty)} × {p.description}{p.supplier ? <span className={`text-xs ${ui.muted}`}> · {p.supplier.name}</span> : null}</span>
              <span className="rounded-full bg-slate-100 px-2 py-0.5 text-[11px] font-bold dark:bg-slate-800">{t(`shop.ps.${p.status}` as DictKey)}</span>
              {open && p.status !== 'received' && <>
                {perms.parts_order && p.supplier?.phone && p.status === 'requested' && (
                  <button type="button" onClick={() => askSupplier(t, p, p.supplier!.phone, vehicle)} aria-label={t('shop.waSend')} className={`${ui.btnGhost} !px-2 !py-1 text-xs`}>💬</button>
                )}
                {perms.parts_order && p.status === 'requested' && (
                  <button type="button" disabled={busy} onClick={() => call('wo_part_request_set', { p_request: p.id, p_status: 'ordered' })} className={`${ui.btnGhost} !px-2 !py-1 text-xs`}>{t('shop.pa.ordered')}</button>
                )}
                {perms.parts_receive && receiving !== p.id && (
                  <button type="button" onClick={() => setReceiving(p.id)} className={`${ui.btnPrimary} !px-2 !py-1 text-xs`}>📥 {t('shop.pa.received')}</button>
                )}
                {perms.parts_order && (
                  <button type="button" disabled={busy} onClick={() => call('wo_part_request_set', { p_request: p.id, p_status: 'cancelled' })} aria-label={t('shop.removeLine')} className={`text-xs ${ui.muted} hover:text-red-600 cursor-pointer`}><IconClose /></button>
                )}
              </>}
              {receiving === p.id && (
                <ReceiveForm part={p} goods={goods} busy={busy} onCancel={() => setReceiving(null)}
                  onReceive={async (args) => { if (await call('wo_part_receive', { p_request: p.id, ...args }, t('shop.pr.received'))) setReceiving(null); }} />
              )}
            </li>
          ))}
        </ul>
      )}
      {open && perms.parts_order && (
        <div className="grid gap-2 sm:grid-cols-[1fr_4rem_auto_auto]">
          {/* Del catálogo (entra al inventario al llegar) o descrito a mano */}
          <select value={product} onChange={(e) => setProduct(e.target.value)} aria-label={t('shop.pr.product')} className={`${ui.input} sm:col-span-4`}>
            <option value="">{t('shop.pr.notInCatalog')}</option>
            {goods.map((g) => <option key={g.id} value={g.id}>{g.name}</option>)}
          </select>
          {!product && <input value={desc} onChange={(e) => setDesc(e.target.value)} maxLength={200} placeholder={t('shop.partDesc')} className={ui.input} />}
          <input inputMode="decimal" value={qty} onChange={(e) => setQty(e.target.value)} aria-label={t('shop.qty')} className={ui.input} />
          <select value={sup} onChange={(e) => setSup(e.target.value)} className={ui.input}>
            <option value="">{t('shop.noSupplier')}</option>
            {suppliers.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
          </select>
          <button type="button" disabled={busy || !name} onClick={add} className={ui.btnPrimary}>{t('shop.partsAsk')}</button>
        </div>
      )}
    </Card>
  );
}

/** Pestaña Repuestos: lo que falta llegar de todas las órdenes abiertas; el almacén lo recibe desde aquí */
export function PartsPending({ branchId, perms, flash }: { branchId: string; perms: Perms; flash: (ok: boolean, text: string) => void }) {
  const { t } = useT();
  const [list, setList] = useState<Pending[] | null>(null);
  const [receiving, setReceiving] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const goods = useGoods(branchId, perms.parts_receive);
  const load = useCallback(async () => {
    try { setList(await rpc<Pending[]>('wo_parts_pending', { p_branch: branchId })); }
    catch (e) { flash(false, woError((e as Error).message, t)); }
  }, [branchId, flash, t]);
  useLoadOnOpen(load);
  const receive = async (id: string, args: Record<string, unknown>) => {
    setBusy(true);
    try { await rpc('wo_part_receive', { p_request: id, ...args }); setReceiving(null); flash(true, t('shop.pr.received')); await load(); }
    catch (e) { flash(false, woError((e as Error).message, t)); } finally { setBusy(false); }
  };
  if (list === null) return <Loading />;
  if (list.length === 0) return <Card><p className={`text-sm ${ui.muted}`}>{t('shop.pr.empty')}</p></Card>;
  return (
    <ul className="space-y-2">
      {list.map((p) => (
        <li key={p.id}>
          <Card className="space-y-2 !p-4">
            <div className="flex items-start justify-between gap-2">
              <div className="min-w-0">
                <p className="truncate font-bold">{Number(p.qty)} × {p.description}</p>
                <p className={`truncate text-xs ${ui.muted}`}>{t('rc.no')} {p.no}{p.asset ? ` · ${p.asset}` : ''}{p.supplier ? ` · ${p.supplier.name}` : ''}</p>
              </div>
              <span className="shrink-0 rounded-full bg-slate-100 px-2 py-0.5 text-[11px] font-bold dark:bg-slate-800">{t(`shop.ps.${p.status}` as DictKey)}</span>
            </div>
            {perms.parts_receive && (receiving === p.id
              ? <ReceiveForm part={p} goods={goods} busy={busy} onCancel={() => setReceiving(null)} onReceive={(args) => receive(p.id, args)} />
              : <button type="button" onClick={() => setReceiving(p.id)} className={`${ui.btnPrimary} !py-1.5 text-xs`}>📥 {t('shop.pa.received')}</button>)}
          </Card>
        </li>
      ))}
    </ul>
  );
}
