/* Módulos que venden con punto de venta (Vender, Ventas y Caja). Es la misma lista que usa la base
   (company_allows_withdrawals): la distribuidora mayorista vende igual que una tienda. Un solo lugar. */
export const POS_MODULES = ['retail', 'distribution', 'restaurant', 'workshop'];

/** Para el campo module del menú */
export const POS_NAV = POS_MODULES.join(',');

/** La empresa vende con punto de venta */
export const conPuntoDeVenta = (modules: string[]) => modules.some((m) => POS_MODULES.includes(m));

/** Cobranza en calle pura: cobra en ruta y no vende con punto de venta */
export const esCobranza = (modules: string[]) => modules.includes('field_collection') && !conPuntoDeVenta(modules);
