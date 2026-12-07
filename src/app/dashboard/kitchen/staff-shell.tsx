'use client';
import { StaffProvider } from '../_nucleo/organizacion/staff-context';
import { ROLE_NAV } from '../_nucleo/organizacion/role-nav';


export function KitchenLayout({ children }: { children: React.ReactNode }) {
  return <StaffProvider role="kitchen" nav={ROLE_NAV.kitchen}>{children}</StaffProvider>;
}
