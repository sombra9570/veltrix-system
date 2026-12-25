'use client';
// Catálogo de venta de una sucursal (productos con precio, stock, opciones y equipos): se carga en un solo lugar
// para el taller y el restaurante. El hotel pide su propia lista (hotel_charge_products). El punto de venta arma el suyo aparte porque además lo guarda para vender sin señal.
// `on`: si hace falta ahora (no se pide si la pantalla no lo usa). `refresh`: cualquier valor que, al cambiar, lo vuelve a pedir
// (la orden abierta, un contador después de "agotado"). Si la sucursal no cambia y falla la red, se queda con el último.
import { useEffect, useRef, useState } from 'react';
import { rpc } from '../../../../lib/supabase';

export function useCatalog<T>(branchId: string, on: boolean, refresh?: unknown): T[] {
  const [catalog, setCatalog] = useState<T[]>([]);
  const loadedFor = useRef<string | null>(null);
  useEffect(() => {
    if (!on || !branchId) return;
    let alive = true;
    rpc<T[]>('pos_catalog', { p_branch: branchId })
      .then((c) => { if (alive) { loadedFor.current = branchId; setCatalog(c ?? []); } })
      .catch(() => { if (alive && loadedFor.current !== branchId) setCatalog([]); });
    return () => { alive = false; };
  }, [branchId, on, refresh]);
  return catalog;
}
