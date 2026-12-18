'use client';
import { useCallback, useEffect, useMemo, useState, type ReactNode } from 'react';
import { rpc } from '../../../../../lib/supabase';
import { Card } from '../../interfaz/shell';
import { ui } from '../../../../site-header';
import { useSync } from '../../datos/sync';
import { useLive } from '../../datos/live';
import { useT } from '../../../../i18n';
import { money, parseAmount, parsePercent } from '../../datos/format';
import { useOrgCredit } from '../../organizacion/org-credit';
import { ModsPicker, pickedKey, type Picked } from '../../../_rubros/restaurante/mods';
import { useSoloLectura, useVeltrixAuth } from '../../../../auth-system';
import { cacheBranches, cacheCatalog, isNetworkError, loadPending, minusPending, readBranches, readCatalog, saleArgs, type PendingSale } from '../../datos/offline-sales';
import { Loading } from '../../interfaz/fit';
import { useManyBranches } from '../../organizacion/many-branches';
import { useNotice } from '../../datos/notice';
import { useFoodOnly, useRestaurant } from '../../../_rubros/restaurante/supplies';
import { attachPaymentProof, useShiftQr } from '../sale-files';
import { useOrgServices } from '../../organizacion/org-services';
import { PosTabs } from '../pos-tabs';
import { ReceiptButtons } from '../receipt-buttons';
import { QrRequests } from '../../../_rubros/restaurante/table-qr';
import { markSentHere } from '../../../_rubros/restaurante/service-alerts';
import { addDays, fitLine, lkey, lname, lpack, lprice, posError, rxMissing, type Branch, type Cust, type Line, type PayMethod, type PosCat, type Product, type SaleType } from './tipos';
import { CategoryChips, ProductGrid } from './catalogo';
import { CartLines, CreditForm, CustomerPick, OpenShiftHere, PayHere, SaleKind, ServeKind } from './pedido';
import { useMyModules } from '../../organizacion/my-modules';
import { OfflineSalesPanels, useOfflineSales } from './sin-conexion';
import { NoticeBox } from '../../interfaz/aviso';
import { useLoadOnOpen } from '../../../../../lib/hooks';
import { IconClose } from '../../../../icons';
import { UnitPicker, type Unit } from '../equipos';
import { conPuntoDeVenta } from '../../organizacion/rubro-modulos';
import { EnviosScreen } from '../../../_rubros/transporte/envios';
import { QuoteSave, QuotesList, type Quote } from '../cotizaciones';
import { BarcodeScanner, canScan } from '../escaner';
import { RxSheet } from '../../../_rubros/farmacia/receta';

/**
 * Punto de venta: lo usan el vendedor, el cajero y el administrador.
 * En una empresa de transporte, Vender es registrar envíos y fletes (Envíos); si además vende productos, elige entre los dos.
 */
export function PosScreen() {
  const { t } = useT();
  const mods = useMyModules();
  const [view, setView] = useState<'shipments' | 'sale'>('shipments');
  if (mods === null) return <Loading />;
  if (!mods.includes('transport')) return <VentaScreen />;
  if (!conPuntoDeVenta(mods.filter((m) => m !== 'transport'))) return <EnviosScreen />;
  const switcher = (
    <div className="grid grid-cols-2 gap-2 sm:max-w-sm" role="group">
      {(['shipments', 'sale'] as const).map((v) => (
        <button key={v} type="button" aria-pressed={view === v} onClick={() => setView(v)}
          className={`rounded-xl px-2 py-2 text-sm font-bold cursor-pointer ${view === v ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
          {v === 'shipments' ? `🚐 ${t('ship.title')}` : `🛒 ${t('pos.tabSell')}`}
        </button>
      ))}
    </div>
  );
  return view === 'shipments' ? <EnviosScreen switcher={switcher} /> : <VentaScreen switcher={switcher} />;
}

/**
 * Venta de productos.
 * Aquí viven los datos y las decisiones; las piezas visuales están en catalogo.tsx, pedido.tsx y sin-conexion.tsx.
 */
function VentaScreen({ switcher }: { switcher?: ReactNode }) {
  const { t, lang } = useT();
  const [branches, setBranches] = useState<Branch[] | null>(null);
  const [branchId, setBranchId] = useState('');
  const [catalog, setCatalog] = useState<Product[]>([]);
  const [disc, setDisc] = useState('');
  const [query, setQuery] = useState('');
  // Restaurante: para mesa o para llevar (la cocina sirve o empaca)
  const restaurant = useRestaurant() === true;
  const [serve, setServe] = useState<'counter' | 'takeaway'>('counter');
  // Distribuidora (Mixto): Autoventa o Preventa, según los permisos que el dueño da a quien vende
  const distribution = useMyModules()?.includes('distribution') === true;
  const [canSaleKind, setCanSaleKind] = useState<Record<SaleType, boolean>>({ counter: true, field_presale: false });
  const kinds: SaleType[] = distribution ? (['counter', 'field_presale'] as const).filter((k) => canSaleKind[k]) : ['counter'];
  const [kindPicked, setKind] = useState<SaleType>('counter');
  const kind: SaleType = kinds.includes(kindPicked) ? kindPicked : (kinds[0] ?? 'counter');
  const presale = kind === 'field_presale';
  // Tienda y distribuidora: Cotizar y Precio por mayor, según los permisos que el dueño da a quien vende
  const retailLike = useMyModules()?.some((m) => m === 'retail' || m === 'distribution') === true;
  const [canQuote, setCanQuote] = useState(false);
  const [canWholesale, setCanWholesale] = useState(false);
  const [wholesale, setWholesale] = useState(false);
  const [quoteSave, setQuoteSave] = useState(false);
  const [quotesOpen, setQuotesOpen] = useState(false);
  const quoteOk = retailLike && canQuote;
  // Farmacia: vender controlados (permiso) y la receta del renglón que se está llenando
  const [canControlled, setCanControlled] = useState(false);
  const [rxFor, setRxFor] = useState<string | null>(null);
  // Lector de códigos con la cámara: solo si el navegador lo trae
  const [scanning, setScanning] = useState(false);
  const [scanOk, setScanOk] = useState(false);
  useEffect(() => { setScanOk(canScan()); }, []);
  // Para mesa: número de mesa (opcional); sin mesa, el pedido lleva su N.º de ticket
  const [posTables, setPosTables] = useState<{ id: string; name: string }[]>([]);
  const [serveTable, setServeTable] = useState('');
  // Categorías de Productos: agrupan los cuadros para vender más rápido
  const [posCats, setPosCats] = useState<PosCat[]>([]);
  const [catSel, setCatSel] = useState(''); // '' = todas · 'none' = sin categoría
  const [cart, setCart] = useState<Line[]>([]);
  const [notes, setNotes] = useState('');
  const [busy, setBusy] = useState(false);
  const [msg, , flash] = useNotice();
  const [sheet, setSheet] = useState(false);   // pedido abierto en celular
  const { session } = useVeltrixAuth();
  // Cuenta vencida: solo lectura, no se vende (ni se guarda para enviar después)
  const soloLectura = useSoloLectura();
  const userId = session?.userId ?? '';
  // Venta a crédito
  const [modePicked, setMode] = useState<'cash' | 'credit'>('cash');
  const [canCredit, setCanCredit] = useState(true);   // permiso que da el dueño
  const manyBranches = useManyBranches(); // con una sola sucursal no se nombra
  const usesCredit = useOrgCredit();                  // el negocio vende a crédito (registro / Permisos)
  const creditOk = canCredit && usesCredit === true;
  // Sin permiso de crédito (o el negocio no vende a crédito) la venta es siempre al contado
  const mode = creditOk ? modePicked : 'cash';
  // El administrador con su caja abierta puede cobrar él mismo la venta (si no, va a "Por cobrar" como siempre)
  const [myShift, setMyShift] = useState<string | null>(null);
  const shiftQr = useShiftQr(myShift ?? '');
  const svcPay = useOrgServices();
  // Formas de cobro: en restaurante Efectivo, QR y Tarjeta (solo si el negocio la habilitó); los demás rubros siguen igual
  const payMethods: PayMethod[] = restaurant ? (['cash', 'qr_transfer', 'card'] as const).filter((m) => m !== 'card' || !!svcPay?.card) : ['cash', 'card'];
  const [payNow, setPayNow] = useState<PayMethod>('cash');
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
      const waitingItems = waiting.flatMap((q) => q.items);
      const shown = (c ?? []).map((p) => {
        // Plato marcado agotado por la cocina: no se puede vender hasta que lo vuelvan a activar
        if ((p as Product & { sold_out?: boolean }).sold_out) return { ...p, stock: 0 };
        return minusPending(p, waitingItems);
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
      .then((p) => {
        const ok = p?.['sales.credit'] !== false; setCanCredit(ok); if (!ok) setMode('cash');
        setCanSaleKind({ counter: p?.['sales.van_sale'] !== false, field_presale: p?.['sales.presale'] === true });
        setCanQuote(p?.['sales.quote'] === true);
        const w = p?.['sales.wholesale_price'] === true; setCanWholesale(w); if (!w) setWholesale(false);
        setCanControlled(p?.['sales.controlled'] === true);
      })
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
  const freeRegisters = registers.filter((x) => !x.busy);
  const openShiftHere = async () => {
    const reg = openReg || freeRegisters[0]?.id;
    const amount = parseAmount(openCash || '0');
    if (!reg || Number.isNaN(amount) || amount < 0) return flash(false, t('cash.invalidAmount'));
    setBusy(true);
    try { await rpc('open_shift', { p_register: reg, p_opening_cash: amount }); setOpenCash(''); loadShift(); flash(true, t('pos.shiftOpened')); }
    catch (e) { flash(false, posError((e as Error).message, t)); }
    finally { setBusy(false); }
  };
  // Último cobro hecho aquí: comprobante para imprimir o enviar
  const [lastPaid, setLastPaid] = useState<{ id: string; total: number } | null>(null);
  const [received, setReceived] = useState('');

  useLoadOnOpen(load);
  useSync(load);

  // Ventas sin internet: se guardan en el equipo y se envían solas al volver la señal
  const offline = useOfflineSales({
    userId, setCatalog,
    onSynced: async (n) => { flash(true, t('pos.synced', { n })); await load(); },
  });
  const online = offline.online;

  // Comida rápida: pedidos de mostrador con todo listo en cocina/bar, para llamar por su número y entregar
  const kitchenOn = catalog.some((p) => p.station);
  const [ready, setReady] = useState<{ id: string; no: number | null }[]>([]);
  const loadReady = useCallback(async () => {
    if (!branchId || !kitchenOn) { setReady([]); return; }
    try { setReady((await rpc<{ id: string; no: number | null }[]>('ready_orders', { p_branch: branchId })) ?? []); } catch { /* sin señal */ }
  }, [branchId, kitchenOn]);
  useLoadOnOpen(loadReady);
  useLive('tables', loadReady, true, true);
  const deliver = async (id: string) => {
    setReady((r) => r.filter((x) => x.id !== id));
    try { await rpc('serve_order', { p_order: id }); } catch { void loadReady(); }
  };

  // Busca clientes registrados para vender a crédito
  useEffect(() => {
    // A crédito se lista siempre; al contado solo al buscar (el cliente es opcional)
    if (!branchId || customer || (mode !== 'credit' && !custQuery.trim())) return;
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
    // Farmacia: también por principio activo (muestra los sustitutos)
    return catalog.filter((p) => p.name.toLowerCase().includes(q) || p.sku.toLowerCase().includes(q) || (p.barcode ?? '').toLowerCase() === q
      || (p.ingredient ?? '').toLowerCase().includes(q));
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

  // En unidades: un renglón por caja suma las unidades de sus cajas
  const inCart = (id: string) => cart.filter((l) => l.product.id === id).reduce((n, l) => n + l.qty * lpack(l), 0);
  /** Lo más que puede llevar el renglón sin pasar el stock (en su propia medida: unidades o cajas) */
  const lineMax = (l: Line) => {
    if (l.unit) return 1;
    if (l.product.stock === null) return Infinity;
    const free = Number(l.product.stock) - (inCart(l.product.id) - l.qty * lpack(l));
    return l.tier === 'pack' ? Math.floor(free / lpack(l)) : free;
  };
  // Producto con opciones (término, tamaño, extras…): primero se eligen
  const [picking, setPicking] = useState<Product | null>(null);
  const addLine = (p: Product, opts: Picked | null) => {
    if (p.stock !== null && inCart(p.id) + 1 > Number(p.stock)) return;
    // Precio por mayor encendido: el producto que lo tiene entra a ese precio
    const line: Line = { product: p, qty: 1, opts, ...(wholesale && p.wholesale != null ? { tier: 'wholesale' as const } : {}) };
    const k = lkey(line);
    const isNew = !cart.some((l) => lkey(l) === k);
    setCart((c) => (c.some((l) => lkey(l) === k) ? c.map((l) => (lkey(l) === k ? { ...l, qty: l.qty + 1 } : l)) : [...c, line]));
    // Pide receta: se llena al agregarlo
    if (isNew && (p.rx || p.controlled)) setRxFor(k);
  };
  // Precio por mayor: cambia el precio de los renglones que lo tienen (los cotizados conservan su precio)
  const hasWholesale = catalog.some((p) => p.wholesale != null);
  const toggleWholesale = () => {
    const on = !wholesale;
    setWholesale(on);
    setCart((c) => c.map((l) => (l.quoteLine || l.tier === 'pack' || l.product.wholesale == null ? l : { ...l, tier: on ? ('wholesale' as const) : undefined })));
  };
  // Farmacia: el renglón pasa a venderse por caja (desde 1 caja) o vuelve a unidades; con su receta
  const setPack = (key: string, on: boolean) => {
    const l = cart.find((x) => lkey(x) === key);
    if (!l?.product.pack) return;
    const nl: Line = { ...l, qty: 1, tier: on ? 'pack' : wholesale && l.product.wholesale != null ? 'wholesale' : undefined };
    const nk = lkey(nl);
    const others = cart.filter((x) => lkey(x) !== key);
    const used = others.filter((x) => x.product.id === l.product.id).reduce((n, x) => n + x.qty * lpack(x), 0);
    if (l.product.stock !== null && used + lpack(nl) > Number(l.product.stock)) return flash(false, t('pos.noStock'));
    setCart(others.some((x) => lkey(x) === nk)
      ? others.map((x) => (lkey(x) === nk ? { ...x, qty: x.qty + 1 } : x))
      : cart.map((x) => (lkey(x) === key ? nl : x)));
  };
  // Venta fraccionada: cantidad escrita (2,5 m), sin pasar el stock
  const setQty = (key: string, q: number) => {
    setCart((c) => c.map((l) => {
      if (lkey(l) !== key) return l;
      return { ...l, qty: fitLine(l, Math.min(lineMax(l), q)) };
    }).filter((l) => l.qty > 0));
  };
  // Código de barras o SKU exacto (lector de mano o cámara): se agrega directo
  const byCode = (code: string) => {
    const q = code.trim().toLowerCase();
    return q ? catalog.find((p) => (p.barcode ?? '').toLowerCase() === q || p.sku.toLowerCase() === q) ?? null : null;
  };
  const onScanned = (code: string) => {
    setScanning(false);
    const p = byCode(code);
    if (p) { add(p); setQuery(''); } else setQuery(code);
  };
  // Equipo con IMEI: primero se elige cuál sale (un renglón por equipo)
  const [pickingUnit, setPickingUnit] = useState<Product | null>(null);
  const addUnit = (p: Product, u: Unit) => {
    if (cart.some((l) => l.unit?.id === u.id)) return;
    setCart((c) => [...c, { product: p, qty: 1, opts: null, unit: u }]);
  };
  const add = (p: Product) => {
    // Controlado: solo quien tiene el permiso de dispensarlo
    if (p.controlled && !canControlled) return flash(false, t('pos.e.controlledOff'));
    return p.units ? setPickingUnit(p) : p.mods?.length ? setPicking(p) : addLine(p, null);
  };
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
          return { ...l, qty: fitLine(l, Math.min(lineMax(l), l.qty + delta)) };
        })
        .filter((l) => l.qty > 0);
    });
  };

  const gross = cart.reduce((s, l) => s + l.qty * lprice(l), 0);
  const pct = mode === 'cash' ? parsePercent(disc) : 0;
  const total = pct > 0 ? cart.reduce((s, l) => s + l.qty * Math.round(lprice(l) * (1 - pct / 100) * 100) / 100, 0) : gross;
  const units = cart.reduce((s, l) => s + l.qty, 0);
  const nInst = Math.max(1, Math.min(120, parseInt(count, 10) || 1));

  // Vender una cotización: pasa al pedido con su cliente y cada renglón a su precio cotizado
  const sellQuote = async (q: Quote) => {
    const lines: Line[] = [];
    for (const i of q.items) {
      const p = catalog.find((x) => x.id === i.product_id);
      if (!p) return flash(false, t('quote.e.gone'));
      lines.push({ product: p, qty: Number(i.qty), opts: null, ...(i.tier ? { tier: i.tier } : {}), quoteLine: i.id, quotePrice: Number(i.price) });
    }
    setQuotesOpen(false);
    setCart(lines);
    setMode('cash');
    setDisc('');
    // El cliente con su saldo al día (para venderle a crédito si corresponde)
    let c: Cust | null = q.customer;
    if (c) {
      const id = c.id;
      const found = await rpc<Cust[]>('customers_list', { p_branch: branchId, p_search: c.tax_id || c.name }).catch(() => null);
      c = found?.find((x) => x.id === id) ?? c;
    }
    setCustomer(c);
  };

  const send = async (collect = false) => {
    if (!cart.length || !branchId) return;
    if (soloLectura) return flash(false, t('err.suspended'));
    if (mode === 'credit' && !customer) return flash(false, t('pos.pickCustomer'));
    if (mode === 'credit' && !online) return flash(false, t('pos.creditOffline'));
    if (presale && !customer) return flash(false, t('pos.presaleCustomer'));
    // Farmacia: cada renglón que pide receta la lleva antes de vender
    const noRx = cart.find(rxMissing);
    if (noRx) { setRxFor(lkey(noRx)); return flash(false, t('pos.e.rxNeeded', { name: noRx.product.name })); }
    setBusy(true);
    try {
      // Cada ítem lleva el precio que vio el cajero: la venta se registra con ese precio (también si se envía más tarde)
      // Por mayor y cotizado: el precio que vio es el de ese nivel; la base lo verifica
      const items = cart.map((l) => ({
        product_id: l.product.id, qty: l.qty, price: lprice({ ...l, opts: null }),
        ...(l.opts?.ids.length ? { options: l.opts.ids, delta: Number(l.opts.delta) } : {}),
        ...(l.unit ? { units: [l.unit.id] } : {}),
        ...(l.tier ? { tier: l.tier } : {}),
        ...(l.quoteLine ? { quote_line: l.quoteLine } : {}),
        ...(l.rx && (l.product.rx || l.product.controlled) ? { rx: l.rx } : {}),
      }));
      if (mode === 'credit' && customer) {
        const r = await rpc<{ approval: string }>('create_credit_sale', {
          p_branch: branchId, p_customer: customer.id, p_items: items,
          p_count: nInst, p_every_days: every, p_first_due: firstDue, p_notes: notes, p_type: kind,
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
          total: Math.round(total * 100) / 100, currency, lines: cart.map((l) => ({ name: lname(l), qty: l.qty })),
          ...(restaurant ? { type: serve, table: serve === 'counter' && serveTable ? serveTable : null } : {}),
          // Preventa: se entrega después, desde Despacho
          ...(presale ? { type: 'field_presale' as const } : {}),
          // Cobra en su propia caja: la venta y su cobro van juntos, en una sola operación
          ...(collect && myShift ? { pay: { method: payNow, shift: myShift, id: crypto.randomUUID() } } : {}),
          // Cliente elegido al contado: la venta queda en su ficha
          ...(customer ? { customer: customer.id } : {}),
        };
        try {
          const orderId = await rpc<string>('create_sale_idem', saleArgs(sale));
          markSentHere(orderId);
          // Si algo va a cocina o bar, el pedido lleva su número del día
          let ticket = '';
          if (cart.some((l) => l.product.station)) {
            const no = await rpc<number | null>('order_ticket', { p_order: orderId }).catch(() => null);
            if (no) ticket = `${t('pos.orderNo', { n: no })} · `;
          }
          if (sale.type === 'takeaway') ticket = `🥡 ${t('rest.toGo')} · ${ticket}`;
          else if (sale.table) ticket = `🍽️ ${posTables.find((x) => x.id === sale.table)?.name ?? ''} · ${ticket}`;
          if (sale.pay) {
            // Cobro por QR: la foto del comprobante queda unida al cobro
            const okProof = sale.pay.method !== 'qr_transfer' || await attachPaymentProof(shiftQr, sale.pay.id, proof);
            setProof(null);
            flash(okProof, okProof ? ticket + t('pos.collectedOk', { amount: fmt(total) }) : t('qr.proofFailed'));
            setLastPaid({ id: orderId, total });
            setReceived('');
          } else if (presale) flash(true, t('pos.presaleSent', { amount: fmt(total), name: customer?.name ?? '' }));
          else flash(true, ticket + t('pos.sent', { amount: fmt(total) }));
        } catch (err) {
          if (!isNetworkError((err as Error).message)) throw err;
          offline.enqueue(sale);
          flash(true, t('pos.queued'));
        }
      }
      setCart([]);
      setCustomer(null);
      setCustQuery('');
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
      {restaurant && svcPay?.qr_menu && <QrRequests branchId={branchId} currency={currency} onChanged={load} flash={flash} />}
      {distribution && <SaleKind kinds={kinds} kind={kind} onKind={setKind} />}
      {retailLike && canWholesale && hasWholesale && (
        <button type="button" aria-pressed={wholesale} onClick={toggleWholesale}
          className={`w-full rounded-xl px-3 py-2 text-sm font-semibold transition cursor-pointer ${wholesale ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
          🏗️ {t('pos.wholesale')}
        </button>
      )}
      {restaurant && mode !== 'credit' && (
        <ServeKind serve={serve} onServe={setServe} tables={posTables} table={serveTable} onTable={setServeTable} />
      )}
      {lastPaid && cart.length === 0 && (
        <div className="flex flex-wrap items-center gap-2 rounded-xl border border-emerald-300 bg-emerald-50 p-2.5 text-sm dark:border-emerald-500/30 dark:bg-emerald-500/10">
          <span className="min-w-0 flex-1 font-bold text-emerald-700 dark:text-emerald-300">✅ {t('pos.paidLast', { amount: fmt(lastPaid.total) })}</span>
          <ReceiptButtons orderId={lastPaid.id} />
          <button type="button" onClick={() => setLastPaid(null)} aria-label={t('pos.close')} className={`${ui.btnGhost} !px-2 !py-1 text-xs`}><IconClose className="h-4 w-4" /></button>
        </div>
      )}
      {cart.length === 0 ? (
        <p className={`text-sm ${ui.muted}`}>{t('pos.cartEmpty')}</p>
      ) : (
        <CartLines cart={cart} fmt={fmt} onChange={change} onSet={setQty} onPack={setPack} onRx={setRxFor} />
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
      {mode === 'cash' && cart.length > 0 && (
        <CustomerPick customer={customer} onCustomer={setCustomer} custQuery={custQuery} onCustQuery={setCustQuery} custs={custs} fmt={fmt} />
      )}
      {mode === 'credit' && (
        <CreditForm
          customer={customer} onCustomer={setCustomer} custQuery={custQuery} onCustQuery={setCustQuery} custs={custs}
          count={count} onCount={setCount}
          every={every} onEvery={(d) => { setEvery(d); setFirstDue(addDays(d)); }}
          firstDue={firstDue} onFirstDue={setFirstDue}
          installment={cart.length > 0 ? { n: nInst, amount: total / nInst } : null} fmt={fmt} />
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
      {/* Preventa: se cobra al entregar, no aquí */}
      {mode === 'cash' && !presale && myShift && online && (
        <PayHere methods={payMethods} method={payNow} onMethod={setPayNow} qr={shiftQr} proof={proof} onProof={setProof}
          received={received} onReceived={setReceived} total={total} busy={busy} disabled={busy || soloLectura || cart.length === 0}
          onCharge={() => send(true)} fmt={fmt} />
      )}
      {/* Sin caja abierta: se abre aquí para poder cobrar en el mismo punto de venta */}
      {mode === 'cash' && !presale && !myShift && online && freeRegisters.length > 0 && (
        <OpenShiftHere registers={freeRegisters} register={openReg} onRegister={setOpenReg}
          cash={openCash} onCash={setOpenCash} busy={busy} onOpen={openShiftHere} />
      )}
      <button type="button" disabled={busy || soloLectura || cart.length === 0} onClick={() => send()} className={`${myShift && mode === 'cash' && !presale ? ui.btnGhost : ui.btnPrimary} w-full py-3 text-base`}>
        {busy ? t('common.wait') : mode === 'credit' ? `${t('pos.sendCredit')} →` : presale ? `${t('pos.sendPresale')} →` : `${t('pos.send')} →`}
      </button>
      {/* Cotizar: guarda el pedido con sus precios para que el cliente lo compre después (sin opciones ni equipos con IMEI) */}
      {quoteOk && online && mode === 'cash' && !presale && cart.length > 0 && cart.every((l) => !l.opts?.ids.length && !l.unit && !l.quoteLine && l.tier !== 'pack') && (
        <button type="button" disabled={busy || soloLectura} onClick={() => setQuoteSave(true)} className={`${ui.btnGhost} w-full`}>
          📝 {t('quote.save')}
        </button>
      )}
    </div>
  );

  return (
    <div className="space-y-5 pb-24 desk:pb-0">
      <PosTabs />
      {switcher}
      {pickingUnit && (
        <UnitPicker name={pickingUnit.name} units={pickingUnit.units ?? []} warrantyDays={pickingUnit.warranty_days}
          taken={cart.flatMap((l) => (l.unit ? [l.unit.id] : []))}
          onClose={() => setPickingUnit(null)} onPick={(u) => { addUnit(pickingUnit, u); setPickingUnit(null); }} />
      )}
      {scanning && <BarcodeScanner onCode={onScanned} onClose={() => setScanning(false)} />}
      {quoteSave && (
        <QuoteSave branchId={branchId} customer={customer} notes={notes} total={gross} fmt={fmt}
          items={cart.map((l) => ({ product_id: l.product.id, qty: l.qty, price: lprice(l), ...(l.tier === 'wholesale' ? { tier: l.tier } : {}) }))}
          onClose={() => setQuoteSave(false)}
          onDone={() => { setCart([]); setCustomer(null); setCustQuery(''); setNotes(''); setDisc(''); setSheet(false); }} />
      )}
      {quotesOpen && <QuotesList branchId={branchId} fmt={fmt} onSell={sellQuote} onClose={() => setQuotesOpen(false)} />}
      {rxFor && (() => {
        const l = cart.find((x) => lkey(x) === rxFor);
        return l ? (
          <RxSheet name={lname(l)} controlled={!!l.product.controlled} value={l.rx}
            onClose={() => setRxFor(null)}
            onSave={(rx) => { setCart((c) => c.map((x) => (lkey(x) === rxFor ? { ...x, rx } : x))); setRxFor(null); }} />
        ) : null;
      })()}
      {picking && (
        <ModsPicker name={picking.name} price={Number(picking.price)} mods={picking.mods ?? []} fmt={fmt}
          onClose={() => setPicking(null)} onPick={(o) => { addLine(picking, o); setPicking(null); }} />
      )}
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div className="min-w-0">
          <h1 className="text-xl font-extrabold sm:text-2xl">🛒 {t('pos.title')}</h1>
          {branch && <p className={`text-sm ${ui.muted}`}>{manyBranches ? `${branch.company} · ${branch.name}` : branch.company}</p>}
        </div>
        {quoteOk && (
          <button type="button" onClick={() => setQuotesOpen(true)} className={`${ui.btnGhost} !py-2 text-sm`}>📋 {t('quote.list')}</button>
        )}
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

      <NoticeBox msg={msg} />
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
          <div className="flex gap-2">
            <input
              type="search"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              // Lector de mano: escribe el código y Enter; con el código exacto se agrega directo
              onKeyDown={(e) => { if (e.key === 'Enter') { const p = byCode(query); if (p) { e.preventDefault(); add(p); setQuery(''); } } }}
              placeholder={t('pos.search')}
              className={ui.input}
            />
            {scanOk && (
              <button type="button" onClick={() => setScanning(true)} aria-label={t('pos.scan')} title={t('pos.scan')}
                className="grid h-11 w-11 shrink-0 place-items-center rounded-xl border border-slate-300 text-lg cursor-pointer dark:border-slate-700">📷</button>
            )}
          </div>
          {posCats.length > 0 && !query.trim() && (
            <CategoryChips cats={posCats} total={catalog.length} count={catCount} selected={catSel} onSelect={setCatSel} />
          )}
          {catalog.length === 0 ? (
            <Card><p className={`text-sm ${ui.muted}`}>{t('pos.noProducts')}</p></Card>
          ) : filtered.length === 0 ? (
            <p className={`text-sm ${ui.muted}`}>{t('pos.noResults')}</p>
          ) : (
            <ProductGrid groups={groups} compact={compact} inCart={inCart} onAdd={add} onChange={change} fmt={fmt}
              onSubstitutes={(ing) => { setQuery(ing); setCatSel(''); }} />
          )}
        </div>

        {/* Pedido: columna fija en computadora */}
        <div className="hidden desk:block">
          <Card className="sticky top-24">{cartPanel}</Card>
        </div>
      </div>

      <OfflineSalesPanels online={online} pending={offline.pending} rejected={offline.rejected}
        onFlush={() => offline.flush()} onRetry={offline.retry} onDiscard={offline.discard} />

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
