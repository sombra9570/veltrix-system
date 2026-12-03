'use client';
import { useEffect } from 'react';

/**
 * Guardia de toda la app (pantallas actuales y futuras): ninguna cifra, título, botón o texto en negrita
 * se parte a la mitad de una palabra ("100,00 B / OB"). Si una palabra no cabe en su espacio,
 * la letra de ese elemento se achica lo justo para que entre. Correos y enlaces largos sí pueden cortarse.
 */
const SEL = [
  '[class*="text-lg"]', '[class*="text-xl"]', '[class*="text-2xl"]', '[class*="text-3xl"]', '[class*="text-4xl"]', '[class*="text-5xl"]',
  '.font-bold', '.font-extrabold', '.font-black', 'b', 'strong', 'h1', 'h2', 'h3', 'button', 'button > span',
].join(',');
const MIN = 11;

/** ¿Alguna palabra de este elemento (solo su propio texto) quedó partida entre dos líneas? */
function broken(el: HTMLElement) {
  for (const n of el.childNodes) {
    if (n.nodeType !== 3) continue;
    const txt = n.textContent ?? '';
    const re = /\S{2,}/g;
    let m: RegExpExecArray | null;
    while ((m = re.exec(txt))) {
      const w = m[0];
      if (w.length > 24 || w.includes('@') || w.includes('/')) continue;
      const r = document.createRange();
      r.setStart(n, m.index); r.setEnd(n, m.index + w.length);
      const rects = r.getClientRects();
      if (rects.length > 1) {
        const top = Math.round(rects[0].top);
        for (let i = 1; i < rects.length; i++) if (rects[i].width > 0 && Math.abs(Math.round(rects[i].top) - top) > 2) return true;
      }
    }
  }
  return false;
}

function fit(el: HTMLElement) {
  if (el.closest('svg, [data-no-fit]') || !el.isConnected || el.getClientRects().length === 0) return;
  // Si ya se achicó antes, se prueba de nuevo desde su tamaño normal (el valor o el ancho pudieron cambiar)
  if (el.dataset.vxFit) { el.style.fontSize = ''; delete el.dataset.vxFit; }
  if (!broken(el)) return;
  let size = parseFloat(getComputedStyle(el).fontSize);
  while (size > MIN && broken(el)) {
    size -= 1;
    el.style.fontSize = `${size}px`;
    el.dataset.vxFit = '1';
  }
}

/** Los elementos a revisar dentro de una parte de la pantalla (ella misma y lo que contiene) */
function collect(root: Node, into: Set<HTMLElement>) {
  const el = root.nodeType === 1 ? (root as HTMLElement) : root.parentElement;
  if (!el) return;
  if (el.matches(SEL)) into.add(el);
  // Un texto que cambió dentro de una cifra: se revisa la cifra que lo contiene
  const host = el.closest<HTMLElement>(SEL);
  if (host) into.add(host);
  if (root.nodeType === 1) for (const x of el.querySelectorAll<HTMLElement>(SEL)) into.add(x);
}

export function FitGuard() {
  useEffect(() => {
    let raf = 0;
    const pending = new Set<HTMLElement>();
    let all = true;
    const flush = () => {
      raf = 0;
      if (all) { all = false; pending.clear(); for (const x of document.querySelectorAll<HTMLElement>(SEL)) fit(x); return; }
      const list = [...pending];
      pending.clear();
      for (const x of list) fit(x);
    };
    const schedule = () => { if (!raf) raf = requestAnimationFrame(flush); };
    schedule();
    // Solo se revisa lo que cambió (llegan datos, otra pantalla); al cambiar el tamaño (girar el celular), todo
    const mo = new MutationObserver((recs) => {
      for (const r of recs) {
        if (r.type === 'characterData') collect(r.target, pending);
        else r.addedNodes.forEach((n) => collect(n, pending));
      }
      if (pending.size) schedule();
    });
    mo.observe(document.body, { childList: true, subtree: true, characterData: true });
    const onResize = () => { all = true; schedule(); };
    window.addEventListener('resize', onResize);
    document.fonts?.ready.then(onResize).catch(() => undefined);
    return () => { if (raf) cancelAnimationFrame(raf); mo.disconnect(); window.removeEventListener('resize', onResize); };
  }, []);
  return null;
}
