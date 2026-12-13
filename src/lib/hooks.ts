'use client';
import { useEffect, useEffectEvent, useMemo, useState, useSyncExternalStore } from 'react';

/**
 * Ajusta estado propio cuando cambian ciertos valores (otro cliente, otra ruta, otra sucursal…).
 * Corre durante el dibujo, como recomienda React para "ajustar estado cuando cambia una prop":
 * el estado nuevo se ve en ese mismo dibujo, sin un efecto ni un dibujo de más.
 * `alCambiar` solo debe poner estados de este mismo componente.
 */
export function useAlCambiar(valores: readonly unknown[], alCambiar: () => void) {
  const [antes, setAntes] = useState(valores);
  if (valores.length !== antes.length || valores.some((v, i) => !Object.is(v, antes[i]))) {
    setAntes(valores);
    alCambiar();
  }
}

/**
 * Si el equipo tiene señal ahora: arranca con lo que dice el navegador y se sigue al instante
 * (eventos online/offline). Fuera del navegador vale true.
 */
export function useEnLinea(): boolean {
  const [enLinea, setEnLinea] = useState(() => typeof navigator === 'undefined' || navigator.onLine);
  useEffect(() => {
    const on = () => setEnLinea(true);
    const off = () => setEnLinea(false);
    window.addEventListener('online', on);
    window.addEventListener('offline', off);
    return () => { window.removeEventListener('online', on); window.removeEventListener('offline', off); };
  }, []);
  return enLinea;
}

const sinAvisos = () => () => {};

/**
 * Valor que solo existe en el navegador (localStorage, permisos, si la app está instalada…).
 * En el servidor y al hidratar vale `enServidor`; después, lo que devuelve `leer`. Así no hay desfase al hidratar.
 * `leer` debe devolver un valor simple (texto, número, sí/no o null) y no fallar.
 */
export function useDelNavegador<T extends string | number | boolean | null>(leer: () => T, enServidor: T): T {
  return useSyncExternalStore(sinAvisos, leer, () => enServidor);
}

/** Lee una clave de localStorage o sessionStorage sin fallar (modo privado, almacenamiento bloqueado) */
export function leerAlmacen(clave: string, donde: 'local' | 'session' = 'local'): string | null {
  try { return (donde === 'local' ? localStorage : sessionStorage).getItem(clave); } catch { return null; }
}

/**
 * Carga los datos de la pantalla al abrirla, y de nuevo cuando cambia lo que usa el cargador (p. ej. la sucursal).
 * - `activo` en false: no carga (p. ej. una lista plegada); al pasar a true, carga.
 * - `otraVezCon`: vuelve a cargar cuando cambia este valor (p. ej. la cantidad de mensajes de un chat).
 * El cargador debe ser estable (useCallback) y poner su estado después de pedir los datos.
 */
export function useLoadOnOpen(load: () => unknown, activo = true, otraVezCon?: unknown) {
  useEffect(() => { if (activo) load(); }, [load, activo, otraVezCon]);
}

let abiertaEn = 0;
const horaDeApertura = () => (abiertaEn ||= Date.now());
/**
 * La hora en que se abrió la app en este navegador (ms), fija: para cuentas en días (prueba, vencimientos)
 * que no deben cambiar en cada dibujo. En el servidor vale 0: allí no se lee la hora (Next la prohíbe al prerenderizar).
 */
export function useAhora(): number {
  return useSyncExternalStore(sinAvisos, horaDeApertura, () => 0);
}

/**
 * Dato que se pide al servidor para una clave (una foto, un QR, una lista de imágenes…).
 * Sin clave, o mientras llega, vale null; si cambia la clave nunca se muestra el dato de la anterior
 * (aunque su respuesta llegue tarde). Si el pedido falla, también vale null.
 */
export function useDatoPorClave<T>(clave: string | null, pedir: (clave: string) => Promise<T | null>): T | null {
  const [r, setR] = useState<{ clave: string; v: T | null } | null>(null);
  const pedirAhora = useEffectEvent(pedir);
  useEffect(() => {
    if (!clave) return;
    let vivo = true;
    pedirAhora(clave).then((v) => { if (vivo) setR({ clave, v }); }).catch(() => { if (vivo) setR({ clave, v: null }); });
    return () => { vivo = false; };
  }, [clave]);
  return clave && r?.clave === clave ? r.v : null;
}

/** Enlace local para ver un archivo elegido (vista previa de una foto); se libera solo al cambiar o al salir */
export function useUrlDeArchivo(archivo: Blob | null): string | null {
  const url = useMemo(() => (archivo ? URL.createObjectURL(archivo) : null), [archivo]);
  useEffect(() => () => { if (url) URL.revokeObjectURL(url); }, [url]);
  return url;
}

/**
 * Ir a otra página recargando todo: tras cerrar sesión, salir del modo prueba o volver de la pasarela de pago.
 * La recarga vacía los datos que quedaron en memoria de la sesión anterior (con navegación interna seguirían ahí).
 */
export function recargarEn(ruta: string) {
  window.location.assign(ruta);
}
