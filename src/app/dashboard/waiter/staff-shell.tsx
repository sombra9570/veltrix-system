'use client';
import { StaffProvider } from '../_nucleo/organizacion/staff-context';
import { ROLE_NAV } from '../_nucleo/organizacion/role-nav';


export function WaiterLayout({ children }: { children: React.ReactNode }) {
  return <StaffProvider role="waiter" nav={ROLE_NAV.waiter}>{children}</StaffProvider>;
}
