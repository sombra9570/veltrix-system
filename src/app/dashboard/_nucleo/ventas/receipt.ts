import { dayLabel, money } from '../datos/format';
import type { DictKey } from '../../../i18n/es';

export type T = (k: DictKey, v?: Record<string, string | number>) => string;
export type Receipt = {
  id: string; receipt_no: number | null; at: string; status: string; condition: string; currency: string; total: number; tip: number | null;
  notes: string | null; paid: boolean;
  invoice: { no: string; code: string | null; at: string | null } | null;
  company: { name: string; tax_id: string | null } | null;
  branch: { name: string; address: string | null; timezone: string } | null;
  customer: string | null; vendor: string | null;
  /** warranty: garantía de venta del ítem (equipo con IMEI), AAAA-MM-DD · rx: receta con la que se dispensó (farmacia) */
  items: { description: string; qty: number; price: number; total: number; warranty?: string | null; rx?: { no: string; doctor: string } | null }[];
  installments: { number: number; due: string; amount: number }[];
};

const esc = (x: string) => x.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]!));
export const shortId = (id: string) => id.slice(0, 8).toUpperCase();
/** Número del recibo: serie de ventas (V) o de cobros (C), seguido por empresa, de la suscripción a Veltrix (S)
 *  o de las cotizaciones (COT); sin número, el código interno */
export const receiptNo = (prefix: 'V' | 'C' | 'S' | 'COT', n: number | null, id: string) => (n ? `${prefix}-${String(n).padStart(6, '0')}` : shortId(id));

/** Recibo de un cobro (cuota, abono o adelanto) */
export type PaymentReceipt = {
  id: string; receipt_no: number | null; at: string; currency: string; amount: number; method: string;
  kind: string | null; origin: string; voided: boolean;
  company: { name: string; tax_id: string | null } | null;
  branch: { name: string; address: string | null; timezone: string } | null;
  customer: string | null; collector: string | null;
  applied: { sale: number | null; number: number; amount: number }[];
  balance: number | null;
};

function when(r: { at: string; branch: Receipt['branch'] }, lang: string) {
  try { return new Date(r.at).toLocaleString(lang, { dateStyle: 'short', timeStyle: 'short', timeZone: r.branch?.timezone }); }
  catch { return r.at.slice(0, 16).replace('T', ' '); }
}
const qty = (n: number) => String(Number(n));

/** Texto plano del comprobante (para WhatsApp o el portapapeles) */
export function receiptText(r: Receipt, t: T, lang: string): string {
  const m = (n: number) => money(Number(n), r.currency, lang);
  const L: string[] = [];
  L.push(`*${r.company?.name ?? ''}*`);
  if (r.company?.tax_id) L.push(`NIT/ID: ${r.company.tax_id}`);
  if (r.branch) L.push([r.branch.name, r.branch.address].filter(Boolean).join(' · '));
  L.push(`${t('rc.no')} ${receiptNo('V', r.receipt_no, r.id)} · ${when(r, lang)}`);
  if (r.invoice) L.push(`${t('rc.invoice')} ${r.invoice.no}`);
  if (r.status === 'cancelled') L.push(`⚠️ ${t('rc.voided')}`);
  if (r.customer) L.push(`${t('rc.customer')}: ${r.customer}`);
  L.push('');
  for (const i of r.items) {
    L.push(`${qty(i.qty)} × ${i.description} — ${m(i.total)}`);
    if (i.warranty) L.push(`  🛡️ ${t('units.warrantyUntil', { date: dayLabel(i.warranty, lang) })}`);
    if (i.rx) L.push(`  ℞ ${t('rx.line', { no: i.rx.no, doctor: i.rx.doctor })}`);
  }
  if (r.tip && Number(r.tip) > 0) L.push(`${t('rc.tip')}: ${m(r.tip)}`);
  L.push('');
  L.push(`*${t('rc.total')}: ${m(r.total)}*`);
  if (r.condition === 'credit') {
    L.push(`📅 ${t('rc.credit')}`);
    for (const c of r.installments) L.push(`  ${c.number}. ${c.due} — ${m(c.amount)}`);
  }
  if (r.vendor) L.push(`${t('rc.vendor')}: ${r.vendor}`);
  L.push('');
  L.push(t('rc.thanks'));
  return L.join('\n');
}

/** Ticket de 80 mm listo para imprimir (también sale bien en hoja A4) */
export function receiptHtml(r: Receipt, t: T, lang: string): string {
  const m = (n: number) => money(Number(n), r.currency, lang);
  const rows = r.items.map((i) =>
    `<tr><td>${esc(qty(i.qty))} × ${esc(i.description)}${i.warranty ? `<br><span class="s">${esc(t('units.warrantyUntil', { date: dayLabel(i.warranty, lang) }))}</span>` : ''}${i.rx ? `<br><span class="s">℞ ${esc(t('rx.line', { no: i.rx.no, doctor: i.rx.doctor }))}</span>` : ''}</td><td class="r">${esc(m(i.total))}</td></tr>`).join('');
  const inst = r.condition === 'credit' && r.installments.length
    ? `<p class="c">📅 ${esc(t('rc.credit'))}</p><table>${r.installments.map((c) =>
      `<tr><td>${c.number}. ${esc(c.due)}</td><td class="r">${esc(m(c.amount))}</td></tr>`).join('')}</table>` : '';
  return page(`${t('rc.title')} ${receiptNo('V', r.receipt_no, r.id)}`, `
<h1>${esc(r.company?.name ?? '')}</h1>
${r.company?.tax_id ? `<p class="c">NIT/ID: ${esc(r.company.tax_id)}</p>` : ''}
${r.branch ? `<p class="c">${esc([r.branch.name, r.branch.address].filter(Boolean).join(' · '))}</p>` : ''}
<hr><p>${esc(t('rc.no'))} <b>${esc(receiptNo('V', r.receipt_no, r.id))}</b></p>
${r.invoice ? `<p>${esc(t('rc.invoice'))} <b>${esc(r.invoice.no)}</b></p>` : ''}<p>${esc(when(r, lang))}</p>
${r.customer ? `<p>${esc(t('rc.customer'))}: ${esc(r.customer)}</p>` : ''}
${r.status === 'cancelled' ? `<div class="v">${esc(t('rc.voided'))}</div>` : ''}
<hr><table>${rows}</table>
${r.tip && Number(r.tip) > 0 ? `<table><tr><td>${esc(t('rc.tip'))}</td><td class="r">${esc(m(r.tip))}</td></tr></table>` : ''}
<hr><table class="tot"><tr><td>${esc(t('rc.total'))}</td><td class="r">${esc(m(r.total))}</td></tr></table>
${inst}
${r.vendor ? `<p>${esc(t('rc.vendor'))}: ${esc(r.vendor)}</p>` : ''}
<hr><p class="c">${esc(t('rc.thanks'))}</p>${r.invoice ? '' : `<p class="s">${esc(t('rc.notFiscal'))}</p>`}`);
}

/** Cotización: precios ofrecidos al cliente hasta una fecha; no es una venta */
export type QuoteReceipt = {
  id: string; number: number; at: string; valid_until: string; currency: string; total: number; notes: string | null; status: string;
  company: { name: string; tax_id: string | null } | null;
  branch: { name: string; address: string | null; timezone: string } | null;
  customer: string | null; vendor: string | null;
  items: { description: string; qty: number; price: number; total: number }[];
};

export function quoteReceiptText(r: QuoteReceipt, t: T, lang: string): string {
  const m = (n: number) => money(Number(n), r.currency, lang);
  const L: string[] = [];
  L.push(`*${r.company?.name ?? ''}*`);
  if (r.company?.tax_id) L.push(`NIT/ID: ${r.company.tax_id}`);
  if (r.branch) L.push([r.branch.name, r.branch.address].filter(Boolean).join(' · '));
  L.push(`*${t('quote.title')} ${receiptNo('COT', r.number, r.id)}* · ${when(r, lang)}`);
  if (r.status === 'cancelled') L.push(`⚠️ ${t('quote.cancelled')}`);
  if (r.customer) L.push(`${t('rc.customer')}: ${r.customer}`);
  L.push('');
  for (const i of r.items) L.push(`${qty(i.qty)} × ${i.description} (${m(i.price)}) — ${m(i.total)}`);
  L.push('');
  L.push(`*${t('rc.total')}: ${m(r.total)}*`);
  L.push(t('quote.validUntil', { date: dayLabel(r.valid_until, lang) }));
  if (r.notes) L.push(r.notes);
  if (r.vendor) L.push(`${t('rc.vendor')}: ${r.vendor}`);
  return L.join('\n');
}

export function quoteReceiptHtml(r: QuoteReceipt, t: T, lang: string): string {
  const m = (n: number) => money(Number(n), r.currency, lang);
  const no = receiptNo('COT', r.number, r.id);
  const rows = r.items.map((i) =>
    `<tr><td>${esc(qty(i.qty))} × ${esc(i.description)}<br><span class="s">${esc(m(i.price))}</span></td><td class="r">${esc(m(i.total))}</td></tr>`).join('');
  return page(`${t('quote.title')} ${no}`, `
<h1>${esc(r.company?.name ?? '')}</h1>
${r.company?.tax_id ? `<p class="c">NIT/ID: ${esc(r.company.tax_id)}</p>` : ''}
${r.branch ? `<p class="c">${esc([r.branch.name, r.branch.address].filter(Boolean).join(' · '))}</p>` : ''}
<hr><p>${esc(t('quote.title'))} <b>${esc(no)}</b></p><p>${esc(when(r, lang))}</p>
${r.customer ? `<p>${esc(t('rc.customer'))}: ${esc(r.customer)}</p>` : ''}
${r.status === 'cancelled' ? `<div class="v">${esc(t('quote.cancelled'))}</div>` : ''}
<hr><table>${rows}</table>
<hr><table class="tot"><tr><td>${esc(t('rc.total'))}</td><td class="r">${esc(m(r.total))}</td></tr></table>
<p><b>${esc(t('quote.validUntil', { date: dayLabel(r.valid_until, lang) }))}</b></p>
${r.notes ? `<p>${esc(r.notes)}</p>` : ''}
${r.vendor ? `<p>${esc(t('rc.vendor'))}: ${esc(r.vendor)}</p>` : ''}
<hr><p class="s">${esc(t('quote.notSale'))}</p>`);
}

/** Hoja del ticket de 80 mm (también sale bien en A4) */
function page(title: string, body: string): string {
  return `<!doctype html><html><head><meta charset="utf-8"><title>${esc(title)}</title>
<style>@page{size:80mm auto;margin:4mm}*{box-sizing:border-box}body{font:12px/1.35 system-ui,sans-serif;margin:0;color:#000;width:72mm}
h1{font-size:15px;margin:0 0 2px;text-align:center}p{margin:2px 0}.c{text-align:center}.r{text-align:right;white-space:nowrap;padding-left:6px}
table{width:100%;border-collapse:collapse}td{padding:2px 0;vertical-align:top}hr{border:0;border-top:1px dashed #000;margin:6px 0}
.tot td{font-size:15px;font-weight:700;padding-top:4px}.v{font-size:16px;font-weight:700;text-align:center;border:2px solid #000;margin:6px 0;padding:3px}.s{font-size:10px;text-align:center}</style></head><body>${body}</body></html>`;
}

/** Texto del aplicado: venta y cuota que cubrió el cobro */
function appliedLabel(a: PaymentReceipt['applied'][number], t: T) {
  return a.sale ? t('rc.appliedSale', { sale: receiptNo('V', a.sale, ''), n: a.number }) : t('rc.appliedInst', { n: a.number });
}

/** Texto plano del recibo de cobro (para WhatsApp o el portapapeles) */
export function paymentReceiptText(r: PaymentReceipt, t: T, lang: string): string {
  const m = (n: number) => money(Number(n), r.currency, lang);
  const L: string[] = [];
  L.push(`*${r.company?.name ?? ''}*`);
  if (r.company?.tax_id) L.push(`NIT/ID: ${r.company.tax_id}`);
  if (r.branch) L.push([r.branch.name, r.branch.address].filter(Boolean).join(' · '));
  L.push(`${t('rc.payTitle')} ${t('rc.no')} ${receiptNo('C', r.receipt_no, r.id)} · ${when(r, lang)}`);
  if (r.voided) L.push(`⚠️ ${t('rc.payVoided')}`);
  if (r.customer) L.push(`${t('rc.customer')}: ${r.customer}`);
  L.push('');
  L.push(`*${t('rc.received')}: ${m(r.amount)}*`);
  L.push(`${t('rc.method')}: ${t(`cash.m.${r.method}` as DictKey)}`);
  for (const a of r.applied) L.push(`  ${appliedLabel(a, t)} — ${m(a.amount)}`);
  if (r.balance != null) L.push(`${t('rc.balance')}: ${m(r.balance)}`);
  if (r.collector) L.push(`${t('rc.collector')}: ${r.collector}`);
  L.push('');
  L.push(t('rc.payThanks'));
  return L.join('\n');
}

/** Recibo de cobro en ticket de 80 mm */
export function paymentReceiptHtml(r: PaymentReceipt, t: T, lang: string): string {
  const m = (n: number) => money(Number(n), r.currency, lang);
  const rows = r.applied.map((a) => `<tr><td>${esc(appliedLabel(a, t))}</td><td class="r">${esc(m(a.amount))}</td></tr>`).join('');
  return page(`${t('rc.payTitle')} ${receiptNo('C', r.receipt_no, r.id)}`, `
<h1>${esc(r.company?.name ?? '')}</h1>
${r.company?.tax_id ? `<p class="c">NIT/ID: ${esc(r.company.tax_id)}</p>` : ''}
${r.branch ? `<p class="c">${esc([r.branch.name, r.branch.address].filter(Boolean).join(' · '))}</p>` : ''}
<hr><p class="c"><b>${esc(t('rc.payTitle'))}</b></p><p>${esc(t('rc.no'))} <b>${esc(receiptNo('C', r.receipt_no, r.id))}</b></p><p>${esc(when(r, lang))}</p>
${r.customer ? `<p>${esc(t('rc.customer'))}: ${esc(r.customer)}</p>` : ''}
${r.voided ? `<div class="v">${esc(t('rc.payVoided'))}</div>` : ''}
<hr><table class="tot"><tr><td>${esc(t('rc.received'))}</td><td class="r">${esc(m(r.amount))}</td></tr></table>
<p>${esc(t('rc.method'))}: ${esc(t(`cash.m.${r.method}` as DictKey))}</p>
${rows ? `<hr><table>${rows}</table>` : ''}
${r.balance != null ? `<table><tr><td>${esc(t('rc.balance'))}</td><td class="r">${esc(m(r.balance))}</td></tr></table>` : ''}
${r.collector ? `<p>${esc(t('rc.collector'))}: ${esc(r.collector)}</p>` : ''}
<hr><p class="c">${esc(t('rc.payThanks'))}</p><p class="s">${esc(t('rc.notFiscal'))}</p>`);
}

/** Recibo de un pago de la suscripción a Veltrix (lo emite Veltrix a la cuenta) */
export type SubscriptionReceipt = {
  id: string; receipt_no: number; at: string; account: string; owner: string | null;
  kind: 'period' | 'extra_routes'; plan: string | null; routes: number | null; months: number | null;
  period_start: string | null; period_end: string | null;
  currency: string; amount: number; method: string; voided: boolean;
};

const SUB_METHOD: Record<string, DictKey> = {
  cash: 'cash.m.cash', qr: 'cash.m.qr_transfer', transfer: 'cash.m.qr_transfer',
  card: 'cash.m.card', paddle: 'cash.m.card', lemonsqueezy: 'cash.m.card',
};

/** Qué se pagó: rutas extra, o el periodo con su plan o sus rutas de cobranza */
function subscriptionLines(r: SubscriptionReceipt, t: T, lang: string): string[] {
  const L = [r.kind === 'extra_routes' ? t('rc.subExtraRoutes', { n: r.routes ?? 0 })
    : [r.plan ? t('rc.subPlan', { plan: r.plan }) : r.routes ? t('rc.subRoutes', { n: r.routes }) : t('rc.subItem'),
       r.months ? t('rc.subMonths', { n: r.months }) : ''].filter(Boolean).join(' · ')];
  if (r.period_start && r.period_end) L.push(t('rc.subPeriod', { from: dayLabel(r.period_start, lang), to: dayLabel(r.period_end, lang) }));
  return L;
}

function subWhen(r: SubscriptionReceipt, lang: string) {
  try { return new Date(r.at).toLocaleString(lang, { dateStyle: 'short', timeStyle: 'short' }); }
  catch { return r.at.slice(0, 16).replace('T', ' '); }
}

/** Texto plano del recibo de suscripción (para WhatsApp o el portapapeles) */
export function subscriptionReceiptText(r: SubscriptionReceipt, t: T, lang: string): string {
  const L: string[] = ['*Veltrix*', `${t('rc.subTitle')} ${t('rc.no')} ${receiptNo('S', r.receipt_no, r.id)} · ${subWhen(r, lang)}`];
  if (r.voided) L.push(`⚠️ ${t('rc.payVoided')}`);
  L.push(`${t('rc.subAccount')}: ${r.account}`);
  if (r.owner) L.push(r.owner);
  L.push('', ...subscriptionLines(r, t, lang), '');
  L.push(`*${t('rc.received')}: ${money(Number(r.amount), r.currency, lang)}*`);
  L.push(`${t('rc.method')}: ${t(SUB_METHOD[r.method] ?? 'rc.subOther')}`);
  L.push('', t('rc.payThanks'));
  return L.join('\n');
}

/** Recibo de suscripción en ticket de 80 mm (también sale bien en A4) */
export function subscriptionReceiptHtml(r: SubscriptionReceipt, t: T, lang: string): string {
  const no = receiptNo('S', r.receipt_no, r.id);
  return page(`${t('rc.subTitle')} ${no}`, `
<h1>Veltrix</h1><p class="c">veltrixsystem.app</p>
<hr><p class="c"><b>${esc(t('rc.subTitle'))}</b></p><p>${esc(t('rc.no'))} <b>${esc(no)}</b></p><p>${esc(subWhen(r, lang))}</p>
<p>${esc(t('rc.subAccount'))}: ${esc(r.account)}</p>${r.owner ? `<p>${esc(r.owner)}</p>` : ''}
${r.voided ? `<div class="v">${esc(t('rc.payVoided'))}</div>` : ''}
<hr>${subscriptionLines(r, t, lang).map((l) => `<p>${esc(l)}</p>`).join('')}
<hr><table class="tot"><tr><td>${esc(t('rc.received'))}</td><td class="r">${esc(money(Number(r.amount), r.currency, lang))}</td></tr></table>
<p>${esc(t('rc.method'))}: ${esc(t(SUB_METHOD[r.method] ?? 'rc.subOther'))}</p>
<hr><p class="c">${esc(t('rc.payThanks'))}</p><p class="s">${esc(t('rc.notFiscal'))}</p>`);
}

/** Imprime sin abrir ventanas nuevas (no lo bloquea el navegador) */
export function printReceipt(html: string) {
  const f = document.createElement('iframe');
  f.setAttribute('aria-hidden', 'true');
  f.style.cssText = 'position:fixed;right:0;bottom:0;width:0;height:0;border:0';
  document.body.appendChild(f);
  const d = f.contentDocument;
  const w = f.contentWindow;
  if (!d || !w) { f.remove(); return; }
  d.open(); d.write(html); d.close();
  setTimeout(() => { w.focus(); w.print(); setTimeout(() => f.remove(), 60_000); }, 300);
}
