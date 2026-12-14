// Hotel: el QR de cada habitación abre la tienda con su número en el enlace (?hab=204),
// así el pedido va directo a esa habitación. Un solo lugar para armar, leer y quitar ese dato.
const HAB = 'hab';

/** Enlace de la tienda para el QR de una habitación */
export const enlaceHabitacion = (link: string, habitacion: string) => `${link}?${HAB}=${encodeURIComponent(habitacion)}`;

/** Número de habitación que trae el enlace abierto (vacío si no trae) */
export const habitacionDelEnlace = (search: string) => (new URLSearchParams(search).get(HAB) ?? '').replace(/[^\w -]/g, '').slice(0, 20);

/** El enlace para compartir la tienda, sin la habitación de quien lo comparte */
export function enlaceSinHabitacion(href: string) {
  const u = new URL(href);
  u.searchParams.delete(HAB);
  return u.toString();
}
