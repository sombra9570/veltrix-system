'use client';
import { useCallback, useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import Link from 'next/link';
import { useVeltrixAuth } from '../../../auth-system';
import { rpc } from '../../../../lib/supabase';
import { Spinner } from '../../../spinner';
import { useLiveTopic } from '../../_nucleo/datos/live';
import { useLoadOnOpen } from '../../../../lib/hooks';
import { AVISO_GRUPOS, AVISO_KIND, BANDEJA_VACIA, hace, type AvisoGrupo, type Bandeja } from '../avisos-plataforma';

type Vista = 'all' | AvisoGrupo | 'archived';
const btn = 'rounded-lg border border-slate-300 dark:border-slate-700 px-3 py-1.5 text-xs font-semibold hover:bg-slate-100 dark:hover:bg-slate-800 disabled:opacity-50 cursor-pointer';

/** Bandeja de avisos del equipo de la plataforma: por tipo (ventas, clientes, Veltrix IA, errores) y con archivo.
 *  Cada quien ve los avisos de su permiso; leer y archivar es por persona (platform_events_list / platform_events_archive). */
export default function BandejaPage() {
  const router = useRouter();
  const { loaded, session } = useVeltrixAuth();
  const allowed = session?.role === 'superadmin' || session?.role === 'support';
  const [vista, setVista] = useState<Vista>('all');
  const [data, setData] = useState<Bandeja>(BANDEJA_VACIA);
  const [busy, setBusy] = useState(false);

  useEffect(() => { if (loaded && !allowed) router.replace('/'); }, [loaded, allowed, router]);

  const load = useCallback(async () => {
    try {
      const d = await rpc<Bandeja>('platform_events_list', {
        p_group: vista === 'all' || vista === 'archived' ? null : vista, p_archived: vista === 'archived',
      });
      setData(d ?? BANDEJA_VACIA);
    } catch { /* sin conexión: queda lo último */ }
  }, [vista]);
  useLoadOnOpen(load, allowed);
  useLiveTopic('plat:inbox', load);

  const act = async (fn: () => Promise<unknown>) => { setBusy(true); try { await fn(); } catch { /* */ } setBusy(false); void load(); };
  const read = (id?: string) => act(() => rpc('platform_events_read', id ? { p_id: id } : {}));
  const archive = (id?: string) => act(() => rpc('platform_events_archive', id ? { p_id: id } : {}));
  const restore = (id: string) => act(() => rpc('platform_events_archive', { p_id: id, p_restore: true }));

  if (!loaded || !allowed) return <div className="grid min-h-dvh place-items-center bg-slate-50 dark:bg-slate-950"><Spinner /></div>;

  const tabs: [Vista, string, number | undefined][] = [
    ['all', '📥 Todos', data.unread],
    ...AVISO_GRUPOS.map((g): [Vista, string, number | undefined] => [g.id, g.label, data.groups[g.id]]),
    ['archived', '🗄️ Archivados', undefined],
  ];
  const archived = vista === 'archived';
  const hasRead = data.items.some((e) => e.read_at);

  return (
    <main className="min-h-dvh bg-slate-50 dark:bg-slate-950 text-blue-900 dark:text-white px-4 pt-[calc(1rem+env(safe-area-inset-top))] pb-[calc(1.5rem+env(safe-area-inset-bottom))] md:p-8">
      <div className="mx-auto max-w-4xl space-y-4">
        <header className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h1 className="text-xl font-extrabold">📥 Bandeja de avisos</h1>
            <p className="text-xs text-slate-500">Los avisos leídos se pueden archivar; la campana muestra solo los que no están archivados.</p>
          </div>
          <Link href={session.role === 'superadmin' ? '/dashboard/admin' : '/dashboard/admin/soporte'} className={btn}>
            {session.role === 'superadmin' ? '← Consola' : '← Soporte'}
          </Link>
        </header>

        <nav className="flex flex-wrap gap-2" aria-label="Tipos de aviso">
          {tabs.map(([k, l, n]) => (
            <button key={k} type="button" onClick={() => setVista(k)}
              className={`rounded-full border px-3 py-1.5 text-sm font-bold cursor-pointer ${vista === k ? 'border-sky-500 bg-sky-600 text-white' : 'border-slate-300 dark:border-slate-700'}`}>
              {l}{n ? <span className="ms-1.5 rounded-full bg-red-600 px-1.5 text-[11px] text-white">{n}</span> : null}
            </button>
          ))}
        </nav>

        {vista === 'all' && (
          <div className="flex flex-wrap gap-2">
            {data.items.some((e) => !e.read_at) && <button type="button" disabled={busy} className={btn} onClick={() => read()}>Marcar todo como leído</button>}
            {hasRead && <button type="button" disabled={busy} className={btn} onClick={() => archive()}>Archivar los leídos</button>}
          </div>
        )}

        <ul className="space-y-2">
          {data.items.length === 0 && <li className="py-10 text-center text-sm text-slate-500">{archived ? 'No hay avisos archivados.' : 'Sin avisos por ahora.'}</li>}
          {data.items.map((e) => {
            const k = AVISO_KIND[e.kind];
            return (
              <li key={e.id} className={`rounded-xl border px-4 py-3 ${e.read_at ? 'border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900/60' : 'border-sky-500/40 bg-sky-500/10'}`}>
                <p className="text-xs font-bold">{k?.icon} {k?.label ?? e.kind} <span className="font-normal text-slate-500">· {hace(e.created_at)}</span></p>
                <p className="break-words text-sm font-semibold">{e.title}</p>
                {e.detail && <p className="break-words text-xs text-slate-500">{e.detail}</p>}
                <div className="mt-2 flex flex-wrap gap-2">
                  {k && <Link href={k.href} onClick={() => { if (!e.read_at) void rpc('platform_events_read', { p_id: e.id }).catch(() => undefined); }} className={btn}>Abrir</Link>}
                  {!archived && !e.read_at && <button type="button" disabled={busy} className={btn} onClick={() => read(e.id)}>Marcar como leído</button>}
                  {archived
                    ? <button type="button" disabled={busy} className={btn} onClick={() => restore(e.id)}>Devolver a la bandeja</button>
                    : <button type="button" disabled={busy} className={btn} onClick={() => archive(e.id)}>Archivar</button>}
                </div>
              </li>
            );
          })}
        </ul>
      </div>
    </main>
  );
}
