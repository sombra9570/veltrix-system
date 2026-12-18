'use client';
import { StaffProvider } from '../_nucleo/organizacion/staff-context';
import { ROLE_NAV } from '../_nucleo/organizacion/role-nav';

export function HousekeepingLayout({ children }: { children: React.ReactNode }) {
  return <StaffProvider role="housekeeping" nav={ROLE_NAV.housekeeping}>{children}</StaffProvider>;
}
