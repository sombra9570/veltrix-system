'use client';
import { useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';

// Módulos de los rubros del negocio de quien usa la app (se piden una sola vez por sesión).
let modsCache: string[] | null = null;

/** null mientras se sabe el rubro (para no mostrar algo y cambiarlo después) */
export function useMyModules(): string[] | null {
  const [mods, setMods] = useState<string[] | null>(modsCache);
  useEffect(() => {
    if (modsCache) return;
    rpc<string[]>('my_modules').then((m) => { modsCache = m ?? []; setMods(modsCache); }).catch(() => setMods([]));
  }, []);
  return mods;
}
