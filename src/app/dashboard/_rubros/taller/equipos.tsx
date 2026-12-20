'use client';
// Servicio técnico: inventario de los equipos que se venden (celulares), cada uno con su IMEI o serie.
// Quien tiene el permiso marca qué productos se controlan por IMEI y su garantía de venta, e ingresa los equipos que llegan.
// Al vender, el punto de venta pide elegir el equipo; aquí se ve cuáles quedan, a quién se vendió cada uno y hasta cuándo
// tiene garantía, y se compran equipos usados (usados.tsx). Todas las reglas las aplica la base
// (units_product_setup, units_receive, units_list, used_purchase).
import { useCallback, useEffect, useMemo, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { dayLabel, parseOptionalAmount } from '../../_nucleo/datos/format';
import { useLoadOnOpen } from '../../_nucleo/datos/sync';
import { Loading } from '../../_nucleo/interfaz/fit';
import { receiptNo } from '../../_nucleo/ventas/receipt';
import { customerFileUrl } from '../../_nucleo/clientes/archivos';
import { UsedPurchase } from './usados';
import { CONDITIONS, conditionKey, type Condition } from '../../_nucleo/ventas/equipos';
import { woError, type Perms, type TestResult } from './tipos';

type UnitProduct = { id: string; name: string; price: number; serialized: boolean; warranty_days: number; stock: number };
type UnitRow = {
  id: string; identifier: string; identifier2: string | null; condition: Condition; color: string | null; abandoned: boolean; status: 'in_stock' | 'sold'; product: string; received_at: string; cost: number | null;
  sale: { at: string; until: string | null; active: boolean; customer: string | null; receipt_no: number | null } | null;
  /** Comprado usado: vendedor, carnet, ATT (resultado, quién y cuándo) y fotos del carnet (solo con permiso de compra) */
  used: {
    at: string; seller: string; doc: string; att: 'clear' | 'reported' | null; att_at: string | null; att_by: string | null;
    tests: Record<string, TestResult>; notes: string | null; doc_front: string | null; doc_back: string | null; seller_photo: string | null;
  } | null;
};
type Data = { products: UnitProduct[]; units: UnitRow[] };

export function WorkshopUnits({ branchId, perms, fmt, flash }: {
  branchId: string; perms: Perms; fmt: (n: number) => string; flash: (ok: boolean, text: string) => void;
}) {
  const { t, lang } = useT();
  const [data, setData] = useState<Data | null>(null);
  const [q, setQ] = useState('');
  const [query, setQuery] = useState(''); // lo buscado, un momento después de dejar de escribir
  const [mode, setMode] = useState<'receive' | 'setup' | 'used' | null>(null);
  const [busy, setBusy] = useState(false);
  // Ingresar equipos
  const [rcv, setRcv] = useState<{ product: string; imeis: string; cost: string; condition: Condition; color: string }>({ product: '', imeis: '', cost: '', condition: 'new', color: '' });
  // Producto con IMEI y su garantía
  const [cfg, setCfg] = useState({ product: '', serialized: true, days: '' });

  const load = useCallback(async () => {
    try { setData(await rpc<Data>('units_list', { p_branch: branchId, p_search: query || null })); }
    catch (e) { flash(false, woError((e as Error).message, t)); }
  }, [branchId, query, flash, t]);
  useLoadOnOpen(load);
  // Búsqueda mientras se escribe
  useEffect(() => { const id = setTimeout(() => setQuery(q.trim()), 300); return () => clearTimeout(id); }, [q]);

  const serial = useMemo(() => (data?.products ?? []).filter((p) => p.serialized), [data]);
  // Un equipo por línea: "IMEI" o "IMEI / IMEI2" (celulares con dos chips)
  const lines = rcv.imeis.split(/[\n,;]+/).map((x) => x.trim()).filter(Boolean);

  const receive = async (e: React.FormEvent) => {
    e.preventDefault();
    const cost = parseOptionalAmount(rcv.cost);
    if (Number.isNaN(cost) || (cost !== null && cost < 0)) return flash(false, t('cash.invalidAmount'));
    setBusy(true);
    try {
      const n = await rpc<number>('units_receive', { p_branch: branchId, p_product: rcv.product, p_identifiers: lines, p_cost: cost,
        p_condition: rcv.condition, p_color: rcv.color.trim() || null });
      flash(true, t('units.received', { n })); setRcv({ ...rcv, imeis: '' }); setMode(null); await load();
    } catch (err) { flash(false, woError((err as Error).message, t)); } finally { setBusy(false); }
  };
  const pickCfg = (id: string) => {
    const p = data?.products.find((x) => x.id === id);
    // Producto nuevo en IMEI: la casilla viene marcada; uno que ya es equipo con IMEI muestra su garantía actual
    setCfg({ product: id, serialized: true, days: p ? String(p.warranty_days) : '' });
  };
  const setup = async (e: React.FormEvent) => {
    e.preventDefault();
    const days = cfg.days.trim() === '' ? 0 : Number(cfg.days);
    if (!Number.isInteger(days)) return flash(false, t('units.e.warranty'));
    setBusy(true);
    try {
      await rpc('units_product_setup', { p_branch: branchId, p_product: cfg.product, p_serialized: cfg.serialized, p_warranty_days: days });
      flash(true, t('units.saved')); setMode(null); await load();
    } catch (err) { flash(false, woError((err as Error).message, t)); } finally { setBusy(false); }
  };

  // Foto del carnet del vendedor: enlace temporal, se abre aparte
  const viewDoc = async (path: string) => {
    const url = await customerFileUrl(path);
    if (url) window.open(url, '_blank', 'noopener'); else flash(false, t('err.generic'));
  };
  const actions = [perms.units_receive, perms.used_buy, perms.units_setup].filter(Boolean).length;

  if (data === null) return <Loading />;
  return (
    <div className="space-y-4">
      {actions > 0 && (
        <div className={`grid gap-2 ${actions === 3 ? 'grid-cols-3' : actions === 2 ? 'grid-cols-2' : 'grid-cols-1'}`}>
          {perms.units_receive && (
            <button type="button" onClick={() => setMode(mode === 'receive' ? null : 'receive')} className={`${mode === 'receive' ? ui.btnGhost : ui.btnPrimary} !px-2 text-sm`}>
              + {t('units.receive')}
            </button>
          )}
          {perms.used_buy && (
            <button type="button" onClick={() => setMode(mode === 'used' ? null : 'used')} className={`${ui.btnGhost} !px-2 text-sm`}>♻️ {t('units.buyUsed')}</button>
          )}
          {perms.units_setup && (
            <button type="button" onClick={() => setMode(mode === 'setup' ? null : 'setup')} className={`${ui.btnGhost} !px-2 text-sm`}>📱 {t('units.setup')}</button>
          )}
        </div>
      )}

      {mode === 'used' && (
        <UsedPurchase branchId={branchId} products={serial} fmt={fmt} flash={flash}
          onCancel={() => setMode(null)} onDone={() => { setMode(null); void load(); }} />
      )}

      {mode === 'receive' && (
        <Card>
          <form onSubmit={receive} className="grid gap-2 sm:grid-cols-2">
            <select required value={rcv.product} onChange={(e) => setRcv({ ...rcv, product: e.target.value })} aria-label={t('units.pickProduct')} className={`${ui.input} sm:col-span-2`}>
              <option value="">{t('units.pickProduct')}</option>
              {serial.map((p) => <option key={p.id} value={p.id}>{p.name} · {fmt(p.price)}</option>)}
            </select>
            {serial.length === 0 && <p className={`text-xs ${ui.muted} sm:col-span-2`}>{t('units.noSerial')}</p>}
            <textarea required rows={4} value={rcv.imeis} onChange={(e) => setRcv({ ...rcv, imeis: e.target.value })} inputMode="numeric"
              placeholder={t('units.imeis')} aria-label={t('units.imeis')} className={`${ui.input} font-mono sm:col-span-2`} />
            <select value={rcv.condition} onChange={(e) => setRcv({ ...rcv, condition: e.target.value as Condition })} aria-label={t('unit.condition')} className={ui.input}>
              {CONDITIONS.map((c) => <option key={c} value={c}>{t(conditionKey(c))}</option>)}
            </select>
            <input value={rcv.color} onChange={(e) => setRcv({ ...rcv, color: e.target.value })} maxLength={40} placeholder={t('unit.color')} aria-label={t('unit.color')} className={ui.input} />
            <input inputMode="decimal" value={rcv.cost} onChange={(e) => setRcv({ ...rcv, cost: e.target.value })} placeholder={t('units.cost')} aria-label={t('units.cost')} className={ui.input} />
            <p className={`self-center text-xs ${ui.muted}`}>{t('units.countN', { n: lines.length })}</p>
            <div className="grid grid-cols-2 gap-2 pt-1 sm:col-span-2">
              <button type="button" onClick={() => setMode(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
              <button type="submit" disabled={busy || !rcv.product || lines.length === 0} className={ui.btnPrimary}>{busy ? t('common.wait') : t('units.receive')}</button>
            </div>
          </form>
        </Card>
      )}

      {mode === 'setup' && (
        <Card>
          <form onSubmit={setup} className="grid gap-2 sm:grid-cols-2">
            <select required value={cfg.product} onChange={(e) => pickCfg(e.target.value)} aria-label={t('units.pickProduct')} className={`${ui.input} sm:col-span-2`}>
              <option value="">{t('units.pickProduct')}</option>
              {data.products.map((p) => <option key={p.id} value={p.id}>{p.serialized ? '📱 ' : ''}{p.name}</option>)}
            </select>
            <label className="flex items-center gap-2 text-sm font-semibold cursor-pointer">
              <input type="checkbox" checked={cfg.serialized} onChange={(e) => setCfg({ ...cfg, serialized: e.target.checked })} className="h-4 w-4 accent-blue-600" />
              {t('units.serialOn')}
            </label>
            <input inputMode="numeric" value={cfg.days} onChange={(e) => setCfg({ ...cfg, days: e.target.value.replace(/\D/g, '') })} maxLength={4}
              placeholder={t('units.warrantyDays')} aria-label={t('units.warrantyDays')} className={ui.input} />
            <p className={`text-xs ${ui.muted} sm:col-span-2`}>{t('units.setupHint')}</p>
            <div className="grid grid-cols-2 gap-2 pt-1 sm:col-span-2">
              <button type="button" onClick={() => setMode(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
              <button type="submit" disabled={busy || !cfg.product} className={ui.btnPrimary}>{busy ? t('common.wait') : t('prod.save')}</button>
            </div>
          </form>
        </Card>
      )}

      {/* Productos con IMEI: cuántos quedan y su garantía de venta */}
      {serial.length > 0 && (
        <div className="flex flex-wrap gap-1.5">
          {serial.map((p) => (
            <span key={p.id} className="rounded-full border border-slate-300 px-3 py-1 text-xs font-semibold dark:border-slate-700">
              📱 {p.name} · <span className="text-blue-700 dark:text-blue-300">{t('units.stockN', { n: Number(p.stock) })}</span> · {p.warranty_days ? t('units.warrantyN', { n: p.warranty_days }) : t('units.noWarranty')}
            </span>
          ))}
        </div>
      )}

      <input type="search" value={q} onChange={(e) => setQ(e.target.value)} placeholder={t('units.search')} aria-label={t('units.search')} className={`${ui.input} w-full`} />

      {data.units.length === 0 ? <Card><p className={`text-sm ${ui.muted}`}>{t('units.empty')}</p></Card> : (
        <ul className="space-y-2">
          {data.units.map((u) => (
            <li key={u.id}>
              <Card className="space-y-1 !p-4">
                <div className="flex items-baseline justify-between gap-2">
                  <div className="min-w-0">
                    <p className="truncate font-mono font-bold text-blue-700 dark:text-blue-300">{u.identifier}</p>
                    {u.identifier2 && <p className="truncate font-mono text-xs font-semibold text-blue-700/80 dark:text-blue-300/80">{u.identifier2}</p>}
                  </div>
                  <span className={`shrink-0 rounded-full px-2 py-0.5 text-[11px] font-bold ${u.status === 'in_stock'
                    ? 'bg-emerald-50 text-emerald-700 dark:bg-emerald-500/10 dark:text-emerald-300'
                    : 'bg-slate-100 text-slate-600 dark:bg-slate-800 dark:text-slate-300'}`}>
                    {u.status === 'in_stock' ? t('units.inStock') : t('units.sold')}
                  </span>
                </div>
                <p className="text-sm font-semibold">{u.product}</p>
                <p className="text-xs">{[t(conditionKey(u.condition)), u.color, u.abandoned && `📦 ${t('aband.fromWo')}`].filter(Boolean).join(' · ')}</p>
                <p className={`text-xs ${ui.muted}`}>
                  {[`📥 ${new Date(u.received_at).toLocaleDateString(lang)}`, u.cost != null && fmt(u.cost)].filter(Boolean).join(' · ')}
                </p>
                {u.used && (
                  <div className="space-y-0.5 text-xs">
                    <p>♻️ {t('used.info', { seller: u.used.seller, doc: u.used.doc, date: new Date(u.used.at).toLocaleDateString(lang) })}</p>
                    {u.used.att && (
                      <p className={u.used.att === 'clear' ? 'text-emerald-700 dark:text-emerald-300' : 'text-red-600 dark:text-red-400'}>
                        🔎 {t('used.attInfo', {
                          result: t(u.used.att === 'clear' ? 'used.attClear' : 'used.attReported'),
                          by: u.used.att_by ?? '—', date: u.used.att_at ? new Date(u.used.att_at).toLocaleString(lang) : '—',
                        })}
                      </p>
                    )}
                    {/* Prueba de funciones al comprarlo: lo que falló */}
                    {Object.values(u.used.tests).some((v) => v === 'fail') && (
                      <p className={ui.muted}>❌ {Object.entries(u.used.tests).filter(([, v]) => v === 'fail').map(([k]) => t(`shop.ts.${k}` as DictKey)).join(', ')}</p>
                    )}
                    {u.used.notes && <p className={ui.muted}>{u.used.notes}</p>}
                    {(u.used.doc_front || u.used.doc_back || u.used.seller_photo) && (
                      <div className="flex flex-wrap gap-2 pt-1">
                        {u.used.seller_photo && <button type="button" onClick={() => viewDoc(u.used!.seller_photo!)} className={`${ui.btnGhost} !px-2.5 !py-1 text-xs`}>🧑 {t('used.viewSeller')}</button>}
                        {u.used.doc_front && <button type="button" onClick={() => viewDoc(u.used!.doc_front!)} className={`${ui.btnGhost} !px-2.5 !py-1 text-xs`}>🪪 {t('used.viewDoc')}</button>}
                        {u.used.doc_back && <button type="button" onClick={() => viewDoc(u.used!.doc_back!)} className={`${ui.btnGhost} !px-2.5 !py-1 text-xs`}>🪪 {t('used.viewDocBack')}</button>}
                      </div>
                    )}
                  </div>
                )}
                {u.sale && (
                  <p className="text-xs">
                    {[u.sale.receipt_no && `🧾 ${receiptNo('V', u.sale.receipt_no, '')}`, new Date(u.sale.at).toLocaleDateString(lang), u.sale.customer].filter(Boolean).join(' · ')}
                    {' · '}
                    <span className={`font-semibold ${u.sale.active ? 'text-emerald-700 dark:text-emerald-300' : ui.muted}`}>
                      🛡️ {!u.sale.until ? t('units.noWarranty')
                        : u.sale.active ? t('units.warrantyUntil', { date: dayLabel(u.sale.until, lang) })
                          : t('units.warrantyOver', { date: dayLabel(u.sale.until, lang) })}
                    </span>
                  </p>
                )}
              </Card>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
