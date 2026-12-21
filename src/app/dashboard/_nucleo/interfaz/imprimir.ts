/** Hojas para imprimir que arma el propio sistema (QR de mesas y habitaciones, cartel de la tienda, etiquetas):
 *  una ventana con su HTML que se imprime sola al cargar.
 *  La ventana se abre con el toque (antes de esperar nada, así el navegador no la bloquea) y después se llena. */

/** Escapa texto para meterlo en el HTML de la hoja */
export const escHtml = (x: string) => x.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]!));

/** Abre la ventana vacía (llamar directo en el toque, antes de cualquier await) */
export const openPrintWindow = (width: number, height: number) => window.open('', '_blank', `width=${width},height=${height}`);

/** Llena la ventana con la hoja (title ya escapado o texto simple) y la imprime al cargar */
export function writePrintWindow(w: Window, { title, css, body, delay = 300 }: { title: string; css: string; body: string; delay?: number }) {
  w.document.write(`<!doctype html><html><head><meta charset="utf-8"><title>${escHtml(title)}</title>
<style>${css}</style></head><body>
${body}<script>window.onload=()=>setTimeout(()=>window.print(),${delay})</script></body></html>`);
  w.document.close();
}
