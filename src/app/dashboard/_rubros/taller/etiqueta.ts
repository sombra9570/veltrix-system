import type { DictKey } from '../../../i18n/es';
import { escHtml as esc, openPrintWindow, writePrintWindow } from '../../_nucleo/interfaz/imprimir';
import type { Detail } from './tipos';

type T = (k: DictKey, v?: Record<string, string | number>) => string;

/** Enlace del QR de la etiqueta: abre la orden en la pantalla del taller de quien la escanea (con su sesión y sus permisos) */
export const labelLink = (id: string) => `${window.location.origin}/dashboard/ot/${id}`;

/** Etiqueta del equipo (o de la llave del vehículo): N.º de orden, QR que abre la orden, cliente, equipo, falla y fechas.
 *  Con la ubicación del equipo en el local (estante, caja), si se anotó. Ancho de 58 mm: sale en impresoras de etiquetas y en las térmicas de recibos. No lleva la clave del equipo ni precios. */
export async function printLabel(d: Detail, t: T, lang: string) {
  const w = openPrintWindow(420, 600); // se abre con el toque, antes de esperar el QR
  if (!w) return;
  const Q = await import('qrcode');
  const qr = await Q.toDataURL(labelLink(d.id), { width: 300, margin: 1, errorCorrectionLevel: 'M' });
  const a = d.asset;
  const asset = a ? [a.brand, a.model].filter(Boolean).join(' ') || t(`shop.k.${a.kind}` as DictKey) : '';
  const day = (s: string) => new Date(s).toLocaleDateString(lang, { day: '2-digit', month: '2-digit', year: '2-digit' });
  const row = (label: string, value: string | null | undefined) => (value ? `<p><b>${esc(label)}:</b> ${esc(value)}</p>` : '');
  writePrintWindow(w, {
    title: `${t('lbl.title')} ${d.id.slice(0, 8).toUpperCase()}`,
    css: `@page{size:58mm auto;margin:2mm}body{font-family:system-ui,sans-serif;margin:0;color:#000}
.e{width:54mm}.top{display:flex;gap:2mm;align-items:center}.top img{width:20mm;height:20mm}
.no{font:800 15px ui-monospace,monospace;letter-spacing:.5px}.cu{font-weight:700;font-size:12px;margin-top:1mm}
p{margin:.6mm 0;font-size:10px;line-height:1.25;word-break:break-word}.id{font:700 11px ui-monospace,monospace}.lo{font-weight:800;font-size:12px;margin-top:.5mm}`,
    body: `<div class="e"><div class="top"><img src="${qr}" alt="QR"><div>
<div class="no">${esc(t('rc.no'))} ${esc(d.id.slice(0, 8).toUpperCase())}</div>
<div class="cu">${esc(d.customer.name)}</div>${d.location ? `<div class="lo">📍 ${esc(d.location)}</div>` : ''}${d.customer.phone ? `<p>${esc(d.customer.phone)}</p>` : ''}</div></div>
${asset ? `<p><b>${esc(asset)}</b>${a?.color ? ` · ${esc(a.color)}` : ''}</p>` : ''}${a?.identifier ? `<p class="id">${esc(a.identifier)}</p>` : ''}
${row(t('lbl.problem'), d.problem.length > 90 ? `${d.problem.slice(0, 90)}…` : d.problem)}
${row(t('lbl.in'), day(d.received_at))}${row(t('lbl.due'), d.promised_at ? day(d.promised_at) : null)}
${row(t('lbl.acc'), d.accessories)}</div>`,
  });
}
