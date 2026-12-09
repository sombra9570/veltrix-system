'use client';
import { useCallback, useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';

/** Servicios del restaurante que enciende o apaga el administrador (Permisos → Servicios) */
export type Services = { tips: boolean; reservations: boolean; split: boolean; qr_menu: boolean; mods: boolean; tickets: boolean; delivery: boolean; courses: boolean; card: boolean; screen_brand: boolean; room_service: boolean };
export const SERVICE_KEYS: (keyof Services)[] = ['qr_menu', 'tickets', 'tips', 'reservations', 'split', 'mods', 'courses', 'delivery', 'card', 'screen_brand', 'room_service'];

const subs = new Set<(s: Services) => void>();
let cache: Services | null = null;

/** Al cambiar un interruptor, todas las pantallas abiertas se enteran */
export function publishServices(s: Services) { cache = s; subs.forEach((f) => f(s)); }

export function useOrgServices(): Services | null {
  const [s, setS] = useState<Services | null>(cache);
  const load = useCallback(() => {
    rpc<Services>('my_org_services').then((v) => { if (v) publishServices(v); }).catch(() => undefined);
  }, []);
  useEffect(() => {
    subs.add(setS);
    load();
    return () => { subs.delete(setS); };
  }, [load]);
  return s;
}
