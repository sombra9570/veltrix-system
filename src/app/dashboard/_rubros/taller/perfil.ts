'use client';
import { useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import type { DictKey } from '../../../i18n/es';

/**
 * Perfil del taller según el rubro de la empresa. Es el ÚNICO lugar que decide su nombre, su ícono y qué partes incluye;
 * el menú y las pantallas solo lo consultan. La base decide el perfil (_workshop_profile).
 *
 * - automotive (taller mecánico): automotores, kilometraje, inspección por semáforo y recordatorios de mantenimiento.
 * - devices (servicio técnico): celulares y equipos, IMEI o serie, prueba de funciones antes y después,
 *   inventario de los equipos que se venden por IMEI con garantía de venta.
 * - general (otros rubros con órdenes de trabajo): equipos y otros.
 */
export type Profile = 'automotive' | 'devices' | 'general';

export type PerfilTaller = {
  profile: Profile;
  icono: string;
  /** Menú y título de la pantalla */
  nombre: DictKey;
  subtitulo: DictKey;
  /** Nombre del dato que identifica lo que entra: placa o IMEI / serie */
  identificador: DictKey;
  /** Prueba de funciones antes y después de reparar */
  pruebas: boolean;
  /** IMEI validado y aviso de equipo ya registrado, con orden abierta o de otro dueño (cambio de dueño con permiso) */
  imei: boolean;
  /** Inventario de equipos por IMEI (celulares que se venden) con garantía de venta: pestaña Equipos */
  equipos: boolean;
  /** Inspección por semáforo con presupuesto por punto */
  inspeccion: boolean;
  /** Próximo servicio al entregar y pestaña de recordatorios */
  mantenimiento: boolean;
  /** Catálogo de trabajos (paquetes de servicio o reparaciones por marca y modelo): sus nombres en pantalla */
  catalogo: { icono: string; pestana: DictKey; agregar: DictKey; agregado: DictKey; nuevo: DictKey; vacio: DictKey; nombre: DictKey };
};

const PAQUETES: PerfilTaller['catalogo'] = { icono: '🧰', pestana: 'shop.tab.packages', agregar: 'shop.pk.add', agregado: 'shop.pk.added', nuevo: 'shop.pk.new', vacio: 'shop.pk.empty', nombre: 'shop.pk.name' };
const REPARACIONES: PerfilTaller['catalogo'] = { icono: '📱', pestana: 'shop.tab.repairs', agregar: 'shop.rp.add', agregado: 'shop.rp.added', nuevo: 'shop.rp.new', vacio: 'shop.rp.empty', nombre: 'shop.rp.name' };

const TALLER: PerfilTaller = { profile: 'automotive', icono: '🔧', nombre: 'nav.workshop', subtitulo: 'shop.subtitle', identificador: 'shop.identifier', pruebas: false, imei: false, equipos: false, inspeccion: true, mantenimiento: true, catalogo: PAQUETES };
const SERVICIO: PerfilTaller = { profile: 'devices', icono: '📱', nombre: 'nav.repair', subtitulo: 'shop.subtitleRepair', identificador: 'shop.imei', pruebas: true, imei: true, equipos: true, inspeccion: false, mantenimiento: false, catalogo: REPARACIONES };
const GENERAL: PerfilTaller = { ...TALLER, profile: 'general', identificador: 'shop.serial', inspeccion: true, mantenimiento: false };

export function perfilTaller(p: string | null | undefined): PerfilTaller {
  return p === 'devices' ? SERVICIO : p === 'general' ? GENERAL : TALLER;
}

let cache: string | null = null;

/** Perfil de la empresa activa (para el menú) */
export function usePerfilTaller(): PerfilTaller {
  const [p, setP] = useState<string | null>(cache);
  useEffect(() => {
    let alive = true;
    rpc<string | null>('my_workshop_profile').then((v) => { cache = v; if (alive) setP(v); }).catch(() => undefined);
    return () => { alive = false; };
  }, []);
  return perfilTaller(p);
}

/** Lo que la pantalla necesita de la sucursal: su perfil y los tipos que recibe (workshop_setup) */
export function useWorkshopSetup(branchId: string): { perfil: PerfilTaller; kinds: string[] } | null {
  const [s, setS] = useState<{ branch: string; profile: string; kinds: string[] } | null>(null);
  useEffect(() => {
    if (!branchId) return;
    let alive = true;
    rpc<{ profile: string; kinds: string[] }>('workshop_setup', { p_branch: branchId })
      .then((v) => { if (alive && v) setS({ branch: branchId, ...v }); }).catch(() => undefined);
    return () => { alive = false; };
  }, [branchId]);
  return s && s.branch === branchId ? { perfil: perfilTaller(s.profile), kinds: s.kinds ?? [] } : null;
}

/** Ítem de menú del taller (label nav.workshop): toma el nombre e ícono del perfil */
export function conPerfilTaller<T extends { icon: string; label: DictKey }>(item: T, perfil: PerfilTaller): T {
  return item.label === 'nav.workshop' ? { ...item, icon: perfil.icono, label: perfil.nombre } : item;
}
