import { MODS_ERRORS, pickedKey, type Mod, type Picked } from '../../../_rubros/restaurante/mods';
import { friendlyError, type ErrorRule, type Translate } from '../../datos/errores';
import { UNITS_ERRORS, type Unit } from '../equipos';

/** Tipos y utilidades del punto de venta. */

export type Branch = { id: string; name: string; company: string; currency: string };
export type Product = {
  id: string; sku: string; name: string; price: number; type: string; unit: string; stock: number | null;
  mods?: Mod[]; station?: string | null; category?: string | null; photo?: string | null;
  /** Equipo con IMEI: los disponibles (se vende eligiendo cuál) y su garantía de venta en días */
  units?: Unit[] | null; warranty_days?: number | null;
  /** Código de barras; `fractional`: se vende por cantidad con decimales (2,5 m); `wholesale`: precio por mayor (solo llega si el usuario tiene el permiso) */
  barcode?: string | null; fractional?: boolean; wholesale?: number | null;
  /** Farmacia: principio activo y laboratorio; `rx`: pide receta; `controlled`: controlado (receta con paciente, va al libro);
   *  `pack`: se vende también por caja o blíster de `units` unidades a `price` (el stock se cuenta en unidades) */
  ingredient?: string | null; lab?: string | null; rx?: boolean; controlled?: boolean;
  pack?: { units: number; price: number } | null;
};
export type PosCat = { id: string; name: string };
/** Receta del renglón: número y médico; el paciente solo en un controlado */
export type Rx = { no: string; doctor: string; patient?: string };
/** Renglón del pedido; `unit`: el equipo (IMEI) elegido, un renglón por equipo;
 *  `tier`: vendido a precio por mayor o por caja (`qty` cuenta cajas); `quoteLine`/`quotePrice`: renglón que viene de una cotización, al precio cotizado;
 *  `rx`: la receta, si el producto la pide */
export type Line = { product: Product; qty: number; opts?: Picked | null; unit?: Unit | null; tier?: 'wholesale' | 'pack'; quoteLine?: string; quotePrice?: number; rx?: Rx | null };
export type Cust = { id: string; name: string; tax_id: string | null; credit_status: string; balance: number; credit_limit: number };
export type PayMethod = 'cash' | 'qr_transfer' | 'card';
/** Distribuidora: Autoventa (counter, se entrega en la visita) o Preventa (field_presale, se entrega desde Despacho) */
export type SaleType = 'counter' | 'field_presale';

/** Renglón del pedido: mismo producto con las mismas opciones (y el mismo equipo, si tiene IMEI), al mismo precio */
export const lkey = (l: Line) => `${l.product.id}|${pickedKey(l.opts)}${l.unit ? `|${l.unit.id}` : ''}${l.tier ? `|${l.tier}` : ''}${l.quoteLine ? `|q${l.quoteLine}` : ''}`;
/** Unidades que trae cada cantidad del renglón: las de la caja si se vende por caja, 1 si no */
export const lpack = (l: Line) => (l.tier === 'pack' ? Number(l.product.pack?.units ?? 1) : 1);
/** Nombre del renglón: producto (con su caja), opciones y el IMEI del equipo */
export const lname = (l: Line) =>
  [l.product.name + (l.tier === 'pack' ? ` (x${lpack(l)})` : ''), l.opts?.label, l.unit?.identifier].filter(Boolean).join(' · ');
/** Precio de un renglón: el cotizado, el por mayor, el de la caja o el de lista, más lo que suman sus opciones */
export const lprice = (l: Line) =>
  Number(l.quotePrice ?? (l.tier === 'wholesale' ? l.product.wholesale : l.tier === 'pack' ? l.product.pack?.price : l.product.price) ?? 0)
  + Number(l.opts?.delta ?? 0);
/** Cantidad válida para el producto: con decimales (hasta 3) si se vende fraccionado, entera si no */
export const fitQty = (p: Product, q: number) => (p.fractional ? Math.round(q * 1000) / 1000 : Math.round(q));
/** Cantidad válida para el renglón: por caja siempre entera */
export const fitLine = (l: Line, q: number) => (l.tier === 'pack' ? Math.round(q) : fitQty(l.product, q));
/** El renglón pide receta y todavía le falta (número y médico; en un controlado también el paciente) */
export const rxMissing = (l: Line) =>
  !!(l.product.rx || l.product.controlled)
  && (!l.rx?.no.trim() || !l.rx.doctor.trim() || (!!l.product.controlled && !l.rx.patient?.trim()));

/** Frecuencias de pago de la venta a crédito */
export const FREQS = [
  { days: 1, label: 'pos.daily' },
  { days: 7, label: 'pos.weekly' },
  { days: 15, label: 'pos.biweekly' },
  { days: 30, label: 'pos.monthly' },
] as const;

/** Fecha local (AAAA-MM-DD) dentro de d días */
export const addDays = (d: number) => {
  const x = new Date(); x.setDate(x.getDate() + d);
  return `${x.getFullYear()}-${String(x.getMonth() + 1).padStart(2, '0')}-${String(x.getDate()).padStart(2, '0')}`;
};


/** Errores propios de vender (además de los comunes) */
export const POS_ERRORS: ErrorRule[] = [
  ...MODS_ERRORS,
  ...UNITS_ERRORS,
  // Distribuidora: Preventa y Autoventa, según los permisos del vendedor
  { match: 'PRESALE_OFF', key: 'pos.e.presaleOff' },
  { match: 'PRESALE_CUSTOMER', key: 'pos.presaleCustomer' },
  { match: 'VAN_SALE_OFF', key: 'pos.e.vanSaleOff' },
  // Venta fraccionada, precio por mayor y cotizaciones
  { match: /QTY_WHOLE:(.+)/, key: 'pos.e.qtyWhole', vars: (m) => ({ name: m[1].trim() }) },
  { match: 'WHOLESALE_OFF', key: 'pos.e.wholesaleOff' },
  { match: /WHOLESALE_NONE:(.+)/, key: 'pos.e.wholesaleNone', vars: (m) => ({ name: m[1].trim() }) },
  { match: 'QUOTE_OFF', key: 'quote.e.off' },
  { match: 'QUOTE_CLOSED', key: 'quote.e.closed' },
  { match: 'QUOTE_EXPIRED', key: 'quote.e.expired' },
  { match: 'QUOTE_GONE', key: 'quote.e.gone' },
  { match: 'QUOTE_ITEM', key: 'quote.e.item' },
  { match: 'QUOTE_DAYS', key: 'quote.e.days' },
  // Farmacia: receta, controlados y venta por caja (los lotes vencidos o retirados son errores comunes)
  { match: /RX_NEEDED:(.+)/, key: 'pos.e.rxNeeded', vars: (m) => ({ name: m[1].trim() }) },
  { match: /RX_PATIENT:(.+)/, key: 'pos.e.rxPatient', vars: (m) => ({ name: m[1].trim() }) },
  { match: 'CONTROLLED_OFF', key: 'pos.e.controlledOff' },
  { match: /PACK_NONE:(.+)/, key: 'pos.e.packNone', vars: (m) => ({ name: m[1].trim() }) },
  { match: 'BARCODE_TAKEN', key: 'prod.e.barcodeTaken' },
  { match: 'BARCODE_INVALID', key: 'prod.e.barcodeInvalid' },
];
/** Mensaje claro para cada error que devuelve la base al vender */
export const posError = (msg: string, t: Translate) => friendlyError(msg, t, POS_ERRORS);
