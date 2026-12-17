'use client';
import { useCallback, useState } from 'react';
import { rpc } from '../../../lib/supabase';
import { useLoadOnOpen } from '../../../lib/hooks';

// Qué puede hacer la persona en cobros. El superadmin todo; el equipo de la plataforma según sus permisos
// (platform_staff.can_billing_*), que la base revisa en cada acción (staff_can). Aquí solo se ocultan los botones.
export type BillingAccess = { admin: boolean; view: boolean; pay: boolean; proofs: boolean; void: boolean; remind: boolean; notes: boolean; churn: boolean };

export const FULL_ACCESS: BillingAccess = { admin: true, view: true, pay: true, proofs: true, void: true, remind: true, notes: true, churn: true };
export const NO_ACCESS: BillingAccess = { admin: false, view: false, pay: false, proofs: false, void: false, remind: false, notes: false, churn: false };

/** Permisos de cobros de la sesión, leídos de la base (billing_my_access) */
export function useBillingAccess(): BillingAccess | null {
  const [access, setAccess] = useState<BillingAccess | null>(null);
  const load = useCallback(async () => {
    try { const a = await rpc<BillingAccess>('billing_my_access'); setAccess(a ? { ...NO_ACCESS, ...a } : NO_ACCESS); } catch { setAccess(NO_ACCESS); }
  }, []);
  useLoadOnOpen(load);
  return access;
}
