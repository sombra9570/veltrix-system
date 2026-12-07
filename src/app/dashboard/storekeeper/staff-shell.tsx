'use client';
import { StaffProvider } from '../_nucleo/organizacion/staff-context';
import { ROLE_NAV } from '../_nucleo/organizacion/role-nav';


export function StorekeeperLayout({ children }: { children: React.ReactNode }) {
  return <StaffProvider role="storekeeper" nav={ROLE_NAV.storekeeper}>{children}</StaffProvider>;
}
