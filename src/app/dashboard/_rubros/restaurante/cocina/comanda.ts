import type { DictKey } from '../../../../i18n/es';

/** Comanda de cocina: orden de los platos, encabezado del pedido e impresión en ticket de 80 mm. */

export type KItem = { item_id: string; order_id: string; order_type: string; table_name: string | null; description: string; qty: number; notes: string | null; modifiers: string | null; kitchen_status: 'pending' | 'preparing' | 'ready' | 'cancelled'; created_at: string; sku?: string | null; station?: string | null; ticket_no?: number | null; course?: number | null; waiter?: string | null; guests?: number | null; order_notes?: string | null; order_at?: string; cancelled_at?: string | null };

/** Comanda ordenada: por tiempo (entrada, fondo, postre), luego cocina antes que bar, y en el orden en que llegó */
export const kitchenSort = (g: KItem[]) => g.map((it, i) => ({ it, i }))
  .sort((a, b) => (a.it.course ?? 0) - (b.it.course ?? 0) || Number(a.it.station === 'bar') - Number(b.it.station === 'bar') || a.i - b.i)
  .map((x) => x.it);
/** Para llevar o delivery: la cocina lo empaca; en el local se sirve en plato */
export const packs = (it: KItem) => it.order_type === 'takeaway' || it.order_type === 'delivery';
/** Título de la comanda: la mesa, o el N.º de pedido con su tipo */
export const kitchenHead = (it: KItem, t: (k: DictKey) => string) => ({
  title: it.table_name ?? (it.ticket_no ? `#${it.ticket_no}` : t(`rest.type.${it.order_type}` as DictKey)),
  type: t(`rest.type.${it.order_type}` as DictKey),
});

/** Comanda para la impresora de cocina o bar (ticket de 80 mm) */
export function printComanda(g: KItem[], t: (k: DictKey, v?: Record<string, string | number>) => string, lang: string, added = false, voided = false) {
  const esc = (x: string) => x.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c] as string));
  const items = kitchenSort(voided || g.every((i) => i.kitchen_status === 'cancelled') ? g : g.filter((i) => i.kitchen_status !== 'cancelled'));
  const head = kitchenHead(items[0], t);
  const o = items[0];
  const when = new Date().toLocaleString(lang, { hour: '2-digit', minute: '2-digit', day: '2-digit', month: '2-digit' });
  const info = [head.title === head.type ? '' : head.type, o.guests ? `👥 ${o.guests}` : '', o.waiter ? `${o.waiter}` : ''].filter(Boolean).map(esc).join(' · ');
  let course: number | null | undefined;
  const lines = items.map((i) => {
    const sec = i.course && i.course !== course ? `<div class="c">— ${esc(t(`crs.c${i.course}` as DictKey).toUpperCase())} —</div>` : '';
    course = i.course;
    const note = [i.modifiers, i.notes].filter(Boolean).join(' · ');
    return `${sec}<div class="l"><span class="q">${Number(i.qty)}</span><span class="d">${esc(i.description.toUpperCase())}${note ? `<span class="n">* ${esc(note)}</span>` : ''}</span></div>`;
  }).join('');
  const units = items.reduce((n, i) => n + Number(i.qty), 0);
  const f = document.createElement('iframe');
  f.setAttribute('aria-hidden', 'true');
  f.style.cssText = 'position:fixed;width:0;height:0;border:0;right:0;bottom:0';
  document.body.appendChild(f);
  const d = f.contentDocument;
  if (!d || !f.contentWindow) { f.remove(); return; }
  d.open();
  d.write(`<!doctype html><html><head><meta charset="utf-8"><title>${esc(head.title)}</title><style>
@page{size:80mm auto;margin:3mm}*{box-sizing:border-box}body{margin:0;font-family:ui-monospace,Menlo,Consolas,monospace;font-size:14px;color:#000}
.t{font-size:26px;font-weight:900;text-align:center;letter-spacing:1px;margin:0}.k{text-align:center;font-weight:700;font-size:12px;margin:2px 0 0}
.a{display:block;text-align:center;font-weight:900;border:2px solid #000;padding:2px;margin:4px 0}.i{text-align:center;font-size:13px;margin:2px 0}
hr{border:0;border-top:1px dashed #000;margin:6px 0}.c{text-align:center;font-weight:800;font-size:12px;margin:8px 0 2px}
.l{display:flex;gap:8px;margin:5px 0;align-items:flex-start}.q{min-width:28px;font-size:18px;font-weight:900;text-align:right}.d{flex:1;font-size:15px;font-weight:800}
.n{display:block;font-size:13px;font-weight:600;margin-top:1px}.o{border:1px solid #000;padding:4px;font-weight:700;margin:6px 0}.f{display:flex;justify-content:space-between;font-size:12px}
</style></head><body>
<p class="k">${esc(t('cmd.title').toUpperCase())}</p><p class="t">${esc(head.title)}</p>${voided ? `<span class="a" style="font-size:20px">*** ${esc(t('cmd.voided').toUpperCase())} ***</span>` : `<span class="a">${packs(o) ? `*** ${esc(t('cmd.pack').toUpperCase())} ***` : esc(t('cmd.serve').toUpperCase())}</span>`}${added ? `<span class="a">${esc(t('cmd.added').toUpperCase())}</span>` : ''}
${info ? `<p class="i">${info}</p>` : ''}<p class="i">${esc(when)}</p><hr>${lines}<hr>
${o.order_notes ? `<div class="o">${esc(o.order_notes)}</div>` : ''}<div class="f"><span>${esc(t('cmd.units', { n: units }))}</span><span>#${esc(o.order_id.slice(0, 6).toUpperCase())}</span></div>
</body></html>`);
  d.close();
  setTimeout(() => { f.contentWindow?.focus(); f.contentWindow?.print(); setTimeout(() => f.remove(), 2000); }, 50);
}
