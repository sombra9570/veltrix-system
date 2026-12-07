'use client';
import { StaffProvider } from '../_nucleo/organizacion/staff-context';
import { ROLE_NAV } from '../_nucleo/organizacion/role-nav';

export function SecretaryLayout({ children }: { children: React.ReactNode }) {
  return <StaffProvider role="secretary" nav={ROLE_NAV.secretary}>{children}</StaffProvider>;
}
