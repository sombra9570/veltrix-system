'use client';
// Taller: el catálogo de productos (con su stock) se carga en un solo lugar.
// `refresh` vuelve a pedirlo: en la orden se pasa el detalle, así el stock se ve al día
// después de recibir un repuesto o agregar una línea.
import { useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import type { CatalogItem } from './tipos';

export function useCatalog(branchId: string, on: boolean, refresh?: unknown): CatalogItem[] {
  const [catalog, setCatalog] = useState<CatalogItem[]>([]);
  useEffect(() => {
    if (!on) return;
    let alive = true;
    rpc<CatalogItem[]>('pos_catalog', { p_branch: branchId })
      .then((c) => { if (alive) setCatalog(c ?? []); })
      .catch(() => { if (alive) setCatalog([]); });
    return () => { alive = false; };
  }, [branchId, on, refresh]);
  return catalog;
}

/** Solo productos con inventario (los repuestos); los equipos con IMEI se venden, no son repuestos */
export const goodsOf = (c: CatalogItem[]) => c.filter((x) => x.type === 'good' && !x.units);
