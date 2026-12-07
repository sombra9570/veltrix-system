'use client';
import { StaffProvider } from '../_nucleo/organizacion/staff-context';
import { ROLE_NAV } from '../_nucleo/organizacion/role-nav';


export function CollectorLayout({ children }: { children: React.ReactNode }) {
  return <StaffProvider role="collector" nav={ROLE_NAV.collector}>{children}</StaffProvider>;
}
