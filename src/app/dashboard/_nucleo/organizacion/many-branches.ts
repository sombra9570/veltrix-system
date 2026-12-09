'use client';
import { useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';

let cache: { at: number; many: boolean } | null = null;

/** ¿La organización tiene más de una sucursal? Con una sola, la sucursal no se nombra en pantalla. */
export function useManyBranches(): boolean {
  const [many, setMany] = useState(cache?.many ?? false);
  useEffect(() => {
    if (cache && Date.now() - cache.at < 5 * 60_000) return; // dato reciente: ya se usó al crear el estado
    let alive = true;
    rpc<number>('my_org_branch_count')
      .then((n) => { cache = { at: Date.now(), many: Number(n) > 1 }; if (alive) setMany(cache.many); })
      .catch(() => undefined);
    return () => { alive = false; };
  }, []);
  return many;
}
