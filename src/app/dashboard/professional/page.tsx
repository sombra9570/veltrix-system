'use client';
// Inicio del profesional: la agenda de su rubro (el salón de belleza o el consultorio de salud)
import { BellezaScreen } from '../_rubros/belleza/belleza';
import { SaludScreen } from '../_rubros/salud/salud';
import { useStaff } from '../_nucleo/organizacion/staff-context';
import { Loading } from '../_nucleo/interfaz/fit';

export default function Page() {
  const { modules } = useStaff();
  if (modules === null) return <Loading />;
  return modules.includes('clinic') && !modules.includes('salon') ? <SaludScreen /> : <BellezaScreen />;
}
