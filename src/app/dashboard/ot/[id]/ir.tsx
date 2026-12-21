'use client';
import { use, useEffect } from 'react';
import { useRouter } from 'next/navigation';
import { homeForRole, useVeltrixAuth, type UserRole } from '../../../auth-system';
import { ROLE_NAV } from '../../_nucleo/organizacion/role-nav';
import type { NavItem } from '../../_nucleo/interfaz/shell';
import { RouteLoading } from '../../_nucleo/interfaz/route-loading';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** Pantalla del taller de cada rol, la misma de su menú (el dueño y el superadmin en un demo, la del administrador) */
function workshopPath(role: UserRole): string | null {
  if (role === 'owner' || role === 'superadmin') return '/dashboard/owner/taller';
  const nav = (ROLE_NAV as Record<string, NavItem[]>)[role === 'manager' ? 'supervisor' : role];
  return nav?.find((n) => n.label === 'nav.workshop')?.href ?? null;
}

/** Lleva a la orden: sin sesión, a Ingresar; sin taller en su rol, a su inicio. La pantalla del taller revisa los permisos. */
export function IrALaOrden({ params }: { params: Promise<{ id: string }> }) {
  const { id } = use(params);
  const { loaded, session } = useVeltrixAuth();
  const router = useRouter();
  useEffect(() => {
    if (!loaded) return;
    if (!session) { router.replace('/ingresar'); return; }
    const path = workshopPath(session.role);
    router.replace(path && UUID.test(id) ? `${path}?ot=${id}` : homeForRole(session.role, session.userId));
  }, [loaded, session, id, router]);
  return <RouteLoading />;
}
