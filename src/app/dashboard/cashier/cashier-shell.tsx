'use client';
import { StaffProvider } from '../_nucleo/organizacion/staff-context';
import { ROLE_NAV } from '../_nucleo/organizacion/role-nav';


export function CashierLayout({ children }: { children: React.ReactNode }) {
  return <StaffProvider role="cashier" nav={ROLE_NAV.cashier}>{children}</StaffProvider>;
}
