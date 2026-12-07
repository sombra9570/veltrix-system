'use client';
import { StaffProvider } from '../_nucleo/organizacion/staff-context';
import { ROLE_NAV } from '../_nucleo/organizacion/role-nav';


export function AccountantLayout({ children }: { children: React.ReactNode }) {
  return <StaffProvider role="accountant" nav={ROLE_NAV.accountant}>{children}</StaffProvider>;
}
