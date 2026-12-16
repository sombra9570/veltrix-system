'use client';
/**
 * Ubicación del teléfono en un solo lugar: lee el estado del permiso antes de pedirlo, para que el aviso
 * del navegador salga solo cuando hace falta y no cada vez.
 * - 'fondo': nunca muestra el aviso; lee la ubicación solo si el permiso ya está concedido.
 * - 'una-vez': pide el permiso como máximo una vez en este equipo; después lee solo si está concedido.
 * - 'usuario': la persona tocó algo que necesita la ubicación (botón GPS, Cercanos): se puede pedir.
 * Una lectura reciente se reutiliza sin volver a consultar el GPS.
 */
export type Gps = { lat: number; lng: number };
export type GpsRead = { g: Gps | null; err: 'denied' | 'other' | null };
export type ModoUbicacion = 'fondo' | 'una-vez' | 'usuario';

const PEDIDA = 'vx_geo_pedida'; // ya se mostró el aviso del permiso en este equipo
const CONCEDIDA = 'vx_geo_ok'; // el teléfono dio la ubicación alguna vez (para navegadores sin consulta de permisos)
let ultima: { g: Gps; at: number } | null = null;

const marca = (k: string) => { try { return localStorage.getItem(k) === '1'; } catch { return false; } };
const marcar = (k: string) => { try { localStorage.setItem(k, '1'); } catch { /* sin espacio */ } };

/** Estado del permiso: 'granted', 'prompt', 'denied' o 'unknown' si el navegador no deja consultarlo. */
export async function estadoUbicacion(): Promise<PermissionState | 'unknown'> {
  if (typeof navigator === 'undefined' || !('geolocation' in navigator)) return 'denied';
  try {
    const p = await navigator.permissions?.query({ name: 'geolocation' as PermissionName });
    return p ? p.state : 'unknown';
  } catch { return 'unknown'; }
}

/** ¿Se puede leer la ubicación sin mostrar el aviso del permiso? */
export async function ubicacionConcedida(): Promise<boolean> {
  const e = await estadoUbicacion();
  return e === 'granted' || (e === 'unknown' && marca(CONCEDIDA));
}

export async function leerUbicacion(modo: ModoUbicacion, o: { precisa?: boolean; espera?: number; antiguedad?: number } = {}): Promise<GpsRead> {
  const { precisa = false, espera = 5000, antiguedad = 120000 } = o;
  if (typeof navigator === 'undefined' || !('geolocation' in navigator)) return { g: null, err: 'other' };
  if (ultima && antiguedad > 0 && Date.now() - ultima.at <= antiguedad) return { g: ultima.g, err: null };
  const e = await estadoUbicacion();
  if (e === 'denied') return { g: null, err: 'denied' };
  const concedida = e === 'granted' || (e === 'unknown' && marca(CONCEDIDA));
  if (!concedida && (modo === 'fondo' || (modo === 'una-vez' && marca(PEDIDA)))) return { g: null, err: null };
  if (!concedida) marcar(PEDIDA);
  return new Promise<GpsRead>((resolve) => {
    navigator.geolocation.getCurrentPosition(
      (p) => {
        const g = { lat: +p.coords.latitude.toFixed(6), lng: +p.coords.longitude.toFixed(6) };
        ultima = { g, at: Date.now() };
        marcar(CONCEDIDA);
        resolve({ g, err: null });
      },
      (x) => resolve({ g: null, err: x.code === 1 ? 'denied' : 'other' }),
      { enableHighAccuracy: precisa, timeout: espera, maximumAge: antiguedad },
    );
  });
}
