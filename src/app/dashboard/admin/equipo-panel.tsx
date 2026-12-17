'use client';
import { useCallback, useState } from 'react';
import { rpc, supabase } from '../../../lib/supabase';
import { useNotice } from '../_nucleo/datos/notice';
import { NoticeBox } from '../_nucleo/interfaz/aviso';
import { useLoadOnOpen } from '../_nucleo/datos/sync';
import { FUNCIONES_EQUIPO, PERMISOS_EQUIPO, type PermisoEquipo } from './permisos-equipo';

type Perms = Partial<Record<PermisoEquipo, boolean>>;
type Staff = Perms & { user_id: string; name: string; email: string; func: string; is_active: boolean; mfa: boolean };

const card = 'rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900/70 p-4';
const input = 'w-full rounded-lg border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-3 py-2 text-sm text-blue-900 dark:text-white outline-none focus:border-sky-500';
const btn = 'rounded-lg bg-sky-600 px-4 py-2 text-sm font-bold text-white hover:bg-sky-500 disabled:opacity-50 cursor-pointer';
const ghost = 'rounded-lg border border-slate-300 dark:border-slate-700 px-3 py-2 text-sm font-semibold hover:bg-slate-100 dark:hover:bg-slate-800 disabled:opacity-50 cursor-pointer';
const err = (e: unknown) => (e instanceof Error ? e.message : 'Error').replace(/^.*PERM_DENIED.*$/, 'No tienes permiso para esto.');
const NEW = { name: '', email: '', password: '', func: 'support', perms: { can_reply: true, can_see_orgs: true } as Perms };

/** Configuración › Equipo y permisos: cuentas del equipo de la plataforma y sus permisos, uno por acción, agrupados por área. */
export function EquipoPanel() {
  const [list, setList] = useState<Staff[]>([]);
  const [msg, setMsg] = useNotice();
  const [show, setShow] = useState(false);
  const [f, setF] = useState(NEW);
  const [busy, setBusy] = useState(false);

  const load = useCallback(async () => {
    try { setList((await rpc<Staff[]>('staff_list')) ?? []); } catch (e) { setMsg({ ok: false, text: err(e) }); }
  }, [setMsg]);
  useLoadOnOpen(load);

  const create = async () => {
    setBusy(true); setMsg(null);
    try {
      const { data: s } = await supabase.auth.getSession();
      const res = await fetch('/api/platform-staff', {
        method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${s.session?.access_token ?? ''}` },
        body: JSON.stringify(f),
      });
      const j = await res.json();
      if (!res.ok) throw new Error(j.error ?? 'No se pudo crear');
      setShow(false); setF(NEW);
      setMsg({ ok: true, text: 'Cuenta creada. Entra con su correo y contraseña, y vincula su teléfono para la verificación en dos pasos.' }); await load();
    } catch (e) { setMsg({ ok: false, text: err(e) }); }
    setBusy(false);
  };

  const update = async (s: Staff, patch: Partial<Staff>) => {
    const n = { ...s, ...patch };
    try {
      await rpc('staff_update', { p_user: n.user_id, p_func: n.func, p_reply: !!n.can_reply, p_assign: !!n.can_assign, p_orgs: !!n.can_see_orgs, p_active: n.is_active,
        p_street: !!n.can_approve_street, p_kb_edit: !!n.can_edit_knowledge, p_kb_verify: !!n.can_verify_knowledge,
        p_billing_view: !!n.can_billing_view, p_billing_pay: !!n.can_billing_pay, p_billing_proofs: !!n.can_billing_proofs,
        p_billing_void: !!n.can_billing_void, p_billing_remind: !!n.can_billing_remind, p_billing_notes: !!n.can_billing_notes,
        p_errors_view: !!n.can_errors_view, p_errors_review: !!n.can_errors_review, p_billing_churn: !!n.can_billing_churn });
      await load();
    } catch (e) { setMsg({ ok: false, text: err(e) }); }
  };

  // Perdió su teléfono: al volver a ingresar vincula de nuevo su aplicación de autenticación
  const resetMfa = async (s: Staff) => {
    if (!window.confirm(`¿Restablecer la verificación en dos pasos de ${s.name}? Al volver a ingresar vinculará su teléfono de nuevo.`)) return;
    try { await rpc('staff_reset_mfa', { p_user: s.user_id }); setMsg({ ok: true, text: `Verificación de ${s.name} restablecida.` }); await load(); }
    catch (e) { setMsg({ ok: false, text: err(e) }); }
  };

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <p className="text-xs text-slate-500">Cada integrante ve y hace solo lo que le marques. Ninguno accede a la información financiera ni operativa de las empresas.</p>
        <button type="button" className={btn} onClick={() => setShow(!show)}>+ Nueva cuenta</button>
      </div>
      <NoticeBox msg={msg} className="!rounded-lg !p-2 !text-xs" />
      {show && (
        <div className={`${card} space-y-3`}>
          <div className="grid gap-3 sm:grid-cols-2">
            <input className={input} placeholder="Nombre" value={f.name} onChange={(e) => setF({ ...f, name: e.target.value })} />
            <input className={input} type="email" placeholder="Correo" value={f.email} onChange={(e) => setF({ ...f, email: e.target.value })} />
            <input className={input} type="text" placeholder="Contraseña (mín. 8)" value={f.password} onChange={(e) => setF({ ...f, password: e.target.value })} />
            <select className={input} value={f.func} onChange={(e) => setF({ ...f, func: e.target.value })}>
              {Object.entries(FUNCIONES_EQUIPO).map(([k, l]) => <option key={k} value={k}>{l}</option>)}
            </select>
          </div>
          <Permisos perms={f.perms} onChange={(k, v) => setF({ ...f, perms: { ...f.perms, [k]: v } })} />
          <button type="button" disabled={busy || !f.name || !f.email || f.password.length < 8} className={btn} onClick={create}>Crear cuenta</button>
        </div>
      )}
      {list.length === 0 ? <p className="text-sm text-slate-500">Aún no tienes equipo.</p> : (
        <ul className="space-y-3">
          {list.map((s) => (
            <li key={s.user_id} className={`${card} space-y-3 ${s.is_active ? '' : 'opacity-60'}`}>
              <div className="flex flex-wrap items-start justify-between gap-2">
                <div className="min-w-0">
                  <p className="break-words font-bold">{s.name}</p><p className="break-all text-xs text-slate-500">{s.email}</p>
                  <p className={`mt-1 text-xs font-semibold ${s.mfa ? 'text-emerald-400' : 'text-amber-400'}`}>{s.mfa ? '🔐 Verificación en dos pasos activa' : '🔓 Vincula su teléfono al ingresar'}</p>
                </div>
                <div className="flex flex-wrap items-center gap-2">
                  <select className={`${input} !w-auto`} value={s.func} onChange={(e) => update(s, { func: e.target.value })}>
                    {Object.entries(FUNCIONES_EQUIPO).map(([k, l]) => <option key={k} value={k}>{l}</option>)}
                  </select>
                  <button type="button" className={ghost} onClick={() => update(s, { is_active: !s.is_active })}>{s.is_active ? 'Desactivar' : 'Activar'}</button>
                  {s.mfa && <button type="button" className={ghost} onClick={() => resetMfa(s)}>Restablecer verificación</button>}
                </div>
              </div>
              <Permisos perms={s} onChange={(k, v) => update(s, { [k]: v })} />
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}

/** Permisos agrupados por área; un permiso que depende de otro se activa cuando el base está marcado. */
function Permisos({ perms, onChange }: { perms: Perms; onChange: (k: PermisoEquipo, v: boolean) => void }) {
  return (
    <div className="grid gap-3 sm:grid-cols-2">
      {PERMISOS_EQUIPO.map((g) => (
        <fieldset key={g.group} className="space-y-1.5 rounded-xl border border-slate-200 dark:border-slate-800 p-3">
          <legend className="px-1 text-xs font-bold text-slate-700 dark:text-slate-300">{g.group}</legend>
          {g.items.map((i) => {
            const off = 'needs' in i && !perms[i.needs];
            return (
              <label key={i.key} className={`flex items-start gap-2 text-xs text-slate-700 dark:text-slate-300 ${off ? 'opacity-50' : ''}`}>
                <input type="checkbox" className="mt-0.5" checked={!!perms[i.key]} disabled={off} onChange={(e) => onChange(i.key, e.target.checked)} /> {i.label}
              </label>
            );
          })}
        </fieldset>
      ))}
    </div>
  );
}
