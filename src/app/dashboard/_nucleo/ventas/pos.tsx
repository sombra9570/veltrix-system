'use client';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../interfaz/shell';
import { ui } from '../../../site-header';
import { useSync } from '../datos/sync';
import { useLive } from '../datos/live';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { money, shortTime } from '../datos/format';
import { useOrgCredit } from '../organizacion/org-credit';
import { ModsPicker, modsError, pickedKey, type Mod, type Picked } from '../../_rubros/restaurante/mods';
import { useVeltrixAuth } from '../../../auth-system';
import {
  cacheBranches, cacheCatalog, isNetworkError, loadPending, loadRejected, readBranches, readCatalog,
  savePending, saveRejected, type PendingSale, type RejectedSale,
} from '../datos/offline-sales';
import { IconClose } from '../../../icons';
import { Loading } from '../interfaz/fit';
import { useManyBranches } from '../organizacion/many-branches';
import { useNotice } from '../datos/notice';
import { useFoodOnly, useRestaurant } from '../../_rubros/restaurante/supplies';
import { storeThumbUrl } from '../datos/image';
import { QrPayBox, attachPaymentProof, useShiftQr } from './sale-files';
import { useOrgServices } from '../organizacion/org-services';
import { PosTabs } from './pos-tabs';
import { ReceiptButtons } from './receipt-buttons';
import { markSentHere } from '../../_rubros/restaurante/service-alerts';

type Branch = { id: string; name: string; company: string; currency: string };
type Product = { id: string; sku: string; name: string; price: number; type: string; unit: string; stock: number | null; mods?: Mod[]; station?: string | null; category?: string | null; photo?: string | null };
type PosCat = { id: string; name: string };
type Line = { product: Product; qty: number; opts?: Picked | null };
/** Renglón del carrito: mismo producto con las mismas opciones */
const lkey = (l: Line) => `${l.product.id}|${pickedKey(l.opts)}`;
const lprice = (l: Line) => Number(l.product.price) + Number(l.opts?.delta ?? 0);
type Cust = { id: string; name: string; tax_id: string | null; credit_status: string; balance: number; credit_limit: number };
const FREQS = [
  { days: 1, label: 'pos.daily' },
  { days: 7, label: 'pos.weekly' },
  { days: 15, label: 'pos.biweekly' },
  { days: 30, label: 'pos.monthly' },
] as const;
const addDays = (d: number) => {
  const x = new Date(); x.setDate(x.getDate() + d);
  return `${x.getFullYear()}-${String(x.getMonth() + 1).padStart(2, '0')}-${String(x.getDate()).padStart(2, '0')}`;
};

const okBox = 'border-emerald-300 bg-emerald-50 text-emerald-700 dark:border-emerald-500/30 dark:bg-emerald-500/10 dark:text-emerald-300';
const errBox = 'border-red-300 bg-red-50 text-red-700 dark:border-red-500/30 dark:bg-red-500/10 dark:text-red-400';

function posError(msg: string, t: (k: DictKey, v?: Record<string, string | number>) => string) {
  const over = msg.match(/DISCOUNT_OVER_LIMIT:([\d.]+)/);
  if (over) return t('pos.discountOver', { n: Number(over[1]) });
  const opt = modsError(msg, t);
  if (opt) return opt;
  if (/CARD_OFF/.test(msg)) return t('cash.cardOff');
  if (/CREDIT_OFF/.test(msg)) return t('err.creditOff');
  if (/SERVICE_OFF/.test(msg)) return t('err.serviceOff');
  if (/PERM_DENIED/.test(msg)) return t('err.permDenied');
  if (/Stock insuficiente/i.test(msg)) return t('pos.noStock');
  if (/suspendida/i.test(msg)) return t('err.suspended');
  return t('err.generic');
}

/** Punto de venta: lo usan el vendedor y también el dueño o supervisor. */
export function PosScreen() {
  const { t, lang } = useT();
  const [branches, setBranches] = useState<Branch[] | null>(null);
  const [branchId, setBranchId] = useState('');
  const [catalog, setCatalog] = useState<Product[]>([]);
  const [disc, setDisc] = useState('');
  const [query, setQuery] = useState('');
  // Restaurante: para mesa o para llevar (la cocina sirve o empaca)
  const restaurant = useRestaurant() === true;
  const [serve, setServe] = useState<'counter' | 'takeaway'>('counter');
  // Para mesa: número de mesa (opcional); sin mesa, el pedido lleva su N.º de ticket
  const [posTables, setPosTables] = useState<{ id: string; name: string }[]>([]);
  const [serveTable, setServeTable] = useState('');
  // Categorías de Productos: agrupan los cuadros para vender más rápido
  const [posCats, setPosCats] = useState<PosCat[]>([]);
  const [catSel, setCatSel] = useState(''); // '' = todas · 'none' = sin categoría
  const [cart, setCart] = useState<Line[]>([]);
  const [notes, setNotes] = useState('');
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useNotice();
  const [sheet, setSheet] = useState(false);   // pedido abierto en celular
  // Ventas sin internet
  const { session } = useVeltrixAuth();
  const userId = session?.userId ?? '';
  const [online, setOnline] = useState(true);
  const [pending, setPending] = useState<PendingSale[]>([]);
  const [rejected, setRejected] = useState<RejectedSale[]>([]);
  const flushing = useRef(false);
  // Venta a crédito
  const [mode, setMode] = useState<'cash' | 'credit'>('cash');
  const [canCredit, setCanCredit] = useState(true);   // permiso que da el dueño
  const manyBranches = useManyBranches(); // con una sola sucursal no se nombra
  const usesCredit = useOrgCredit();                  // el negocio vende a crédito (registro / Permisos)
  const creditOk = canCredit && usesCredit === true;
  useEffect(() => { if (!creditOk) setMode('cash'); }, [creditOk]);
  // El administrador con su caja abierta puede cobrar él mismo la venta (si no, va a "Por cobrar" como siempre)
  const [myShift, setMyShift] = useState<string | null>(null);
  const shiftQr = useShiftQr(myShift ?? '');
  const svcPay = useOrgServices();
  // Formas de cobro: en restaurante Efectivo, QR y Tarjeta (solo si el negocio la habilitó); los demás rubros siguen igual
  const payMethods: ('cash' | 'qr_transfer' | 'card')[] = restaurant ? (['cash', 'qr_transfer', 'card'] as const).filter((m) => m !== 'card' || !!svcPay?.card) : ['cash', 'card'];
  const [payNow, setPayNow] = useState<'cash' | 'qr_transfer' | 'card'>('cash');
  const [proof, setProof] = useState<File | null>(null);
  const [custQuery, setCustQuery] = useState('');
  const [custs, setCusts] = useState<Cust[]>([]);
  const [customer, setCustomer] = useState<Cust | null>(null);
  const [count, setCount] = useState('4');
  const [every, setEvery] = useState(7);
  const [firstDue, setFirstDue] = useState(addDays(7));

  useEffect(() => {
    rpc<Branch[]>('seller_branches')
      .then((b) => { setBranches(b ?? []); if (b?.length) setBranchId(b[0].id); if (b?.length && userId) cacheBranches(userId, b); })
      .catch(() => {
        // Sin señal: se usan las sucursales de la última vez
        const b = userId ? readBranches<Branch>(userId) : [];
        setBranches(b); if (b.length) setBranchId(b[0].id);
      });
  }, [userId]);

  const branch = branches?.find((b) => b.id === branchId);
  const currency = branch?.currency ?? 'USD';
  const fmt = (n: number) => money(Number(n), currency, lang);

  const load = useCallback(async () => {
    if (!branchId) return;
    try {
      const c = await rpc<Product[]>('pos_catalog', { p_branch: branchId });
      rpc<PosCat[]>('pos_categories', { p_branch: branchId }).then((x) => setPosCats(x ?? [])).catch(() => setPosCats([]));
      if (restaurant) rpc<{ id: string; name: string }[]>('pos_tables', { p_branch: branchId }).then((x) => setPosTables(x ?? [])).catch(() => setPosTables([]));
      // El stock mostrado descuenta lo vendido sin internet que todavía no llegó al servidor
      const waiting = userId ? loadPending(userId).filter((q) => q.branchId === branchId) : [];
      const shown = (c ?? []).map((p) => {
        // Plato marcado agotado por la cocina: no se puede vender hasta que lo vuelvan a activar
        if ((p as Product & { sold_out?: boolean }).sold_out) return { ...p, stock: 0 };
        const used = waiting.reduce((n, q) => n + (q.items.find((i) => i.product_id === p.id)?.qty ?? 0), 0);
        return used && p.stock !== null ? { ...p, stock: Number(p.stock) - used } : p;
      });
      setCatalog(shown);
      cacheCatalog(branchId, shown);
    } catch {
      // Sin conexión: se vende con el catálogo de la última vez
      setCatalog((cur) => (cur.length ? cur : readCatalog<Product>(branchId)));
    }
  }, [branchId, userId, restaurant]);

  // Permisos del usuario en esta sucursal (el dueño puede quitar la venta a crédito)
  useEffect(() => {
    if (!branchId) return;
    rpc<Record<string, boolean>>('my_permissions', { p_branch: branchId })
      .then((p) => { const ok = p?.['sales.credit'] !== false; setCanCredit(ok); if (!ok) setMode('cash'); })
      .catch(() => {});
  }, [branchId]);

  // Caja propia: si tiene un turno abierto cobra aquí mismo; si no, puede abrirlo aquí sin ir a "Mi caja"
  const [registers, setRegisters] = useState<{ id: string; name: string; busy: boolean }[]>([]);
  const loadShift = useCallback(() => {
    rpc<{ shift: { id: string } | null; registers?: { id: string; name: string; busy: boolean }[] }>('cashier_home')
      .then((h) => { setMyShift(h?.shift?.id ?? null); setRegisters(h?.registers ?? []); })
      .catch(() => { setMyShift(null); setRegisters([]); });
  }, []);
  useEffect(() => { loadShift(); }, [loadShift, branchId]);
  const [openReg, setOpenReg] = useState('');
  const [openCash, setOpenCash] = useState('');
  const openShiftHere = async () => {
    const reg = openReg || registers.find((x) => !x.busy)?.id;
    const amount = parseFloat((openCash || '0').replace(',', '.'));
    if (!reg || Number.isNaN(amount) || amount < 0) return flash(false, t('cash.invalidAmount'));
    setBusy(true);
    try { await rpc('open_shift', { p_register: reg, p_opening_cash: amount }); setOpenCash(''); loadShift(); flash(true, t('pos.shiftOpened')); }
    catch (e) { flash(false, posError((e as Error).message, t)); }
    finally { setBusy(false); }
  };
  // Último cobro hecho aquí: comprobante para imprimir o enviar
  const [lastPaid, setLastPaid] = useState<{ id: string; total: number } | null>(null);
  const [received, setReceived] = useState('');

  useEffect(() => {
    load();
  }, [load]);
  useSync(load);

  // Ventas sin internet: lo guardado aparece al instante y se envía solo al volver la señal
  useEffect(() => {
    if (!userId) return;
    setPending(loadPending(userId));
    setRejected(loadRejected(userId));
    setOnline(navigator.onLine);
    const on = () => setOnline(true);
    const off = () => setOnline(false);
    window.addEventListener('online', on);
    window.addEventListener('offline', off);
    return () => { window.removeEventListener('online', on); window.removeEventListener('offline', off); };
  }, [userId]);

  const flushQueue = useCallback(async () => {
    if (flushing.current || !userId) return;
    flushing.current = true;
    let sent = 0;
    try {
      let list = loadPending(userId);
      while (list.length) {
        const s = list[0];
        try {
          await rpc('create_sale_idem', { p_branch: s.branchId, p_items: s.items, p_notes: s.notes, p_discount: s.discount, p_uuid: s.id, p_at: s.at, p_type: s.type ?? null, p_table: s.table ?? null });
          sent++;
        } catch (err) {
          const m = (err as Error).message;
          if (isNetworkError(m)) break;          // sin señal: se reintenta más tarde
          // Rechazo real: no se pierde, queda visible para decidir
          saveRejected(userId, [...loadRejected(userId), { ...s, reason: m }]);
          setRejected(loadRejected(userId));
        }
        list = loadPending(userId).filter((o) => o.id !== s.id);
        savePending(userId, list);
        setPending(list);
        await new Promise((r) => setTimeout(r, 150));   // de a una, sin saturar la señal
      }
    } finally { flushing.current = false; }
    if (sent > 0) { flash(true, t('pos.synced', { n: sent })); await load(); }
  }, [userId, load, t]);  // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => {
    if (!online || !userId) return;
    flushQueue();
    const id = setInterval(() => { if (loadPending(userId).length > 0) flushQueue(); }, 60_000);
    return () => clearInterval(id);
  }, [online, userId, flushQueue]);

  const enqueueSale = (sale: PendingSale) => {
    const next = [...loadPending(userId), sale];
    savePending(userId, next);
    setPending(next);
    // Descuenta el stock en pantalla para no vender de más sin señal
    setCatalog((cur) => {
      const upd = cur.map((p) => {
        const it = sale.items.find((i) => i.product_id === p.id);
        return it && p.stock !== null ? { ...p, stock: Number(p.stock) - it.qty } : p;
      });
      cacheCatalog(sale.branchId, upd);
      return upd;
    });
  };
  const retryRejected = (id: string) => {
    const r = loadRejected(userId);
    const s = r.find((x) => x.id === id);
    if (!s) return;
    saveRejected(userId, r.filter((x) => x.id !== id));
    setRejected(loadRejected(userId));
    const next = [...loadPending(userId), s];
    savePending(userId, next);
    setPending(next);
    flushQueue();
  };
  const discardRejected = (id: string) => {
    saveRejected(userId, loadRejected(userId).filter((x) => x.id !== id));
    setRejected(loadRejected(userId));
  };

  // Comida rápida: pedidos de mostrador con todo listo en cocina/bar, para llamar por su número y entregar
  const kitchenOn = catalog.some((p) => p.station);
  const [ready, setReady] = useState<{ id: string; no: number | null }[]>([]);
  const loadReady = useCallback(async () => {
    if (!branchId || !kitchenOn) { setReady([]); return; }
    try { setReady((await rpc<{ id: string; no: number | null }[]>('ready_orders', { p_branch: branchId })) ?? []); } catch { /* sin señal */ }
  }, [branchId, kitchenOn]);
  useEffect(() => { void loadReady(); }, [loadReady]);
  useLive('tables', loadReady);
  const deliver = async (id: string) => {
    setReady((r) => r.filter((x) => x.id !== id));
    try { await rpc('serve_order', { p_order: id }); } catch { void loadReady(); }
  };

  const flash = (ok: boolean, text: string) => {
    setMsg({ ok, text });
    setTimeout(() => setMsg(null), 6000);
  };

  // Busca clientes registrados para vender a crédito
  useEffect(() => {
    if (mode !== 'credit' || !branchId || customer) return;
    const id = setTimeout(() => {
      rpc<Cust[]>('customers_list', { p_branch: branchId, p_search: custQuery || null })
        .then((r) => setCusts((r ?? []).slice(0, 8)))
        .catch(() => setCusts([]));
    }, 250);
    return () => clearTimeout(id);
  }, [mode, branchId, custQuery, customer]);

  // Restaurante: venta desde caja con cuadros pequeños para tocar rápido (en mesas se usa la comanda)
  const compact = useFoodOnly() === true;
  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    if (!q) return catalog;
    return catalog.filter((p) => p.name.toLowerCase().includes(q) || p.sku.toLowerCase().includes(q));
  }, [catalog, query]);

  // Grupos de cuadros: por categoría y en su orden; al buscar o elegir una categoría, un solo grupo
  const groups = useMemo(() => {
    const known = new Set(posCats.map((c) => c.id));
    const of = (id: string) => filtered.filter((p) => (id === 'none' ? !p.category || !known.has(p.category) : p.category === id));
    if (query.trim() || posCats.length === 0) return [{ id: 'all', name: '', items: filtered }];
    if (catSel) return [{ id: catSel, name: '', items: of(catSel) }];
    return [...posCats.map((c) => ({ id: c.id, name: c.name, items: of(c.id) })), { id: 'none', name: t('pcat.others'), items: of('none') }].filter((g) => g.items.length > 0);
  }, [filtered, posCats, catSel, query, t]);
  const catCount = (id: string) => catalog.filter((p) => (id === 'none' ? !p.category || !posCats.some((c) => c.id === p.category) : p.category === id)).length;

  const inCart = (id: string) => cart.filter((l) => l.product.id === id).reduce((n, l) => n + l.qty, 0);
  // Producto con opciones (término, tamaño, extras…): primero se eligen
  const [picking, setPicking] = useState<Product | null>(null);
  const addLine = (p: Product, opts: Picked | null) => {
    if (p.stock !== null && inCart(p.id) + 1 > Number(p.stock)) return;
    const k = `${p.id}|${pickedKey(opts)}`;
    setCart((c) => (c.some((l) => lkey(l) === k) ? c.map((l) => (lkey(l) === k ? { ...l, qty: l.qty + 1 } : l)) : [...c, { product: p, qty: 1, opts }]));
  };
  const add = (p: Product) => (p.mods?.length ? setPicking(p) : addLine(p, null));
  /** id = renglón (producto|opciones) o producto (en el producto: se cambia su último renglón, o se quitan todos) */
  const change = (id: string, delta: number) => {
    setCart((c) => {
      let target = id;
      if (!id.includes('|')) {
        const mine = c.filter((l) => l.product.id === id);
        if (delta < 0 && -delta >= mine.reduce((n, l) => n + l.qty, 0)) return c.filter((l) => l.product.id !== id);
        if (!mine.length) return c;
        target = lkey(mine[mine.length - 1]);
      }
      return c
        .map((l) => {
          if (lkey(l) !== target) return l;
          const max = l.product.stock === null ? Infinity : Number(l.product.stock) - (inCart(l.product.id) - l.qty);
          return { ...l, qty: Math.min(max, l.qty + delta) };
        })
        .filter((l) => l.qty > 0);
    });
  };

  const gross = cart.reduce((s, l) => s + l.qty * lprice(l), 0);
  const pct = mode === 'cash' ? Math.min(99, Math.max(0, parseFloat(disc.replace(',', '.')) || 0)) : 0;
  const total = pct > 0 ? cart.reduce((s, l) => s + l.qty * Math.round(lprice(l) * (1 - pct / 100) * 100) / 100, 0) : gross;
  const units = cart.reduce((s, l) => s + l.qty, 0);
  const nInst = Math.max(1, Math.min(120, parseInt(count, 10) || 1));

  const send = async (collect = false) => {
    if (!cart.length || !branchId) return;
    if (mode === 'credit' && !customer) return flash(false, t('pos.pickCustomer'));
    if (mode === 'credit' && !online) return flash(false, t('pos.creditOffline'));
    setBusy(true);
    try {
      const items = cart.map((l) => ({ product_id: l.product.id, qty: l.qty, ...(l.opts?.ids.length ? { options: l.opts.ids } : {}) }));
      if (mode === 'credit' && customer) {
        const r = await rpc<{ approval: string }>('create_credit_sale', {
          p_branch: branchId, p_customer: customer.id, p_items: items,
          p_count: nInst, p_every_days: every, p_first_due: firstDue, p_notes: notes,
        });
        flash(true, r.approval === 'pending_supervisor'
          ? t('pos.creditPending', { name: customer.name })
          : t('pos.creditOk', { name: customer.name, n: nInst }));
        setCustomer(null);
        setMode('cash');
      } else {
        // Cada venta lleva su identificador: si la señal falla al confirmar y se reintenta, no se duplica
        const sale: PendingSale = {
          id: crypto.randomUUID(), branchId, items, notes, discount: pct, at: new Date().toISOString(),
          total: Math.round(total * 100) / 100, currency, lines: cart.map((l) => ({ name: l.opts?.label ? `${l.product.name} · ${l.opts.label}` : l.product.name, qty: l.qty })),
          ...(restaurant ? { type: serve, table: serve === 'counter' && serveTable ? serveTable : null } : {}),
        };
        try {
          const orderId = await rpc<string>('create_sale_idem', { p_branch: branchId, p_items: items, p_notes: notes, p_discount: pct, p_uuid: sale.id, p_at: sale.at, p_type: sale.type ?? null, p_table: sale.table ?? null });
          markSentHere(orderId);
          // Si algo va a cocina o bar, el pedido lleva su número del día
          let ticket = '';
          if (cart.some((l) => l.product.station)) {
            const no = await rpc<number | null>('order_ticket', { p_order: orderId }).catch(() => null);
            if (no) ticket = `${t('pos.orderNo', { n: no })} · `;
          }
          if (sale.type === 'takeaway') ticket = `🥡 ${t('rest.toGo')} · ${ticket}`;
          else if (sale.table) ticket = `🍽️ ${posTables.find((x) => x.id === sale.table)?.name ?? ''} · ${ticket}`;
          if (collect && myShift) {
            // Cobra en su propia caja: la venta aparece en su cola con el saldo exacto
            const q = await rpc<{ order_id: string; customer_id: string; balance: number }[]>('get_cashier_queue');
            const row = (q ?? []).find((x) => x.order_id === orderId);
            if (!row) throw new Error('turno de caja');
            const payId = crypto.randomUUID();
            await rpc('register_payment', { p_customer: row.customer_id, p_origin: 'pos_counter', p_method: payNow, p_amount: Number(row.balance), p_shift: myShift, p_order: orderId, p_offline_uuid: payId });
            // Cobro por QR: la foto del comprobante queda unida al cobro
            const okProof = payNow !== 'qr_transfer' || await attachPaymentProof(shiftQr, payId, proof);
            setProof(null);
            flash(okProof, okProof ? ticket + t('pos.collectedOk', { amount: fmt(total) }) : t('qr.proofFailed'));
            setLastPaid({ id: orderId, total });
            setReceived('');
          } else flash(true, ticket + t('pos.sent', { amount: fmt(total) }));
        } catch (err) {
          if (!isNetworkError((err as Error).message)) throw err;
          enqueueSale(sale);
          flash(true, t('pos.queued'));
        }
      }
      setCart([]);
      setServe('counter');
      setServeTable('');
      setNotes('');
      setDisc('');
      setSheet(false);
      await load();
    } catch (err) {
      flash(false, posError((err as Error).message, t));
    } finally {
      setBusy(false);
    }
  };

  if (branches === null) return <Loading />;
  if (branches.length === 0) return <Card><p className={`text-sm ${ui.muted}`}>{t('pos.noBranches')}</p></Card>;

  const cartPanel = (
    <div className="space-y-4">
      <div className="flex items-center justify-between">
        <h2 className="font-bold">🧾 {t('pos.cart')}</h2>
        {cart.length > 0 && (
          <button type="button" onClick={() => setCart([])} className={`text-xs font-semibold ${ui.muted} hover:underline cursor-pointer`}>
            {t('pos.clear')}
          </button>
        )}
      </div>
      {restaurant && mode !== 'credit' && (
        <div className="grid grid-cols-2 gap-2" role="group" aria-label={t('rest.kindLabel')}>
          {(['counter', 'takeaway'] as const).map((v) => (
            <button key={v} type="button" aria-pressed={serve === v} onClick={() => setServe(v)}
              className={`rounded-xl px-2 py-2.5 text-sm font-bold cursor-pointer ${serve === v ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
              {v === 'counter' ? `🍽️ ${t('rest.forTable')}` : `🥡 ${t('rest.toGo')}`}
            </button>
          ))}
          {serve === 'counter' && posTables.length > 0 && (
            <select value={serveTable} onChange={(e) => setServeTable(e.target.value)} aria-label={t('pos.tableNo')} className={`${ui.input} col-span-2 !py-2 text-sm`}>
              <option value="">{t('pos.ticketNo')}</option>
              {posTables.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
            </select>
          )}
        </div>
      )}
      {lastPaid && cart.length === 0 && (
        <div className="flex flex-wrap items-center gap-2 rounded-xl border border-emerald-300 bg-emerald-50 p-2.5 text-sm dark:border-emerald-500/30 dark:bg-emerald-500/10">
          <span className="min-w-0 flex-1 font-bold text-emerald-700 dark:text-emerald-300">✅ {t('pos.paidLast', { amount: fmt(lastPaid.total) })}</span>
          <ReceiptButtons orderId={lastPaid.id} />
          <button type="button" onClick={() => setLastPaid(null)} aria-label={t('pos.close')} className={`${ui.btnGhost} !px-2 !py-1 text-xs`}>✕</button>
        </div>
      )}
      {cart.length === 0 ? (
        <p className={`text-sm ${ui.muted}`}>{t('pos.cartEmpty')}</p>
      ) : (
        <ul className="space-y-2">
          {cart.map((l) => (
            <li key={lkey(l)} className="flex items-center gap-2">
              <div className="min-w-0 flex-1">
                <p className="truncate text-sm font-semibold">{l.product.name}</p>
                {l.opts?.label && <p className={`truncate text-xs ${ui.muted}`}>{l.opts.label}</p>}
                <p className={`text-xs ${ui.muted}`}>{fmt(lprice(l))}</p>
              </div>
              <div className="flex items-center gap-1">
                <button type="button" onClick={() => change(lkey(l), -1)} aria-label="−" className="grid h-9 w-9 place-items-center rounded-lg border border-slate-300 font-bold cursor-pointer dark:border-slate-700">−</button>
                <span className="w-8 text-center font-bold">{l.qty}</span>
                <button type="button" onClick={() => change(lkey(l), 1)} aria-label="+" className="grid h-9 w-9 place-items-center rounded-lg border border-slate-300 font-bold cursor-pointer dark:border-slate-700">+</button>
              </div>
              <span className="w-20 shrink-0 text-right text-sm font-bold">{fmt(l.qty * lprice(l))}</span>
            </li>
          ))}
        </ul>
      )}
      {/* Contado o crédito */}
      <div className={`grid gap-2 ${creditOk ? 'grid-cols-2' : 'grid-cols-1'}`}>
        {(creditOk ? (['cash', 'credit'] as const) : (['cash'] as const)).map((m) => (
          <button key={m} type="button" onClick={() => setMode(m)}
            className={`rounded-xl px-3 py-2 text-sm font-semibold transition cursor-pointer ${mode === m ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
            {m === 'cash' ? `💵 ${t('pos.cashSale')}` : `📅 ${t('pos.creditSale')}`}
          </button>
        ))}
      </div>
      {mode === 'credit' && (
        <div className="space-y-3 rounded-xl border border-blue-200 bg-blue-50/50 p-3 dark:border-blue-500/20 dark:bg-blue-500/5">
          {customer ? (
            <div className="flex items-center justify-between gap-2">
              <div className="min-w-0">
                <p className="truncate font-semibold">{customer.name}</p>
                <p className={`text-xs ${ui.muted}`}>{t('cust.balance')}: {fmt(customer.balance)} · {t('cust.limit')}: {fmt(customer.credit_limit)}</p>
              </div>
              <button type="button" onClick={() => setCustomer(null)} className={`text-xs font-semibold ${ui.muted} hover:underline cursor-pointer`}>{t('pos.change')}</button>
            </div>
          ) : (
            <div>
              <label className={ui.label}>{t('cash.customer')}</label>
              <input type="search" value={custQuery} onChange={(e) => setCustQuery(e.target.value)} placeholder={t('cust.search')} className={ui.input} />
              <ul className="mt-2 max-h-48 space-y-1 overflow-y-auto">
                {custs.map((c) => (
                  <li key={c.id}>
                    <button type="button" onClick={() => setCustomer(c)} className="flex w-full justify-between gap-2 rounded-lg px-2 py-1.5 text-left text-sm hover:bg-white cursor-pointer dark:hover:bg-slate-800">
                      <span className="truncate">{c.name}</span>
                      <span className={`shrink-0 text-xs ${ui.muted}`}>{c.tax_id ?? ''}</span>
                    </button>
                  </li>
                ))}
                {custs.length === 0 && <li className={`px-2 text-xs ${ui.muted}`}>{t('pos.noCustomers')}</li>}
              </ul>
            </div>
          )}
          <div className="grid grid-cols-2 gap-2">
            <div>
              <label className={ui.label}>{t('pos.installments')}</label>
              <input inputMode="numeric" value={count} onChange={(e) => setCount(e.target.value.replace(/\D/g, ''))} className={ui.input} />
            </div>
            <div>
              <label className={ui.label}>{t('pos.every')}</label>
              <select value={every} onChange={(e) => { const d = Number(e.target.value); setEvery(d); setFirstDue(addDays(d)); }} className={ui.input}>
                {FREQS.map((f) => <option key={f.days} value={f.days}>{t(f.label)}</option>)}
              </select>
            </div>
          </div>
          <div>
            <label className={ui.label}>{t('pos.firstDue')}</label>
            <input type="date" value={firstDue} min={addDays(0)} onChange={(e) => setFirstDue(e.target.value)} className={ui.input} />
          </div>
          {cart.length > 0 && (
            <p className={`text-xs ${ui.muted}`}>{t('pos.installmentOf', { n: nInst, amount: fmt(total / nInst) })}</p>
          )}
          <p className={`text-[11px] ${ui.muted}`}>⚖️ {t('legal.creditNotice')}</p>
        </div>
      )}
      <div>
        <label className={ui.label}>{t('pos.notes')}</label>
        <input value={notes} onChange={(e) => setNotes(e.target.value)} maxLength={200} className={ui.input} />
      </div>
      {mode === 'cash' && cart.length > 0 && (
        <div className="flex items-center justify-between gap-3">
          <span className={`${ui.label} !mb-0`}>🏷️ {t('pos.discount')}</span>
          <div className="flex items-center gap-1">
            <input aria-label={t('pos.discount')} inputMode="decimal" value={disc} onChange={(e) => setDisc(e.target.value.replace(/[^\d.,]/g, ''))} placeholder="0" className={`${ui.input} !w-20 text-right`} />
            <span className="font-semibold">%</span>
          </div>
        </div>
      )}
      {pct > 0 && <p className={`text-right text-xs ${ui.muted}`}>{t('pos.discountSaved', { amount: fmt(gross - total) })}</p>}
      <div className="flex items-baseline justify-between border-t border-slate-200 pt-3 dark:border-slate-800">
        <span className="font-semibold">{t('pos.total')}</span>
        <span className="text-2xl font-extrabold">{fmt(total)}</span>
      </div>
      {mode === 'cash' && myShift && online && (
        <div className="space-y-2 rounded-xl border border-emerald-300 p-3 dark:border-emerald-500/30">
          <div className={`grid gap-2 ${payMethods.length === 3 ? 'grid-cols-3' : 'grid-cols-2'}`}>
            {payMethods.map((m) => (
              <button key={m} type="button" onClick={() => setPayNow(m)}
                className={`rounded-xl px-2 py-2 text-sm font-bold cursor-pointer ${payNow === m ? 'bg-emerald-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
                {t(`cash.m.${m}` as DictKey)}
              </button>
            ))}
          </div>
          {payNow === 'qr_transfer' && <QrPayBox info={shiftQr} photo={proof} onPhoto={setProof} disabled={busy} />}
          {payNow === 'cash' && (
            <div className="grid grid-cols-2 items-center gap-2">
              <input inputMode="decimal" value={received} onChange={(e) => setReceived(e.target.value)} placeholder={t('cash.received')} aria-label={t('cash.received')} className={`${ui.input} !py-2`} />
              <p className="text-end text-sm">{t('cash.change')}: <b className="text-base text-emerald-600 dark:text-emerald-400">{fmt(Math.max(0, (parseFloat(received.replace(',', '.')) || 0) - total))}</b></p>
            </div>
          )}
          <button type="button" disabled={busy || cart.length === 0} onClick={() => send(true)} className={`${ui.btnPrimary} w-full !bg-emerald-600 py-3 text-base`}>
            {busy ? t('common.wait') : `💵 ${t('pos.chargeHere')} · ${fmt(total)}`}
          </button>
        </div>
      )}
      {/* Sin caja abierta: se abre aquí para poder cobrar en el mismo punto de venta */}
      {mode === 'cash' && !myShift && online && registers.some((x) => !x.busy) && (
        <div className="space-y-2 rounded-xl border border-dashed border-emerald-400 p-3">
          <p className="text-sm font-bold">🔓 {t('pos.openHere')}</p>
          <div className="flex gap-2">
            {registers.filter((x) => !x.busy).length > 1 && (
              <select value={openReg} onChange={(e) => setOpenReg(e.target.value)} aria-label={t('cash.register')} className={`${ui.input} !py-2 text-sm`}>
                {registers.filter((x) => !x.busy).map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
              </select>
            )}
            <input inputMode="decimal" value={openCash} onChange={(e) => setOpenCash(e.target.value)} placeholder={t('pos.openingCash')} aria-label={t('pos.openingCash')} className={`${ui.input} !py-2 text-sm`} />
            <button type="button" disabled={busy} onClick={openShiftHere} className={`${ui.btnPrimary} shrink-0 !bg-emerald-600 !py-2 text-sm`}>{t('pos.open')}</button>
          </div>
        </div>
      )}
      <button type="button" disabled={busy || cart.length === 0} onClick={() => send()} className={`${myShift && mode === 'cash' ? ui.btnGhost : ui.btnPrimary} w-full py-3 text-base`}>
        {busy ? t('common.wait') : mode === 'credit' ? `${t('pos.sendCredit')} →` : `${t('pos.send')} →`}
      </button>
    </div>
  );

  return (
    <div className="space-y-5 pb-24 desk:pb-0">
      <PosTabs />
      {picking && (
        <ModsPicker name={picking.name} price={Number(picking.price)} mods={picking.mods ?? []} fmt={fmt}
          onClose={() => setPicking(null)} onPick={(o) => { addLine(picking, o); setPicking(null); }} />
      )}
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div className="min-w-0">
          <h1 className="text-xl font-extrabold sm:text-2xl">🛒 {t('pos.title')}</h1>
          {branch && <p className={`text-sm ${ui.muted}`}>{manyBranches ? `${branch.company} · ${branch.name}` : branch.company}</p>}
        </div>
        {branches.length > 1 && (
          <select
            aria-label={t('pos.branch')}
            value={branchId}
            onChange={(e) => { setBranchId(e.target.value); setCart([]); }}
            className={`${ui.input} !w-auto`}
          >
            {branches.map((b) => <option key={b.id} value={b.id}>{b.company} · {b.name}</option>)}
          </select>
        )}
      </div>

      {msg && <p className={`rounded-xl border p-3 text-sm font-semibold ${msg.ok ? okBox : errBox}`}>{msg.text}</p>}
      {ready.length > 0 && (
        <div className="flex flex-wrap items-center gap-2 rounded-2xl border border-emerald-300 bg-emerald-50 p-3 dark:border-emerald-500/30 dark:bg-emerald-500/10">
          <span className="text-sm font-bold text-emerald-800 dark:text-emerald-300">🔔 {t('pos.readyTitle')}</span>
          {ready.map((r) => (
            <button key={r.id} type="button" onClick={() => deliver(r.id)}
              className="rounded-xl bg-emerald-600 px-3 py-1.5 text-sm font-extrabold text-white cursor-pointer hover:bg-emerald-700">
              #{r.no ?? '—'} · {t('pos.delivered')}
            </button>
          ))}
        </div>
      )}

      <div className="grid gap-5 desk:grid-cols-3">
        {/* Catálogo */}
        <div className="min-w-0 space-y-3 desk:col-span-2">
          <input
            type="search"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder={t('pos.search')}
            className={ui.input}
          />
          {posCats.length > 0 && !query.trim() && (
            <div className="-mx-1 flex gap-2 overflow-x-auto px-1 pb-1 [scrollbar-width:none]" role="group" aria-label={t('pcat.title')}>
              {[{ id: '', name: t('pcat.all'), n: catalog.length }, ...posCats.map((c) => ({ id: c.id, name: c.name, n: catCount(c.id) })), ...(catCount('none') > 0 ? [{ id: 'none', name: t('pcat.others'), n: catCount('none') }] : [])]
                .filter((c) => c.id === '' || c.n > 0).map((c) => (
                <button key={c.id || 'all'} type="button" aria-pressed={catSel === c.id} onClick={() => setCatSel(c.id)}
                  className={`shrink-0 whitespace-nowrap rounded-full px-3.5 py-2 text-sm font-bold cursor-pointer ${catSel === c.id ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
                  {c.name}
                </button>
              ))}
            </div>
          )}
          {catalog.length === 0 ? (
            <Card><p className={`text-sm ${ui.muted}`}>{t('pos.noProducts')}</p></Card>
          ) : filtered.length === 0 ? (
            <p className={`text-sm ${ui.muted}`}>{t('pos.noResults')}</p>
          ) : (
            <div className="space-y-4">
            {groups.map((g) => (
            <section key={g.id}>
            {g.name && <h2 className="mb-2 text-sm font-extrabold">{g.name}</h2>}
            <div className={compact ? 'grid grid-cols-3 gap-2 sm:grid-cols-4 lg:grid-cols-5 xl:grid-cols-6' : 'grid grid-cols-3 gap-2 sm:grid-cols-4 xl:grid-cols-5'}>
              {g.items.map((p) => {
                const out = p.stock !== null && Number(p.stock) - inCart(p.id) <= 0;
                const qty = inCart(p.id);
                return (
                  <div key={p.id} className="relative">
                  <button
                    type="button"
                    disabled={out && qty === 0}
                    onClick={() => { if (!out) add(p); }}
                    onContextMenu={(e) => { if (qty > 0) { e.preventDefault(); change(p.id, -1); } }}
                    className={`relative flex w-full flex-col justify-between overflow-hidden text-left transition cursor-pointer disabled:cursor-not-allowed disabled:opacity-50 ${ui.card} min-h-20 rounded-xl !p-2 ${
                      qty > 0 ? 'ring-2 ring-blue-500 pb-10' : 'hover:border-blue-400'
                    }`}
                  >
                    {qty > 0 && (
                      <span className="absolute end-2 top-2 grid h-6 min-w-6 place-items-center rounded-full bg-blue-600 px-1.5 text-xs font-bold text-white">{qty}</span>
                    )}
                    {p.photo && <img src={storeThumbUrl(p.photo) ?? ''} alt="" loading="lazy" className="-mx-2 -mt-2 mb-1.5 aspect-[4/3] w-[calc(100%+1rem)] max-w-none object-cover" />}
                    <span className="line-clamp-2 pe-5 text-xs font-semibold leading-tight">{p.name}</span>
                    <span>
                      <span className="block text-sm font-extrabold">{fmt(p.price)}</span>
                      {(!compact || out) && <span className={`block text-[11px] ${ui.muted}`}>
                        {p.type === 'service'
                          ? t('pos.service')
                          : p.stock === null
                            ? p.sku
                            : out
                              ? t('pos.out')
                              : t('pos.stock', { n: Number(p.stock) - qty })}
                      </span>}
                    </span>
                  </button>
                  {qty > 0 && (
                    <>
                      {/* Quitar del todo */}
                      <button type="button" onClick={() => change(p.id, -qty)} aria-label={t('pos.removeItem')}
                        className="absolute start-1.5 top-1.5 z-10 grid h-6 w-6 place-items-center rounded-full bg-slate-200 text-xs font-bold text-slate-700 cursor-pointer hover:bg-red-100 hover:text-red-700 dark:bg-slate-700 dark:text-slate-200"><IconClose /></button>
                      {/* − a la izquierda (quita uno), + a la derecha (agrega uno) */}
                      <div className="absolute inset-x-2 bottom-2 z-10 flex items-center justify-between gap-1">
                        <button type="button" onClick={() => change(p.id, -1)} aria-label="−"
                          className={`h-7 text-base flex-1 rounded-lg border border-slate-300 bg-white font-bold text-slate-700 cursor-pointer hover:bg-red-50 dark:border-slate-600 dark:bg-slate-800 dark:text-slate-200`}>−</button>
                        <span className={`w-5 text-xs text-center font-extrabold tabular-nums`}>{qty}</span>
                        <button type="button" disabled={out} onClick={() => add(p)} aria-label="+"
                          className={`h-7 text-base flex-1 rounded-lg bg-blue-600 font-bold text-white cursor-pointer hover:bg-blue-700 disabled:opacity-40`}>+</button>
                      </div>
                    </>
                  )}
                  </div>
                );
              })}
            </div>
            </section>
            ))}
            </div>
          )}
        </div>

        {/* Pedido: columna fija en computadora */}
        <div className="hidden desk:block">
          <Card className="sticky top-24">{cartPanel}</Card>
        </div>
      </div>

      {!online && (
        <p role="status" className="rounded-xl border border-amber-300 bg-amber-50 p-3 text-sm font-semibold text-amber-900 dark:border-amber-500/30 dark:bg-amber-500/10 dark:text-amber-200">📡 {t('pos.offlineNote')}</p>
      )}

      {rejected.length > 0 && (
        <Card className={`space-y-3 ${errBox}`}>
          <div>
            <h2 className="font-bold">⚠️ {t('pos.rejectedTitle', { n: rejected.length })}</h2>
            <p className="text-xs">{t('pos.rejectedHint')}</p>
          </div>
          <ul className="space-y-2">
            {rejected.map((r) => (
              <li key={r.id} className="rounded-xl border border-red-200 bg-white/70 p-3 text-sm dark:border-red-500/30 dark:bg-slate-900/40">
                <p className="font-semibold">{shortTime(r.at, lang)} · {money(r.total, r.currency, lang)}</p>
                <p className={`text-xs ${ui.muted}`}>{r.lines.map((l) => `${l.qty}× ${l.name}`).join(', ')}</p>
                <p className="mt-1 text-xs font-semibold">{posError(r.reason, t)}</p>
                <div className="mt-2 flex gap-2">
                  <button type="button" onClick={() => retryRejected(r.id)} className={`${ui.btnGhost} !px-3 !py-1.5 text-xs`}>↻ {t('pos.retry')}</button>
                  <button type="button" onClick={() => discardRejected(r.id)} className={`${ui.btnGhost} !px-3 !py-1.5 text-xs`}>🗑️ {t('pos.discard')}</button>
                </div>
              </li>
            ))}
          </ul>
        </Card>
      )}

      {pending.length > 0 && (
        <Card className="!p-0 overflow-hidden">
          <div className="flex items-center justify-between gap-2 border-b border-slate-200 px-5 py-3 dark:border-slate-800">
            <h2 className="font-bold">⏳ {t('pos.pendingTitle', { n: pending.length })}</h2>
            {online && <button type="button" onClick={() => flushQueue()} className={`${ui.btnGhost} !px-3 !py-1.5 text-xs`}>↻ {t('pos.sendNow')}</button>}
          </div>
          <ul className="divide-y divide-slate-200 dark:divide-slate-800">
            {pending.map((p) => (
              <li key={p.id} className="flex flex-wrap items-center gap-x-3 gap-y-1 px-5 py-3 text-sm">
                <span className={`w-12 shrink-0 text-xs ${ui.muted}`}>{shortTime(p.at, lang)}</span>
                <span className={`min-w-16 flex-1 text-xs ${ui.muted}`}>{p.lines.map((l) => `${l.qty}× ${l.name}`).join(', ')}</span>
                <span className="rounded-full bg-amber-50 px-2.5 py-1 text-xs font-bold text-amber-700 dark:bg-amber-500/10 dark:text-amber-300">{t('pos.pendingTag')}</span>
                <span className="w-24 text-right font-bold">{money(p.total, p.currency, lang)}</span>
              </li>
            ))}
          </ul>
        </Card>
      )}

      {/* Celular: barra inferior con el total y hoja con el pedido */}
      {cart.length > 0 && !sheet && (
        <div className="fixed inset-x-0 bottom-0 z-30 border-t border-slate-200 bg-white px-4 pt-3 pb-[calc(0.75rem+env(safe-area-inset-bottom))] desk:hidden dark:border-slate-800 dark:bg-slate-950">
          <button type="button" onClick={() => setSheet(true)} className={`${ui.btnPrimary} w-full justify-between py-3 text-base`}>
            <span>🧾 {t('pos.viewCart')} · {units}</span>
            <span>{fmt(total)}</span>
          </button>
        </div>
      )}
      {/* Celular: el pedido ocupa toda la pantalla (sin ventanas a medias) para cobrar rápido */}
      {sheet && (
        <div className="fixed inset-0 z-50 flex flex-col bg-white desk:hidden dark:bg-slate-950">
          <div className="safe-top flex shrink-0 items-center gap-3 border-b border-slate-200 px-4 py-3 dark:border-slate-800">
            <button type="button" onClick={() => setSheet(false)} aria-label={t('pos.close')}
              className="grid h-10 w-10 shrink-0 place-items-center rounded-xl border border-slate-300 text-lg font-bold cursor-pointer dark:border-slate-700">←</button>
            <p className="min-w-0 flex-1 truncate text-base font-extrabold">🧾 {t('pos.cart')}{units > 0 ? ` · ${units}` : ''}</p>
            {total > 0 && <p className="shrink-0 text-lg font-black">{fmt(total)}</p>}
          </div>
          <div className="min-h-0 flex-1 overflow-y-auto overscroll-contain p-4 pb-[calc(1.25rem+env(safe-area-inset-bottom))]">
            {cartPanel}
          </div>
        </div>
      )}
    </div>
  );
}
