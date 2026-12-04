'use client';
import { useEffect, useState } from 'react';
import { rpc } from '../../lib/supabase';

/**
 * ¿El negocio vende a crédito? (según su respuesta en el registro o lo que el dueño eligió en Permisos)
 * null mientras se consulta: lo de crédito no se muestra hasta saberlo.
 */
export function useOrgCredit(): boolean | null {
  const [on, setOn] = useState<boolean | null>(null);
  useEffect(() => {
    let alive = true;
    rpc<boolean>('my_org_uses_credit').then((v) => { if (alive) setOn(v !== false); }).catch(() => { if (alive) setOn(true); });
    return () => { alive = false; };
  }, []);
  return on;
}
