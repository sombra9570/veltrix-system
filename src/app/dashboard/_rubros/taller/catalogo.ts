'use client';
// Taller: el catálogo se carga con el de todos los rubros (_nucleo/ventas/catalogo). En la orden se pasa el detalle
// como `refresh`, así el stock se ve al día después de recibir un repuesto o agregar una línea.
import { useCatalog as useSalesCatalog } from '../../_nucleo/ventas/catalogo';
import type { CatalogItem } from './tipos';

export const useCatalog = (branchId: string, on: boolean, refresh?: unknown) => useSalesCatalog<CatalogItem>(branchId, on, refresh);

/** Solo productos con inventario (los repuestos); los equipos con IMEI se venden, no son repuestos */
export const goodsOf = (c: CatalogItem[]) => c.filter((x) => x.type === 'good' && !x.units);
