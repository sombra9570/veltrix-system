'use client';
import { useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { clearCachedSession, useVeltrixAuth } from '../../../auth-system';
import { recargarEn } from '../../../../lib/hooks';

/** Zona de pruebas: mientras el superadmin está dentro de un negocio de demostración, queda esta barra fija con la salida. */
export function DemoBar() {
  const { session } = useVeltrixAuth();
  const [busy, setBusy] = useState(false);
  if (!session?.demo) return null;
  const exit = async () => {
    setBusy(true);
    try { await rpc('admin_demo_exit'); } catch { /* si falla, la barra sigue para reintentar */ setBusy(false); return; }
    clearCachedSession();
    recargarEn('/dashboard/admin'); // vuelve a la sesión del superadmin
  };
  return (
    <div className="fixed bottom-[calc(0.75rem+env(safe-area-inset-bottom))] left-3 z-[60] flex max-w-[calc(100%-6rem)] items-center gap-2 rounded-full bg-amber-400 px-3 py-1.5 text-xs font-extrabold text-slate-950 shadow-lg">
      <span className="truncate">🧪 Modo prueba · {session.demo.name}</span>
      <button type="button" onClick={exit} disabled={busy} className="shrink-0 rounded-full bg-slate-950 px-2.5 py-1 text-white cursor-pointer disabled:opacity-50">Salir</button>
    </div>
  );
}
