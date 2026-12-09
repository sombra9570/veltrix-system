'use client';
import type { DictKey } from '../../../i18n/es';
import { useOrgServices, type Services } from '../../_nucleo/organizacion/org-services';

/**
 * Cómo entrega pedidos el negocio. Es el ÚNICO lugar que decide su nombre, su ícono y qué partes incluye;
 * las pantallas (menús, pestañas del punto de venta, panel, pedidos de la tienda, configuración) solo lo consultan.
 *
 * - Delivery: a domicilio, con zonas y costo de envío, repartidores, encargos y efectivo de reparto.
 * - Servicio a la habitación (hotel, Permisos → Servicios): el pedido va a un número de habitación,
 *   por el mismo canal de entregas pero sin nada de reparto.
 */
export type ModoEntrega = {
  habitacion: boolean;
  icono: string;
  /** Menú, pestaña y título del panel */
  nombre: DictKey;
  /** Lista de pedidos que llegan para aceptar */
  pedidos: DictKey;
  subtitulo: DictKey;
  /** Zonas y costo de envío, repartidores, encargos y efectivo de reparto */
  reparto: boolean;
};

const DELIVERY: ModoEntrega = { habitacion: false, icono: '🛵', nombre: 'nav.delivery', pedidos: 'dl.pending', subtitulo: 'dl.panelSub', reparto: true };
const HABITACION: ModoEntrega = { habitacion: true, icono: '🛎️', nombre: 'rs.nav', pedidos: 'rs.nav', subtitulo: 'rs.panelSub', reparto: false };

export function modoEntrega(svc: Pick<Services, 'room_service'> | null | undefined): ModoEntrega {
  return svc?.room_service ? HABITACION : DELIVERY;
}

export function useModoEntrega(): ModoEntrega {
  return modoEntrega(useOrgServices());
}

/** Ítem de menú o pestaña marcado como de entregas (delivery: true): toma el nombre e ícono del modo */
export function conModoEntrega<T extends { icon: string; label: DictKey; delivery?: boolean }>(item: T, modo: ModoEntrega): T {
  return item.delivery ? { ...item, icon: modo.icono, label: modo.nombre } : item;
}
