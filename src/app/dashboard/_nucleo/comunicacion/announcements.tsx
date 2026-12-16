'use client';
import { useCallback, useRef, useState } from 'react';
import { usePathname } from 'next/navigation';
import { rpc } from '../../../../lib/supabase';
import { IconClose } from '../../../icons';
import { useLoadOnOpen } from '../datos/sync';
import { useLive } from '../datos/live';

type Notice = { id: string; title: string; body: string };

// Avisos de Veltrix para la organización: se ven arriba y cada usuario puede cerrarlos.
export function AnnouncementsBanner() {
  const [list, setList] = useState<Notice[]>([]);
  const load = useCallback(async () => { try { setList((await rpc<Notice[]>('my_announcements')) ?? []); } catch { /* sin avisos */ } }, []);
  useLoadOnOpen(load);
  const close = async (id: string) => {
    setList((l) => l.filter((x) => x.id !== id));
    try { await rpc('announcement_dismiss', { p_id: id }); } catch { /* se vuelve a mostrar la próxima vez */ }
  };
  if (list.length === 0) return null;
  return (
    <div className="space-y-2 px-3 pt-3 sm:px-6">
      {list.slice(0, 2).map((a) => (
        <div key={a.id} className="flex items-start gap-3 rounded-xl border border-sky-300 bg-sky-50 px-3 py-2.5 dark:border-sky-500/30 dark:bg-sky-500/10" role="status">
          <span aria-hidden>📣</span>
          <div className="min-w-0 flex-1">
            <p className="break-words text-sm font-bold">{a.title}</p>
            <p className="whitespace-pre-line break-words text-xs text-slate-600 dark:text-slate-300">{a.body}</p>
          </div>
          <button type="button" onClick={() => close(a.id)} aria-label="Cerrar" className="cursor-pointer rounded-md px-2 py-1 text-sm font-bold text-slate-500 hover:text-slate-900 dark:hover:text-white"><IconClose /></button>
        </div>
      ))}
    </div>
  );
}

export type VeltrixNotice = { id: string; kind: string; title: string; body: string; at: string; read: boolean };
type VeltrixNotices = { eligible: boolean; unread: number; items: VeltrixNotice[] };

/**
 * Avisos que Veltrix envía al dueño de la cuenta (por ejemplo, recordatorios de pago): bandeja de la campana.
 * Se recarga con el aviso en vivo 'notices' y al cambiar de pantalla; suena y avisa al navegador si llega uno nuevo.
 */
export function useVeltrixNotices() {
  const [n, setN] = useState<VeltrixNotices>({ eligible: false, unread: 0, items: [] });
  const last = useRef<number | null>(null);
  const path = usePathname();
  const load = useCallback(async () => {
    try {
      const d = await rpc<VeltrixNotices>('my_platform_notices');
      if (!d) return;
      if (last.current !== null && d.unread > last.current && d.items[0]) {
        try {
          if (typeof Notification !== 'undefined' && Notification.permission === 'granted') new Notification(`📣 ${d.items[0].title}`, { body: d.items[0].body, tag: `notice-${d.items[0].id}` });
          const ctx = new (window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext)();
          const o = ctx.createOscillator(); const g = ctx.createGain();
          o.connect(g); g.connect(ctx.destination); o.frequency.value = 660; g.gain.value = 0.05; o.start(); o.stop(ctx.currentTime + 0.25);
        } catch { /* sin audio o permiso */ }
      }
      last.current = d.unread;
      setN(d);
    } catch { /* sin conexión */ }
  }, []);
  useLoadOnOpen(load, true, path);
  useLive('notices', load, true, true);
  const markRead = useCallback(async () => {
    setN((x) => ({ ...x, unread: 0, items: x.items.map((i) => ({ ...i, read: true })) }));
    last.current = 0;
    try { await rpc('my_platform_notices_read'); } catch { /* se marca la próxima vez */ }
  }, []);
  return { ...n, markRead };
}
