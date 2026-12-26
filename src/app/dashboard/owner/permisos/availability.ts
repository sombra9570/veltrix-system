// Qué módulo necesita cada rol y cada permiso: lo que el negocio no tiene activo no se muestra
import type { PerfilTaller } from '../../_rubros/taller/perfil';
import { conPuntoDeVenta } from '../../_nucleo/organizacion/rubro-modulos';
const ROLE_MODULE: Record<string, string> = { collector: 'field_collection', waiter: 'restaurant', kitchen: 'restaurant', technician: 'workshop', storekeeper: 'inventory', housekeeping: 'lodging', instructor: 'membership', teacher: 'membership', professional: 'salon,clinic' }; // varios módulos: basta con uno

export function roleAvailable(role: string, modules: string[]): boolean {
  const m = ROLE_MODULE[role];
  return !m || modules.length === 0 || m.split(',').some((x) => modules.includes(x));
}

/** Permisos propios de la farmacia: vender controlados y ver el libro de controlados */
const PHARMACY_KEYS = ['sales.controlled', 'inv.controlled_book'];

/** `taller`: lo que incluye el perfil del taller de la empresa (lo decide perfil.ts) · `categories`: los rubros del negocio */
export function keyAvailable(key: string, modules: string[], taller?: Pick<PerfilTaller, 'pruebas' | 'imei' | 'equipos'>, categories: string[] = []): boolean {
  // Farmacia: solo donde el negocio es farmacia
  if (PHARMACY_KEYS.includes(key)) return categories.includes('pharmacy');
  if (modules.length === 0) return true;
  if (key === 'workshop.tests') return modules.includes('workshop') && (taller?.pruebas ?? true);
  if (key === 'workshop.owner_change') return modules.includes('workshop') && (taller?.imei ?? true);
  if (/^workshop\.(units_|used_|unclaimed$|abandon$|storage_waive$)/.test(key)) return modules.includes('workshop') && (taller?.equipos ?? true);
  if (/^(loans|routes|collector|payments\.record)/.test(key)) return modules.includes('field_collection');
  // Retiros de caja: solo en rubros con caja (en microfinanzas y cobranza en calle todo egreso es un gasto)
  if (key === 'cash.withdraw') return conPuntoDeVenta(modules);
  // Permisos de gestión de supervisores: solo en cobranza en calle
  if (key === 'perms.manage' || key === 'reports.supervisors') return modules.includes('field_collection');
  // Delivery: restaurante, tienda o transporte (cada negocio decide si lo enciende)
  if (/^delivery\./.test(key)) return modules.some((m) => ['restaurant', 'retail', 'transport'].includes(m));
  // Transporte (Mixto): Mensajería y Carga por viaje
  if (/^transport\./.test(key)) return modules.includes('transport');
  // Hotel: habitaciones, reservas, cuenta de la habitación y limpieza
  if (/^hotel\./.test(key)) return modules.includes('lodging');
  // Gimnasio y academia: notas y certificado solo en academia; ingreso por cédula, reservas, lista de espera, clase de
  // prueba, entrenamiento personal, comisiones, ficha de progreso, penalidades de clase y carnet solo en gimnasio
  if (key === 'members.grades' || key === 'members.certificate') return modules.includes('membership') && (categories.length === 0 || categories.includes('education'));
  if (['members.kiosk', 'members.book', 'members.waitlist', 'members.trial', 'members.trainer', 'members.training', 'members.commissions', 'members.progress',
       'members.penalty_waive', 'members.card'].includes(key)) {
    return modules.includes('membership') && (categories.length === 0 || categories.includes('gym'));
  }
  if (/^members\./.test(key)) return modules.includes('membership');
  if (/^salon\./.test(key)) return modules.includes('salon');
  // Salud: agenda del consultorio, historia clínica, recetas y ficha del paciente
  if (/^clinic\./.test(key)) return modules.includes('clinic');
  // Platos disponibles: solo restaurante
  if (key === 'store.portions') return modules.includes('restaurant');
  if (/^(tables|kitchen|supplies)\./.test(key)) return modules.includes('restaurant');
  if (/^workshop\./.test(key)) return modules.includes('workshop');
  // Distribuidora: Preventa y Autoventa del vendedor
  if (key === 'sales.presale' || key === 'sales.van_sale') return modules.includes('distribution');
  // Cotizar y Precio por mayor: tienda (ferretería, farmacia, almacén…) y distribuidora
  if (key === 'sales.quote' || key === 'sales.wholesale_price') return modules.some((m) => ['retail', 'distribution'].includes(m));
  if (/^(inv|products)\./.test(key) && key !== 'products.see_code') return modules.includes('inventory');
  return true;
}
