/*
 * Auditoría de fluidez de pantallas de Veltrix.
 *
 * Uso: abrir la app con sesión iniciada (del rol que se quiera revisar), poner el navegador en tamaño celular
 * (por ejemplo 360 × 780 y también 320 × 640), abrir la consola y pegar este archivo completo. Recorre todas
 * las pantallas del menú de ese rol, una por una, sin recargar (como lo hace una persona) y al final muestra
 * una tabla. También se puede llamar con una lista propia: vxAuditar(['/dashboard/owner', '/dashboard/owner/rutas']).
 *
 * Qué mide en cada pantalla (límite para aprobar):
 *   salto  — cuánto se mueve lo que ya se veía mientras carga (CLS). Debe ser < 0.05
 *   lados  — píxeles que la pantalla se sale hacia los lados. Debe ser 0
 *   cortados — botones, textos o bloques que quedan recortados por el borde de su tarjeta. Ninguno
 *   partidas — palabras o cifras cortadas a la mitad entre dos líneas. Ninguna
 *   pixeladas — imágenes mostradas más grandes que su resolución real. Ninguna
 *   errores — errores en la consola. Ninguno
 *   pausa  — tarea más larga del navegador en ms (la pantalla no responde mientras dura). Debe ser < 200
 */
(() => {
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  const errores = [];
  if (!window.__vxErrHook) {
    window.__vxErrHook = true;
    const ce = console.error;
    console.error = (...a) => { errores.push(location.pathname + ' ' + a.map(String).join(' ').slice(0, 160)); ce(...a); };
    window.addEventListener('error', (e) => errores.push(location.pathname + ' ' + e.message));
    window.addEventListener('unhandledrejection', (e) => errores.push(location.pathname + ' ' + (e.reason?.message || e.reason)));
  }

  function revisar() {
    const out = { lados: Math.max(0, document.documentElement.scrollWidth - innerWidth), partidas: [], pixeladas: [], cortados: [] };
    // Elementos que se salen de la tarjeta o caja que los recorta (overflow oculto): quedan cortados y no se pueden ver
    for (const el of document.querySelectorAll('main *, body > div *')) {
      if (out.cortados.length >= 8) break;
      const r = el.getBoundingClientRect();
      if (!r.width || !r.height) continue;
      const cs = getComputedStyle(el);
      if (cs.position === 'fixed' || cs.textOverflow === 'ellipsis') continue;
      let p = el.parentElement;
      while (p && p !== document.body) {
        const ps = getComputedStyle(p);
        if (/(auto|scroll)/.test(ps.overflowX)) { p = null; break; }
        if (/(hidden|clip)/.test(ps.overflowX)) break;
        p = p.parentElement;
      }
      if (!p || p === document.body) continue;
      const b = p.getBoundingClientRect();
      if (r.left < b.left - 1 || r.right > b.right + 1) {
        const txt = (el.textContent || '').trim().slice(0, 25);
        if (txt && !out.cortados.includes(txt)) out.cortados.push(txt);
      }
    }
    // Botones y pestañas con su texto cortado con "…": no se alcanza a leer qué hacen
    for (const el of document.querySelectorAll('button, nav a, [role="tab"]')) {
      for (const x of [el, ...el.querySelectorAll('*')]) {
        const cs = getComputedStyle(x);
        if (cs.textOverflow === 'ellipsis' && x.scrollWidth > x.clientWidth + 1 && x.getClientRects().length) {
          const txt = (x.textContent || '').trim().slice(0, 25);
          if (txt && !out.cortados.includes(txt)) out.cortados.push(txt + '…');
        }
      }
    }
    const tw = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    const vistos = new Set();
    let n;
    while ((n = tw.nextNode())) {
      const txt = n.textContent;
      const pe = n.parentElement;
      if (!txt || !txt.trim() || !pe || pe.closest('script,style,svg') || !pe.getClientRects().length) continue;
      const re = /\S{2,}/g;
      let m;
      while ((m = re.exec(txt))) {
        if (m[0].length > 24 || /[@/]/.test(m[0])) continue;
        const rg = document.createRange();
        rg.setStart(n, m.index); rg.setEnd(n, m.index + m[0].length);
        const rects = [...rg.getClientRects()].filter((x) => x.width > 0);
        if (rects.length > 1 && new Set(rects.map((x) => Math.round(x.top))).size > 1 && !vistos.has(m[0])) { vistos.add(m[0]); out.partidas.push(m[0]); }
      }
    }
    for (const img of document.images) {
      const r = img.getBoundingClientRect();
      if (r.width && img.naturalWidth && img.naturalWidth < r.width * devicePixelRatio * 0.75) out.pixeladas.push(img.src.slice(-50));
    }
    return out;
  }

  async function rutasDelMenu() {
    const boton = document.querySelector('header button[aria-label]');
    boton?.click();
    await wait(400);
    const rutas = [...new Set([...document.querySelectorAll('aside a[href^="/dashboard"]')].map((a) => a.getAttribute('href')))];
    document.querySelector('.fixed.inset-x-0.top-0.z-40 .absolute.inset-0')?.click();
    return rutas;
  }

  window.vxAuditar = async (rutas) => {
    rutas = rutas ?? (await rutasDelMenu());
    const filas = [];
    for (const ruta of rutas) {
      let salto = 0, pausa = 0;
      const po = new PerformanceObserver((l) => { for (const e of l.getEntries()) if (!e.hadRecentInput) salto += e.value; });
      po.observe({ type: 'layout-shift' });
      const pl = new PerformanceObserver((l) => { for (const e of l.getEntries()) pausa = Math.max(pausa, e.duration); });
      try { pl.observe({ type: 'longtask' }); } catch { /* navegador sin esta medición */ }
      const antes = errores.length;
      window.next?.router?.push(ruta);
      await wait(3000);
      po.disconnect(); pl.disconnect();
      const r = revisar();
      const ok = salto < 0.05 && r.lados === 0 && !r.cortados.length && !r.partidas.length && !r.pixeladas.length && errores.length === antes && pausa < 200;
      filas.push({ pantalla: ruta, ok: ok ? '✅' : '❌', salto: +salto.toFixed(3), lados: r.lados, cortados: r.cortados.join(', '), partidas: r.partidas.join(', '), pixeladas: r.pixeladas.length, errores: errores.length - antes, pausa: Math.round(pausa) });
    }
    window.vxUltimo = filas;
    console.table(filas);
    if (errores.length) console.log('Errores:', errores);
    return filas;
  };

  console.log('Recorriendo las pantallas del menú…');
  window.vxAuditar();
})();
