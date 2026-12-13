'use client';
import { useEffect, useEffectEvent, useMemo, useState } from 'react';
import { rpc } from '../../../lib/supabase';

/**
 * Clientes de la ruta para elegir en un formulario (préstamo, venta a crédito), ya filtrados por la búsqueda `q`
 * (nombre o teléfono, hasta 30). Con señal se piden al servidor (de nuevo al volver la señal); si falla, quedan los
 * guardados en el teléfono (`localCustomers`).
 */
export function useClientesDeRuta<C extends { name: string; phone: string | null }>(routeId: string, online: boolean, localCustomers: C[], q: string): C[] {
  const [customers, setCustomers] = useState<C[]>(localCustomers);
  const saved = useEffectEvent(() => localCustomers);
  useEffect(() => {
    if (!navigator.onLine) return;
    rpc<C[]>('route_customers', { p_route: routeId }).then((x) => setCustomers(x ?? [])).catch(() => setCustomers(saved()));
  }, [routeId, online]);
  return useMemo(() => {
    const s = q.trim().toLowerCase();
    return (s ? customers.filter((c) => c.name.toLowerCase().includes(s) || (c.phone ?? '').includes(s)) : customers).slice(0, 30);
  }, [customers, q]);
}
