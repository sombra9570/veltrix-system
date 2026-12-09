'use client';
import { useState } from 'react';
import { rpc, supabase } from '../../../lib/supabase';
import { useT } from '../../i18n';
import { clearCachedSession, homeForRole, type UserRole } from '../../auth-system';
import { BUSINESS_CATEGORIES, suggestedRoles, type BusinessCategory } from '../../business-catalog';
import { friendlyError } from '../_nucleo/datos/errores';

const GROUPS: { kind: BusinessCategory['kind']; label: string }[] = [{ kind: 'products', label: 'Productos' }, { kind: 'services', label: 'Servicios' }];

/** Zona de pruebas: negocios de demostración de la plataforma (uno por rubro). Se entra con el rol elegido. */
export function DemoPanel() {
  const { t } = useT();
  const [role, setRole] = useState<Record<string, string>>({});
  const [busy, setBusy] = useState<string | null>(null);
  const [err, setErr] = useState<{ niche: string; msg: string } | null>(null);
  const [ok, setOk] = useState('');
  const [ask, setAsk] = useState<string | null>(null);
  const enter = async (niche: string) => {
    const r = role[niche] ?? 'owner';
    setBusy(niche); setErr(null);
    try {
      const c = BUSINESS_CATEGORIES.find((x) => x.id === niche);
      if (!c) throw new Error('Rubro inexistente');
      await rpc('admin_demo_create', { p_niche: niche, p_label: c.label, p_kind: c.kind, p_modules: c.modules });
      await rpc('admin_demo_enter', { p_niche: niche, p_role: r });
      clearCachedSession();
      window.location.assign(homeForRole(r as UserRole));
    } catch (e) { setErr({ niche, msg: friendlyError(e instanceof Error ? e.message : '', t) }); setBusy(null); }
  };
  const reset = async (niche: string) => {
    const c = BUSINESS_CATEGORIES.find((x) => x.id === niche);
    if (!c) return;
    setBusy(niche); setErr(null); setOk(''); setAsk(null);
    try {
      const { data: s } = await supabase.auth.getSession();
      const res = await fetch('/api/admin/demo-reset', {
        method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${s.session?.access_token ?? ''}` },
        body: JSON.stringify({ niche, label: c.label, kind: c.kind, modules: c.modules }),
      });
      const d = (await res.json().catch(() => ({}))) as { error?: string };
      if (!res.ok) throw new Error(d.error ?? 'No se pudo reiniciar');
      setOk(`${c.label}: datos reiniciados`);
    } catch (e) { setErr({ niche, msg: e instanceof Error ? e.message : 'No se pudo reiniciar' }); }
    setBusy(null);
  };
  return (
    <section className="space-y-4">
      <div>
        <h2 className="text-lg font-extrabold">🧪 Zona de pruebas</h2>
        <p className="text-sm text-slate-400">Negocios de demostración de la plataforma, uno por rubro. Elige el rol y entra: nada se envía a clientes reales.</p>
      </div>
      {ok && <p className="rounded-lg bg-emerald-500/10 px-3 py-2 text-sm font-semibold text-emerald-600">{ok}</p>}
      {GROUPS.map((g) => (
        <div key={g.kind} className="space-y-2">
          <h3 className="text-sm font-extrabold uppercase tracking-wide text-slate-400">{g.label}</h3>
          <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
            {BUSINESS_CATEGORIES.filter((n) => n.kind === g.kind).map((n) => {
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
                  {err?.niche === n.id && <p role="alert" className="mt-2 rounded-lg bg-red-500/10 px-3 py-2 text-xs font-semibold text-red-500">{err.msg}</p>}
                  <div className="mt-2 flex justify-end">
                    {ask === n.id ? (
                      <span className="flex items-center gap-2 text-xs">
                        <button type="button" onClick={() => reset(n.id)} disabled={busy !== null} className="rounded-lg bg-red-600 px-3 py-1.5 font-bold text-white cursor-pointer disabled:opacity-50">Confirmar reinicio</button>
                        <button type="button" onClick={() => setAsk(null)} className="rounded-lg px-2 py-1.5 font-semibold text-slate-500 cursor-pointer">Cancelar</button>
                      </span>
                    ) : (
                      <button type="button" onClick={() => setAsk(n.id)} disabled={busy !== null} className="rounded-lg px-2 py-1 text-xs font-semibold text-slate-500 hover:text-red-500 cursor-pointer disabled:opacity-50">Reiniciar datos</button>
                    )}
                  </div>
                </div>
              );
            })}
          </div>
        </div>
      ))}
    </section>
  );
}
