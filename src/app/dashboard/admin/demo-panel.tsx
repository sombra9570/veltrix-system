'use client';
import { useState } from 'react';
import { rpc } from '../../../lib/supabase';
import { useT } from '../../i18n';
import { homeForRole, type UserRole } from '../../auth-system';
import { suggestedRoles } from '../../business-catalog';

const NICHES: { id: string; icon: string; label: string }[] = [
  { id: 'collections', icon: '🛵', label: 'Cobranza en calle' },
  { id: 'restaurant', icon: '🍽️', label: 'Restaurante' },
  { id: 'clothing', icon: '👕', label: 'Tienda' },
  { id: 'mechanic', icon: '🔧', label: 'Taller' },
];

/** Zona de pruebas: negocios de demostración de la plataforma (uno por rubro). Se entra con el rol elegido. */
export function DemoPanel() {
  const { t } = useT();
  const [role, setRole] = useState<Record<string, string>>({});
  const [busy, setBusy] = useState<string | null>(null);
  const [err, setErr] = useState('');
  const enter = async (niche: string) => {
    const r = role[niche] ?? 'owner';
    setBusy(niche); setErr('');
    try {
      await rpc('admin_demo_create', { p_niche: niche });
      await rpc('admin_demo_enter', { p_niche: niche, p_role: r });
      window.location.assign(homeForRole(r as UserRole));
    } catch (e) { setErr(e instanceof Error ? e.message : 'No se pudo entrar'); setBusy(null); }
  };
  return (
    <section className="space-y-4">
      <div>
        <h2 className="text-lg font-extrabold">🧪 Zona de pruebas</h2>
        <p className="text-sm text-slate-400">Negocios de demostración de la plataforma, uno por rubro. Elige el rol y entra: nada se envía a clientes reales.</p>
      </div>
      {err && <p className="rounded-lg bg-red-500/10 px-3 py-2 text-sm font-semibold text-red-500">{err}</p>}
      <div className="grid gap-3 sm:grid-cols-2">
        {NICHES.map((n) => {
          const roles = ['owner', ...suggestedRoles([n.id])];
          return (
            <div key={n.id} className="rounded-2xl border border-slate-200 bg-white p-4 dark:border-slate-800 dark:bg-slate-900">
              <p className="text-base font-extrabold">{n.icon} {n.label}</p>
              <div className="mt-3 flex flex-wrap items-center gap-2">
                <select value={role[n.id] ?? 'owner'} onChange={(e) => setRole((x) => ({ ...x, [n.id]: e.target.value }))}
                  className="min-w-0 flex-1 rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm dark:border-slate-700 dark:bg-slate-950">
                  {roles.map((r) => <option key={r} value={r}>{r === 'owner' ? 'Administrador' : t(`role.${r}` as never)}</option>)}
                </select>
                <button type="button" onClick={() => enter(n.id)} disabled={busy !== null}
                  className="rounded-lg bg-sky-600 px-4 py-2 text-sm font-bold text-white hover:bg-sky-500 disabled:opacity-50 cursor-pointer">
                  {busy === n.id ? '…' : 'Entrar'}
                </button>
              </div>
            </div>
          );
        })}
      </div>
    </section>
  );
}
