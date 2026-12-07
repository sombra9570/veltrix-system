'use client';
import { StaffProvider } from '../_nucleo/organizacion/staff-context';
import { ROLE_NAV } from '../_nucleo/organizacion/role-nav';

export function DirectorLayout({ children }: { children: React.ReactNode }) {
  return <StaffProvider role="director" nav={ROLE_NAV.director}>{children}</StaffProvider>;
}
