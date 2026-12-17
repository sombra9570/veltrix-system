'use client';
import { useCallback, useState } from 'react';
import { rpc } from '../../../lib/supabase';
import { useLoadOnOpen } from '../_nucleo/datos/sync';

// Errores de la app que llegan solos (report_app_error), agrupados por tipo.
// Verlos y marcarlos como revisados son dos permisos del equipo (platform_staff.can_errors_*), que la base revisa en cada acción.
// La nota de revisión le llega al superadmin en su campana.
export type ErrorsAccess = { view: boolean; review: boolean };
type AppError = {
  id: string; source: 'pantalla' | 'servidor' | 'base'; message: string; detail: string | null; path: string | null; release: string | null;
  hits: number; first_seen: string; last_seen: string; reviewed_at: string | null; review_note: string | null; reviewed_by_name: string | null;
};

const SOURCE: Record<AppError['source'], string> = { pantalla: 'Pantalla', servidor: 'Servidor', base: 'Base de datos' };
const card = 'rounded-2xl border border-slate-800 bg-slate-900 p-4';
const input = 'w-full rounded-lg border border-slate-700 bg-slate-950 px-3 py-2 text-sm outline-none focus:border-sky-500';
const btn = 'rounded-lg bg-sky-600 px-4 py-2 text-sm font-bold text-white hover:bg-sky-500 disabled:opacity-50 cursor-pointer';
const when = (iso: string) => new Date(iso).toLocaleString('es-BO', { dateStyle: 'short', timeStyle: 'short' });
const ERRORS: Record<string, string> = {
  PERM_DENIED: 'No tienes permiso para esto.',
  ERROR_NOTE_REQUIRED: 'Escribe la nota de revisión.',
  ERROR_NOT_OPEN: 'Este error ya estaba revisado.',
};
const errText = (e: unknown) => {
  const m = e instanceof Error ? e.message : '';
  return Object.entries(ERRORS).find(([k]) => m.includes(k))?.[1] ?? 'No se pudo completar.';
};

/** Permisos de errores de la sesión, leídos de la base (errors_my_access) */
export function useErrorsAccess(): ErrorsAccess | null {
  const [access, setAccess] = useState<ErrorsAccess | null>(null);
  const load = useCallback(async () => {
    try { setAccess((await rpc<ErrorsAccess>('errors_my_access')) ?? { view: false, review: false }); } catch { setAccess({ view: false, review: false }); }
  }, []);
  useLoadOnOpen(load);
  return access;
}

export function ErroresPanel({ access }: { access: ErrorsAccess }) {
  const [status, setStatus] = useState<'open' | 'reviewed'>('open');
  const [list, setList] = useState<AppError[]>([]);
  const [openId, setOpenId] = useState<string | null>(null);
  const [notes, setNotes] = useState<Record<string, string>>({});
  const [msg, setMsg] = useState('');
  const [busy, setBusy] = useState(false);

  const load = useCallback(async () => {
    try { setList((await rpc<AppError[]>('app_errors_list', { p_status: status })) ?? []); } catch (e) { setMsg(errText(e)); }
  }, [status]);
  useLoadOnOpen(load);

  const review = async (e: AppError) => {
    setBusy(true); setMsg('');
    try {
      await rpc('app_error_review', { p_id: e.id, p_note: notes[e.id] ?? '' });
      setNotes((n) => ({ ...n, [e.id]: '' })); setOpenId(null);
      setMsg('✅ Error marcado como revisado.'); await load();
    } catch (er) { setMsg(`⚠️ ${errText(er)}`); }
    setBusy(false);
  };

  return (
    <div className="space-y-4">
      <div className="flex gap-2">
        {([['open', 'Por revisar'], ['reviewed', 'Revisados']] as const).map(([k, l]) => (
          <button key={k} type="button" onClick={() => { setStatus(k); setOpenId(null); setMsg(''); }}
            className={`rounded-full border px-4 py-1.5 text-sm font-bold cursor-pointer ${status === k ? 'border-sky-500 bg-sky-600' : 'border-slate-700'}`}>{l}</button>
        ))}
      </div>
      {msg && <p className="text-sm text-slate-300">{msg}</p>}
      {list.length === 0 ? (
        <p className="text-sm text-slate-400">{status === 'open' ? 'Sin errores por revisar.' : 'Aún no hay errores revisados.'}</p>
      ) : (
        <ul className="space-y-3">
          {list.map((e) => (
            <li key={e.id} className={`${card} space-y-2`}>
              <button type="button" onClick={() => setOpenId(openId === e.id ? null : e.id)} className="block w-full text-left cursor-pointer">
                <p className="break-words font-bold">⚠️ {e.message}</p>
                <p className="break-words text-xs text-slate-400">
                  {SOURCE[e.source]}{e.path ? ` · ${e.path}` : ''} · {e.hits} {e.hits === 1 ? 'vez' : 'veces'} · última {when(e.last_seen)}
                </p>
              </button>
              {e.reviewed_at && (
                <p className="break-words text-xs text-emerald-300">📝 {e.reviewed_by_name ?? 'Equipo'} · {when(e.reviewed_at)}: {e.review_note}</p>
              )}
              {!e.reviewed_at && e.review_note && (
                <p className="break-words text-xs text-amber-300">Volvió a pasar después de revisado. Última nota: {e.review_note}</p>
              )}
              {openId === e.id && (
                <div className="space-y-2">
                  <p className="text-xs text-slate-400">Primera vez {when(e.first_seen)}{e.release ? ` · versión ${e.release.slice(0, 7)}` : ''}</p>
                  {e.detail && <pre className="max-h-64 overflow-auto whitespace-pre-wrap break-words rounded-lg bg-slate-950 p-3 text-[11px] text-slate-300">{e.detail}</pre>}
                  {status === 'open' && access.review && (
                    <>
                      <textarea className={input} rows={2} placeholder="Nota de revisión (le llega al superadmin)" value={notes[e.id] ?? ''}
                        onChange={(ev) => setNotes((n) => ({ ...n, [e.id]: ev.target.value }))} />
                      <button type="button" className={btn} disabled={busy || !(notes[e.id] ?? '').trim()} onClick={() => review(e)}>Marcar como revisado</button>
                    </>
                  )}
                </div>
              )}
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
