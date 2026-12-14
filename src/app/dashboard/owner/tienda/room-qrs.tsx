'use client';
import { useState } from 'react';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { downloadQr } from '../../_nucleo/interfaz/qr-image';
import { enlaceHabitacion } from '../../../tienda/habitacion';

/** "101-110, 205" → ['101', …, '110', '205'] (hasta 200 habitaciones) */
export function parseRooms(text: string): string[] {
  const out: string[] = [];
  for (const part of text.split(/[,;\n]+/)) {
    const p = part.trim();
    if (!p) continue;
    const r = /^(\d{1,5})\s*-\s*(\d{1,5})$/.exec(p);
    if (r) {
      const a = Number(r[1]); const b = Number(r[2]);
      if (b >= a && b - a < 200) for (let n = a; n <= b; n++) out.push(String(n));
    } else out.push(p.replace(/[^\w -]/g, '').slice(0, 20));
  }
  return [...new Set(out.filter(Boolean))].slice(0, 200);
}

/** Hotel con servicio a la habitación: QR por habitación (ya trae el número) además del QR general (el cliente escribe el suyo) */
export function RoomQrs({ link, storeName }: { link: string; storeName: string }) {
  const { t } = useT();
  const [text, setText] = useState('');
  const rooms = parseRooms(text);
  const url = (n: string) => enlaceHabitacion(link, n);

  const print = async () => {
    const w = window.open('', '_blank', 'width=800,height=900');
    if (!w || rooms.length === 0) return;
    const Q = await import('qrcode');
    const esc = (x: string) => x.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]!));
    const cards = await Promise.all(rooms.map(async (n) => {
      const src = await Q.toDataURL(url(n), { width: 400, margin: 2, errorCorrectionLevel: 'M' });
      return `<div class="c"><img src="${src}" alt="QR"><b>${esc(t('rs.roomLabel'))} ${esc(n)}</b></div>`;
    }));
    w.document.write(`<!doctype html><html><head><meta charset="utf-8"><title>${esc(storeName)}</title>
<style>body{font-family:system-ui,sans-serif;margin:16px}h1{font-size:18px;margin:0 0 12px}
.g{display:grid;grid-template-columns:repeat(3,1fr);gap:12px}.c{border:1px dashed #94a3b8;border-radius:12px;padding:10px;text-align:center;break-inside:avoid}
.c img{width:100%;max-width:200px}.c b{display:block;font-size:18px;margin-top:4px}@media print{h1{display:none}}</style></head><body>
<h1>${esc(storeName)}</h1><div class="g">${cards.join('')}</div><script>window.onload=()=>setTimeout(()=>window.print(),300)</script></body></html>`);
    w.document.close();
  };

  return (
    <div className="space-y-2 border-t border-slate-200 pt-3 dark:border-slate-800">
      <h3 className="text-sm font-bold">🛎️ {t('rs.qrTitle')}</h3>
      <p className={`text-xs ${ui.muted}`}>{t('rs.qrHint')}</p>
      <input value={text} onChange={(e) => setText(e.target.value)} placeholder={t('rs.qrRooms')} aria-label={t('rs.qrRooms')} className={ui.input} />
      <div className="grid grid-cols-2 gap-2">
        <button type="button" disabled={rooms.length !== 1} onClick={() => void downloadQr(url(rooms[0]), `${t('rs.roomLabel')} ${rooms[0]}`, `qr-hab-${rooms[0]}`)} className={`${ui.btnGhost} cursor-pointer`}>⬇️ {t('store.qrDownload')}</button>
        <button type="button" disabled={rooms.length === 0} onClick={() => void print()} className={`${ui.btnGhost} cursor-pointer`}>🖨️ {t('store.qrPrint')}{rooms.length > 1 ? ` (${rooms.length})` : ''}</button>
      </div>
    </div>
  );
}
