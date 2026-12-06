'use client';
/* ------------------------------------------------------------------
 * Enlaces para compartir y copiar en toda la app.
 *  - publicUrl: en producción los enlaces se arman con veltrixsystem.app (el dominio de la marca);
 *    en pruebas locales se usa la dirección de la página.
 *  - copyText: copia de verdad en cualquier navegador; si el navegador no deja usar el portapapeles
 *    moderno, copia con el método clásico. Devuelve false si no se pudo (la pantalla muestra el enlace seleccionado).
 * ------------------------------------------------------------------ */
export const PUBLIC_HOST = 'https://veltrixsystem.app';

export function publicUrl(path: string): string {
  if (typeof window === 'undefined') return `${PUBLIC_HOST}${path}`;
  const h = window.location.hostname;
  return h === 'veltrixsystem.app' || h.endsWith('.veltrixsystem.app') ? `${PUBLIC_HOST}${path}` : `${window.location.origin}${path}`;
}

export async function copyText(text: string): Promise<boolean> {
  try {
    if (navigator.clipboard && window.isSecureContext) {
      await navigator.clipboard.writeText(text);
      return true;
    }
  } catch { /* se intenta con el método clásico */ }
  try {
    const ta = document.createElement('textarea');
    ta.value = text;
    ta.setAttribute('readonly', '');
    ta.style.cssText = 'position:fixed;top:0;left:0;width:1px;height:1px;opacity:0';
    document.body.appendChild(ta);
    ta.select();
    ta.setSelectionRange(0, text.length);
    const ok = document.execCommand('copy');
    ta.remove();
    return ok;
  } catch { return false; }
}
