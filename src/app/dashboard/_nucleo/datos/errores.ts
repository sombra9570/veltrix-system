import type { DictKey } from '../../../i18n/es';

/**
 * Errores de la base de datos traducidos a un mensaje claro, en el idioma del usuario.
 *
 * La base responde con un código (p. ej. PERM_DENIED, PLAN_LIMIT_USERS) o con un texto en español.
 * Cada código tiene UNA traducción, aquí o en las reglas de su rubro:
 *   friendlyError(mensaje, t)                    → reglas comunes a todos los rubros
 *   friendlyError(mensaje, t, REGLAS_DEL_RUBRO)  → primero las del rubro, después las comunes
 * Si nada coincide, el mensaje es "Ocurrió un error" (err.generic).
 */

export type Translate = (k: DictKey, v?: Record<string, string | number>) => string;

/** Una regla: si el mensaje contiene el código (o cumple la expresión), se muestra la clave. */
export type ErrorRule = {
  match: string | RegExp;
  key: DictKey;
  /** Variables del texto, tomadas de lo que capturó la expresión (p. ej. el % máximo de descuento) */
  vars?: (m: RegExpMatchArray) => Record<string, string | number>;
};

/** La base rechaza cualquier escritura de una cuenta vencida (solo lectura) con "Cuenta suspendida: solo lectura" */
export const CUENTA_SUSPENDIDA = /suspendida/i;
export const esCuentaSuspendida = (msg: string) => CUENTA_SUSPENDIDA.test(msg);

/** Reglas comunes a todos los rubros (el orden importa: la primera que coincide gana) */
export const COMMON_ERRORS: ErrorRule[] = [
  { match: /Stock insuficiente/i, key: 'pos.noStock' },
  // Lo que queda solo está en lotes vencidos o retirados: no se vende (venta, tienda, despacho)
  { match: /LOT_EXPIRED:(.+)/, key: 'err.lotExpired', vars: (m) => ({ name: m[1].trim() }) },
  { match: /LOT_BLOCKED:(.+)/, key: 'err.lotBlocked', vars: (m) => ({ name: m[1].trim() }) },
  { match: 'CREDIT_OFF', key: 'err.creditOff' },
  { match: 'SERVICE_OFF', key: 'err.serviceOff' },
  { match: 'DELIVERY_OFF', key: 'err.serviceOff' },
  { match: 'CARD_OFF', key: 'cash.cardOff' },
  { match: 'PERM_DENIED', key: 'err.permDenied' },
  { match: /DISCOUNT_OVER_LIMIT:([\d.]+)/, key: 'pos.discountOver', vars: (m) => ({ n: Number(m[1]) }) },
  { match: 'HAS_STOCK', key: 'prod.hasStock' },
  { match: 'AFTER_CLOSE', key: 'col.delClosed' },
  { match: 'LOAN_NO_PERMISSION', key: 'loan.e.perm' },
  { match: 'REPORT_ALREADY_SENT', key: 'rep.sent' },
  { match: 'PLAN_LIMIT_BRANCHES', key: 'err.limitBranches' },
  { match: 'STREET_COLLECTORS_LIMIT', key: 'err.streetCollectors' },
  { match: 'OWNER_ROUTE_ACTIVE', key: 'err.ownerRouteActive' },
  { match: 'OWNER_SUPERVISION_ACTIVE', key: 'err.ownerSupervisionActive' },
  { match: 'ROUTE_LOCKED', key: 'err.routeLocked' },
  { match: 'STREET_SUPERVISOR_NEEDS_WORKER', key: 'err.streetSupNeedsWorker' },
  { match: 'STREET_SUPERVISORS_LIMIT', key: 'err.streetSupervisors' },
  { match: /STREET_MANAGER_LOCKED(?::(\d+))?/, key: 'err.streetManagerLocked', vars: (m) => ({ n: m[1] ?? '6' }) },
  { match: 'STREET_MANAGER_LIMIT', key: 'err.streetManagerLimit' },
  { match: 'PLAN_LIMIT_USERS', key: 'err.limitUsers' },
  { match: 'PLAN_LIMIT_COMPANIES', key: 'err.limitCompanies' },
  { match: /PLAN_COMBO_LIMIT|PLAN_BIG_LIMIT/, key: 'err.limitCombo' },
  { match: 'PLAN_CUSTOM_LIMIT', key: 'err.limitCustom' },
  { match: 'ROLE_NOT_IN_PLAN', key: 'err.roleNotInPlan' },
  { match: 'ROLE_NOT_COMBINABLE', key: 'err.roleNotCombinable' },
  { match: 'REPORT_LOCKED', key: 'rep.locked' },
  { match: 'REPORT_NOT_PENDING', key: 'rep.notPending' },
  { match: 'ROLE_NEEDS_DELIVERY', key: 'err.roleNeedsDelivery' },
  { match: 'ROLE_NOT_IN_NICHE', key: 'err.roleNiche' },
  { match: 'PLAN_TOTAL_ROLES_LIMIT', key: 'err.limitTotalRoles' },
  { match: 'PLAN_ROLES_LIMIT', key: 'err.limitRoles' },
  { match: /TASK_TAKEN|DELIVERY_TAKEN/, key: 'err.taken' },
  { match: /CASH_OVER_LIMIT|CASH_NOT_ALLOWED/, key: 'err.cashOver' },
  { match: /REQUEST_NOT_PENDING|REQUEST_NOT_FOUND|CASH_NOT_PENDING|LOAN_NOT_PENDING|REVERSAL_EXISTS|DELIVERY_INVALID|DISPATCH_INVALID|TASK_INVALID/, key: 'err.requestDone' },
  { match: 'TOO_MANY_REQUESTS', key: 'err.tooMany' },
  { match: 'ZONE_HOURS_INVALID', key: 'dl.zoneHoursInvalid' },
  { match: /[A-Z]+_INVALID/, key: 'err.invalidData' },
  { match: CUENTA_SUSPENDIDA, key: 'err.suspended' },
  { match: /already (been )?registered|already exists/i, key: 'err.emailTaken' },
];

/** Fotos y archivos (cualquier pantalla que sube imágenes) */
export const PHOTO_ERRORS: ErrorRule[] = [
  { match: 'PHOTO_HEIC', key: 'photo.heic' },
  { match: 'PHOTO_UNREADABLE', key: 'photo.unreadable' },
  { match: 'PHOTO_TOO_BIG', key: 'photo.tooBig' },
  { match: /row-level security|row-level|storage/i, key: 'cust.uploadFailed' },
];

/** La primera regla que coincide con el mensaje, o null */
export function matchError(msg: string, t: Translate, ...rules: ErrorRule[][]): string | null {
  for (const list of rules) {
    for (const r of list) {
      const m = typeof r.match === 'string' ? (msg.includes(r.match) ? [r.match] as unknown as RegExpMatchArray : null) : msg.match(r.match);
      if (m) return t(r.key, r.vars?.(m));
    }
  }
  return null;
}

/** Mensaje claro para un error: primero las reglas del rubro o pantalla, después las comunes */
export function friendlyError(msg: string, t: Translate, ...rules: ErrorRule[][]): string {
  return matchError(msg, t, ...rules, COMMON_ERRORS) ?? t('err.generic');
}
