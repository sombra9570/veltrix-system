'use client';
import { StaffProvider } from '../_nucleo/organizacion/staff-context';
import { ROLE_NAV } from '../_nucleo/organizacion/role-nav';

export function InstructorLayout({ children }: { children: React.ReactNode }) {
  return <StaffProvider role="instructor" nav={ROLE_NAV.instructor}>{children}</StaffProvider>;
}
