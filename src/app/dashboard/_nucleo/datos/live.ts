'use client';
import { useEffect, useState, useEffectEvent } from 'react';
import { rpc, supabase } from '../../../../lib/supabase';

/* ------------------------------------------------------------------
 * Avisos en vivo (sin consultar por reloj).
 *  - La base de datos avisa sola ("hubo un cambio") cuando se guarda algo nuevo.
 *  - La pantalla escucha ese aviso y, solo entonces, vuelve a pedir SUS datos.
 *  - Si nadie cambia nada, no hay ni una lectura.
 * ------------------------------------------------------------------ */

const ORG_KEY = 'vx:org';
let orgPromise: Promise<string | null> | null = null;

/** Empresa de la sesión (se pide una sola vez y se recuerda en el equipo). */
export function useOrgId(): string | null {
  const [org, setOrg] = useState<string | null>(() => {
    try { return localStorage.getItem(ORG_KEY); } catch { return null; }
  });
  useEffect(() => {
    // Siempre se confirma con la sesión actual: el equipo puede tener guardada otra empresa
    // (otra cuenta usada antes, o una empresa que ya no existe) y los avisos en vivo irían a otro lado.
    orgPromise ??= rpc<string | null>('chat_org').then((o) => {
      try { if (o) localStorage.setItem(ORG_KEY, o); else localStorage.removeItem(ORG_KEY); } catch { /* */ }
      return o ?? null;
    }).catch(() => null);
    let alive = true;
    orgPromise.then((o) => { if (alive && o !== null) setOrg((cur) => (cur === o ? cur : o)); });
    return () => { alive = false; };
  }, []);
  return org;
}

/** Escucha un tema y llama a `onPing` (junta avisos seguidos en uno solo; con `fast` casi al instante y con respaldo cada 6 s, para pantallas críticas). */
export function useLiveTopic(topic: string | null, onPing: () => void, enabled = true, fast = false) {
  const ping = useEffectEvent(onPing); // siempre la versión más reciente, sin volver a suscribirse
  useEffect(() => {
    if (!topic || !enabled) return;
    let timer: ReturnType<typeof setTimeout> | undefined;
    let dirty = false;
    const fire = () => {
      if (document.visibilityState !== 'visible') { dirty = true; return; }
      dirty = false;
      clearTimeout(timer);
      timer = setTimeout(() => ping(), fast ? 100 : 700 + Math.random() * 500);
    };
    // Si hubo avisos con la pantalla oculta, al volver se pide una sola vez
    const vis = () => { if (document.visibilityState === 'visible' && dirty) fire(); };
    const ch = supabase.channel(topic).on('broadcast', { event: 'ping' }, fire).subscribe();
    document.addEventListener('visibilitychange', vis);
    // Pantallas críticas (cocina, caja, mesas, tienda): si la conexión en vivo se duerme, igual se pide cada 6 s con la pantalla visible
    const safety = fast ? setInterval(() => { if (document.visibilityState === 'visible' && navigator.onLine) ping(); }, 6000) : undefined;
    return () => {
      clearInterval(safety);
      clearTimeout(timer);
      document.removeEventListener('visibilitychange', vis);
      void supabase.removeChannel(ch);
    };
  }, [topic, enabled, fast]);
}

/** Avisos de la empresa: mesas/cocina ('tables'), 'delivery', 'dispatch', 'approvals', 'chat', taller ('workshop'), avisos de Veltrix al dueño ('notices'). */
export function useLive(kind: 'tables' | 'delivery' | 'dispatch' | 'approvals' | 'chat' | 'workshop' | 'notices', onPing: () => void, enabled = true, fast = false) {
  const org = useOrgId();
  useLiveTopic(org ? `org:${org}:${kind}` : null, onPing, enabled, fast);
}
