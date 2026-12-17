'use client';
import { useCallback, useRef, useState } from 'react';
import Link from 'next/link';
import { rpc } from '../../../lib/supabase';
import { useLiveTopic } from '../_nucleo/datos/live';
import { BellPanel } from '../_nucleo/interfaz/bell-panel';
import { useLoadOnOpen } from '../../../lib/hooks';
import { useNotificationPermission } from '../../push-client';
import { AVISO_KIND as KIND, BANDEJA_VACIA, hace, type Bandeja } from './avisos-plataforma';

/** Campanita del equipo de la plataforma: los últimos avisos sin archivar (solicitudes de ayuda, empresas nuevas,
 *  mensajes de clientes, Veltrix IA y errores de la app). Cada quien ve los de su permiso y marca como leídos los suyos.
 *  La lista completa, por tipo y con archivo, está en la Bandeja de avisos.
 *  Se actualiza por aviso en vivo (sin consultar por reloj). */
export function PlatformBell() {
  const [inbox, setInbox] = useState<Bandeja>(BANDEJA_VACIA);
  const [open, setOpen] = useState(false);
  const [perm, askPerm] = useNotificationPermission();
  const known = useRef<Set<string> | null>(null);

  const load = useCallback(async () => {
    try {
      const next = (await rpc<Bandeja>('platform_events_list')) ?? BANDEJA_VACIA;
      // Aviso del navegador para lo que llegó mientras la pantalla está abierta
      if (known.current && typeof Notification !== 'undefined' && Notification.permission === 'granted') {
        for (const e of next.items) {
          if (!e.read_at && !known.current.has(e.id)) {
            try { new Notification(`${KIND[e.kind].icon} ${KIND[e.kind].label}`, { body: e.title + (e.detail ? ` · ${e.detail}` : ''), tag: e.id }); } catch { /* */ }
          }
        }
      }
      known.current = new Set(next.items.map((e) => e.id));
      setInbox(next);
    } catch { /* sin conexión: queda lo último */ }
  }, []);

  useLoadOnOpen(load);
  useLiveTopic('plat:inbox', load);

  const readAll = async () => { try { await rpc('platform_events_read'); } catch { /* */ } void load(); };
  const readOne = async (id: string) => { try { await rpc('platform_events_read', { p_id: id }); } catch { /* */ } void load(); };

  return (
    <div className="relative">
      <button type="button" onClick={() => setOpen((o) => !o)} aria-label="Avisos"
        className="relative rounded-lg border border-slate-300 dark:border-slate-700 px-3 py-2 text-sm font-semibold hover:bg-slate-100 dark:hover:bg-slate-800 cursor-pointer">
        🔔
        {inbox.unread > 0 && <span className="absolute -right-1.5 -top-1.5 min-w-5 rounded-full bg-red-600 px-1.5 text-center text-[11px] font-bold text-white">{inbox.unread > 99 ? '99+' : inbox.unread}</span>}
      </button>
      <BellPanel open={open} onClose={() => setOpen(false)} className="border-slate-300 dark:border-slate-700 bg-white dark:bg-slate-900 text-blue-900 dark:text-white">
        <div>
          <div className="flex items-center justify-between">
            <p className="text-sm font-extrabold">Avisos</p>
            {inbox.unread > 0 && <button type="button" onClick={readAll} className="text-xs font-semibold text-sky-400 cursor-pointer">Marcar todo como leído</button>}
          </div>
          {perm !== 'granted' && perm !== 'none' && typeof Notification !== 'undefined' && perm !== 'denied' && (
            <button type="button" onClick={askPerm} className="mt-2 w-full rounded-lg bg-sky-600/20 px-3 py-2 text-xs font-semibold text-sky-300 cursor-pointer">🔔 Activar avisos en este navegador</button>
          )}
          <ul className="mt-2 space-y-1.5">
            {inbox.items.length === 0 && <li className="py-6 text-center text-sm text-slate-400">Sin avisos por ahora.</li>}
            {inbox.items.slice(0, 8).map((e) => (
              <li key={e.id}>
                <Link href={KIND[e.kind].href} onClick={() => { setOpen(false); if (!e.read_at) void readOne(e.id); }}
                  className={`block rounded-xl border px-3 py-2 ${e.read_at ? 'border-slate-200 dark:border-slate-800 opacity-70' : 'border-sky-500/40 bg-sky-500/10'}`}>
                  <p className="text-xs font-bold">{KIND[e.kind].icon} {KIND[e.kind].label} <span className="font-normal text-slate-400">· {hace(e.created_at)}</span></p>
                  <p className="text-sm font-semibold">{e.title}</p>
                  {e.detail && <p className="break-words text-xs text-slate-400">{e.detail}</p>}
                </Link>
              </li>
            ))}
          </ul>
          <Link href="/dashboard/admin/bandeja" onClick={() => setOpen(false)}
            className="mt-2 block rounded-lg border border-slate-300 dark:border-slate-700 px-3 py-2 text-center text-xs font-bold hover:bg-slate-100 dark:hover:bg-slate-800">
            📥 Abrir la bandeja de avisos{inbox.unread > 0 ? ` · ${inbox.unread} sin leer` : ''}
          </Link>
        </div>
      </BellPanel>
    </div>
  );
}
