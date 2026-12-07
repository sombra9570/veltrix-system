'use client';
import { StaffProvider } from '../_nucleo/organizacion/staff-context';
import { ROLE_NAV } from '../_nucleo/organizacion/role-nav';


export function SupervisorLayout({ children }: { children: React.ReactNode }) {
  return <StaffProvider role="supervisor" nav={ROLE_NAV.supervisor}>{children}</StaffProvider>;
}
