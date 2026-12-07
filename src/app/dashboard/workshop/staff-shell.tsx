'use client';
import { StaffProvider } from '../_nucleo/organizacion/staff-context';
import { ROLE_NAV } from '../_nucleo/organizacion/role-nav';


export function WorkshopLayout({ children }: { children: React.ReactNode }) {
  return <StaffProvider role="technician" nav={ROLE_NAV.technician}>{children}</StaffProvider>;
}
