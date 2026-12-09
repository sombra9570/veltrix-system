'use client';
import { useEffect, useRef, useEffectEvent } from 'react';

/**
 * Botón "atrás" del teléfono para pantallas internas que no son páginas (menú → lista → cliente…).
 * `depth` = cuántos niveles hay abiertos (0 = pantalla principal). Mientras depth > 0 se mantiene una entrada
 * en el historial; al presionar atrás se llama a `goBack` (que sube un nivel) y se vuelve a armar si queda algún nivel.
 * En la pantalla principal (depth 0) atrás/salir funciona como siempre: sale de la página o de la app.
 */
export function useBackButton(depth: number, goBack: () => void) {
  const back = useEffectEvent(goBack); // siempre la versión más reciente
  const has = useRef(false);
  const skip = useRef(0); // retrocesos pedidos por la propia pantalla: su popstate no debe cerrar nada

  useEffect(() => {
    const onPop = () => {
      if (skip.current > 0) { skip.current -= 1; return; }
      if (!has.current) return;
      has.current = false;
      back();
    };
    window.addEventListener('popstate', onPop);
    return () => window.removeEventListener('popstate', onPop);
  }, []);

  useEffect(() => {
    if (depth > 0 && !has.current) {
      window.history.pushState(window.history.state, '');
      has.current = true;
    } else if (depth === 0 && has.current) {
      has.current = false; // la entrada se retira sin disparar goBack
      skip.current += 1;
      window.history.back();
    }
  }, [depth]);
}
