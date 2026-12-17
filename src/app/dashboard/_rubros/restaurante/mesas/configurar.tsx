'use client';
import { useCallback, useEffect, useState } from 'react';
import { supabase, rpc } from '../../../../../lib/supabase';
import { Card } from '../../../_nucleo/interfaz/shell';
import { ui } from '../../../../site-header';
import { useT } from '../../../../i18n';
import { TableQrCard } from '../table-qr';
import { useOrgServices } from '../../../_nucleo/organizacion/org-services';
import { DeliverySetup } from '../../delivery/delivery';
import { modoEntrega } from '../../delivery/modo-entrega';
import { Table } from './comun';
import { useLoadOnOpen } from '../../../../../lib/hooks';

/* ---------- Configuración: mesas; el administrador además ve qué productos van a cocina, delivery y QR ---------- */
export function SetupPanel({ branchId, tables, onChanged, flash, full = true }: {
  branchId: string; tables: Table[]; onChanged: () => Promise<void>; flash: (ok: boolean, text: string) => void;
  /** false: solo las mesas (permiso "Configurar mesas" de un rol) */
  full?: boolean;
}) {
  const { t } = useT();
  const svc = useOrgServices();
  const [name, setName] = useState('');
  const [seats, setSeats] = useState('4');
  const [area, setArea] = useState('');
  const [products, setProducts] = useState<{ id: string; name: string; station: string | null }[]>([]);
  const [companyId, setCompanyId] = useState('');

  useEffect(() => {
    supabase.from('branches').select('company_id').eq('id', branchId).single()
      .then(({ data }) => setCompanyId(data?.company_id ?? ''));
  }, [branchId]);
  const loadProducts = useCallback(async () => {
    if (!companyId || !full) return;
    try { setProducts(await rpc('kitchen_products', { p_company: companyId }) ?? []); } catch { /* */ }
  }, [companyId, full]);
  useLoadOnOpen(loadProducts);

  const addTable = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!name.trim()) return;
    try {
      await rpc('save_table', { p_id: null, p_branch: branchId, p_name: name, p_seats: parseInt(seats, 10) || 4, p_area: area || null, p_active: true });
      setName('');
      await onChanged();
    } catch { flash(false, t('err.generic')); }
  };
  const toggleTable = async (tb: Table) => {
    try {
      await rpc('save_table', { p_id: tb.id, p_branch: branchId, p_name: tb.name, p_seats: tb.seats, p_area: tb.area, p_active: !tb.active });
      await onChanged();
    } catch { flash(false, t('err.generic')); }
  };
  // Directo (sin preparación) → Cocina → Bar → Directo
  const toggleKitchen = async (p: { id: string; station: string | null }) => {
    try {
      await rpc('set_product_station', { p_product: p.id, p_station: p.station === 'cocina' ? 'bar' : p.station === 'bar' ? null : 'cocina' });
      await loadProducts();
    } catch { flash(false, t('err.generic')); }
  };

  return (
    <div className="grid gap-4 desk:grid-cols-2">
      <Card className="space-y-3">
        <h2 className="font-bold">🪑 {t('rest.tables')}</h2>
        <form onSubmit={addTable} className="grid grid-cols-3 gap-2">
          <input required value={name} onChange={(e) => setName(e.target.value)} placeholder={t('rest.tableName')} className={`${ui.input} col-span-3 sm:col-span-1`} />
          <input inputMode="numeric" value={seats} onChange={(e) => setSeats(e.target.value)} placeholder={t('rest.seats')} className={ui.input} />
          <input value={area} onChange={(e) => setArea(e.target.value)} placeholder={t('rest.area')} className={ui.input} />
          <button type="submit" className={`${ui.btnPrimary} col-span-3`}>+ {t('rest.addTable')}</button>
        </form>
        <ul className="max-h-64 divide-y divide-slate-200 overflow-y-auto dark:divide-slate-800">
          {tables.map((tb) => (
            <li key={tb.id} className={`flex items-center gap-2 py-2 text-sm ${tb.active ? '' : 'opacity-50'}`}>
              <span className="flex-1 font-semibold">{tb.name} <span className={`font-normal ${ui.muted}`}>· 👤 {tb.seats}{tb.area ? ` · ${tb.area}` : ''}</span></span>
              <button type="button" disabled={!!tb.order_id} onClick={() => toggleTable(tb)} className={`${ui.btnGhost} !px-3 !py-1 text-xs`}>
                {tb.active ? t('prod.hide') : t('prod.show')}
              </button>
            </li>
          ))}
        </ul>
      </Card>
      {full && <Card className="space-y-3">
        <h2 className="font-bold">🔥 {t('rest.kitchenProducts')}</h2>
        <p className={`text-xs ${ui.muted}`}>{t('rest.kitchenHint')}</p>
        <ul className="max-h-72 divide-y divide-slate-200 overflow-y-auto dark:divide-slate-800">
          {products.map((p) => (
            <li key={p.id} className="flex items-center gap-2 py-2 text-sm">
              <span className="flex-1 truncate">{p.name}</span>
              <button type="button" onClick={() => toggleKitchen(p)}
                className={`shrink-0 rounded-full px-3 py-1 text-xs font-bold cursor-pointer ${p.station === 'bar' ? 'bg-blue-600 text-white' : p.station ? 'bg-amber-500 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
                {p.station === 'bar' ? `🍹 ${t('rest.goesToBar')}` : p.station ? `🔥 ${t('rest.goesToKitchen')}` : t('rest.direct')}
              </button>
            </li>
          ))}
          {products.length === 0 && <li className={`py-2 text-sm ${ui.muted}`}>{t('prod.empty')}</li>}
        </ul>
      </Card>}
      {/* Delivery: solo si el administrador lo encendió en Permisos → Servicios */}
      {full && svc?.delivery && modoEntrega(svc).reparto && <DeliverySetup branchId={branchId} flash={flash} />}
      {full && svc?.qr_menu && <TableQrCard branchId={branchId} flash={flash} />}
    </div>
  );
}

/* ---------- Pantalla de cocina ---------- */
