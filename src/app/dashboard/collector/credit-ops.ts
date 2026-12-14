import type { Credit } from './credit-card';
import type { ErrorRule } from '../_nucleo/datos/errores';

/* Operaciones de crédito anotadas sin señal: préstamo en calle y venta a plazos.
 * Cada una lleva su identificador: si el envío se repite, el servidor devuelve la misma operación (no duplica). */
export type LoanOp = {
  kind: 'loan'; id: string; at: string; route: string; customer: string;
  principal: number; interest: number | null; count: number; every: number; first: string; loanDate?: string | null; notes: string | null; total: number;
};
export type SaleOp = {
  kind: 'credit_sale'; id: string; at: string; route: string; customer: string;
  items: { product_id: string; qty: number }[]; count: number; every: number; first: string; notes: string | null; total: number;
};
export type CreditOp = LoanOp | SaleOp;

/** Suma días a una fecha 'AAAA-MM-DD' */
export const addDays = (iso: string, n: number) => { const d = new Date(iso + 'T12:00:00Z'); d.setUTCDate(d.getUTCDate() + n); return d.toISOString().slice(0, 10); };

/** Fechas de las cuotas, igual que el servidor (generate_installments): el domingo no es día de pago,
 *  la cuota que cae en domingo pasa al lunes y las siguientes siguen desde ahí */
export function dueDates(first: string, every: number, count: number): string[] {
  const out: string[] = [];
  let due = first;
  for (let k = 0; k < count; k++) {
    if (new Date(due + 'T12:00:00Z').getUTCDay() === 0) due = addDays(due, 1);
    out.push(due);
    due = addDays(due, every);
  }
  return out;
}

/** Tarjeta provisional de un crédito dado sin señal, para verla y apuntar cuotas mientras no llega al servidor.
 *  Reparte igual que el servidor: cuota truncada a centavos y la última lleva la diferencia. Al sincronizar se reemplaza por la real. */
export function localCredit(op: CreditOp): Credit {
  const each = Math.trunc((op.total / op.count) * 100) / 100;
  const created = (op.kind === 'loan' && op.loanDate) || op.at;
  const dues = dueDates(op.first, op.every, op.count);
  return {
    id: op.id, created, total: op.total, principal: op.kind === 'loan' ? op.principal : null, every_days: op.every,
    installments: Array.from({ length: op.count }, (_, k) => ({
      id: `${op.id}-${k + 1}`, n: k + 1, due: dues[k], paid: 0, last_at: null,
      amount: k === op.count - 1 ? Math.round((op.total - each * (op.count - 1)) * 100) / 100 : each,
    })),
  };
}

const read = <T,>(k: string, d: T): T => { try { return JSON.parse(localStorage.getItem(k) ?? 'null') ?? d; } catch { return d; } };
const write = (k: string, v: unknown) => { try { localStorage.setItem(k, JSON.stringify(v)); } catch { /* lleno */ } };
/** Último catálogo y modo de venta vistos en la ruta, para seguir trabajando sin señal */
export const readProducts = <T,>(route: string) => read<T[]>(`vx_col_products_${route}`, []);
export const cacheProducts = (route: string, v: unknown) => write(`vx_col_products_${route}`, v);
export const readSaleMode = (route: string) => read<{ mode: 'loan' | 'merch'; can: boolean } | null>(`vx_col_salemode_${route}`, null);
export const cacheSaleMode = (route: string, v: unknown) => write(`vx_col_salemode_${route}`, v);

/**
 * Respuestas del servidor de cobranza → texto claro (las mismas claves que usan los formularios).
 * Sirve para todo lo que el cobrador anotó sin señal y se envía después: créditos, ventas a crédito, cobros,
 * visitas, clientes nuevos, fotos y gastos. Se usa con friendlyError(mensaje, t, COBRANZA_ERRORS, PHOTO_ERRORS).
 */
export const COBRANZA_ERRORS: ErrorRule[] = [
  { match: 'LOAN_INTEREST_LOCKED', key: 'loan.e.interest' },
  { match: 'LOAN_BACKDATE_LOCKED', key: 'loan.e.backdate' },
  { match: 'LOAN_MAX_CUSTOMERS', key: 'loan.e.maxCustomers' },
  { match: 'LOAN_OTHER_ROUTE', key: 'loan.e.otherRoute' },
  { match: 'LOAN_ROUTE_MAX_AMOUNT', key: 'loan.e.maxAmount' },
  { match: 'LOAN_CUSTOMER_CAP', key: 'loan.e.customerCap' },
  { match: 'LOAN_ROUTE_MAX_CARDS', key: 'loan.e.maxCards' },
  { match: 'LOAN_NEEDS_PHOTO', key: 'loan.e.photo' },
  { match: 'LOAN_NEEDS_ID', key: 'loan.e.id' },
  { match: 'SALE_NO_PERMISSION', key: 'sale.e.perm' },
  { match: /excede la deuda/i, key: 'cash.exceeds' },
  { match: /Monto inválido/i, key: 'cash.amountInvalid' },
  { match: /Stock insuficiente/i, key: 'pos.noStock' },
  { match: /turno de caja/i, key: 'cash.needShift' },
  { match: /consentimiento/i, key: 'cust.needConsent' },
  { match: /no está asignada a usted|Sin permiso|no tiene permiso/i, key: 'err.permDenied' },
  { match: /CUSTOMER_REQUIRED|SALE_NOT_MERCH|inválid|Indique|Elija un cliente|Cliente inexistente|Identificador|no tiene ítems|no disponible/i, key: 'err.invalidData' },
];
