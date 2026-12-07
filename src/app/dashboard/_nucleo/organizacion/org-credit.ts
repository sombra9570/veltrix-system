'use client';
import { useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';

// Un solo valor para todas las pantallas abiertas: al cambiarlo en Permisos, el menú y las pantallas se enteran.
const subs = new Set<(v: boolean) => void>();
let cache: boolean | null = null;
let loading: Promise<void> | null = null;

/** Al encender o apagar las ventas a crédito, todas las pantallas abiertas se actualizan */
export function publishCredit(v: boolean) { cache = v; subs.forEach((f) => f(v)); }

/**
 * ¿El negocio vende a crédito? (según su respuesta en el registro o lo que el dueño eligió en Permisos)
 * null mientras se consulta: lo de crédito no se muestra hasta saberlo.
 */
export function useOrgCredit(): boolean | null {
  const [on, setOn] = useState<boolean | null>(cache);
  useEffect(() => {
    subs.add(setOn);
    if (cache === null && !loading) {
      loading = rpc<boolean>('my_org_uses_credit')
        .then((v) => publishCredit(v !== false)).catch(() => publishCredit(true))
        .finally(() => { loading = null; });
    }
    return () => { subs.delete(setOn); };
  }, []);
  return on;
}
