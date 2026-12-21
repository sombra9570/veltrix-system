'use client';
import { StaffProvider } from '../_nucleo/organizacion/staff-context';
import { ROLE_NAV } from '../_nucleo/organizacion/role-nav';

export function ProfessionalLayout({ children }: { children: React.ReactNode }) {
  return <StaffProvider role="professional" nav={ROLE_NAV.professional}>{children}</StaffProvider>;
}
