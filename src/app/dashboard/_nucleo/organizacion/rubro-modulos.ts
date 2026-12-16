/* Módulos que venden con punto de venta (Vender, Ventas y Caja). Es la misma lista que usa la base
   (company_allows_withdrawals): la distribuidora mayorista vende igual que una tienda, y transporte cobra sus envíos
   en caja (en Vender registra envíos y fletes). Un solo lugar. */
export const POS_MODULES = ['retail', 'distribution', 'transport', 'restaurant', 'workshop'];

/** Para el campo module del menú */
export const POS_NAV = POS_MODULES.join(',');

/** La empresa vende con punto de venta */
export const conPuntoDeVenta = (modules: string[]) => modules.some((m) => POS_MODULES.includes(m));

/** Cobranza en calle pura: cobra en ruta y no vende con punto de venta */
export const esCobranza = (modules: string[]) => modules.includes('field_collection') && !conPuntoDeVenta(modules);
