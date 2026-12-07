'use client';
import { StaffProvider } from '../_nucleo/organizacion/staff-context';
import { ROLE_NAV } from '../_nucleo/organizacion/role-nav';


export function VendorLayout({ children }: { children: React.ReactNode }) {
  return <StaffProvider role="vendor" nav={ROLE_NAV.vendor}>{children}</StaffProvider>;
}
