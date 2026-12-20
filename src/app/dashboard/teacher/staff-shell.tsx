'use client';
import { StaffProvider } from '../_nucleo/organizacion/staff-context';
import { ROLE_NAV } from '../_nucleo/organizacion/role-nav';

export function TeacherLayout({ children }: { children: React.ReactNode }) {
  return <StaffProvider role="teacher" nav={ROLE_NAV.teacher}>{children}</StaffProvider>;
}
