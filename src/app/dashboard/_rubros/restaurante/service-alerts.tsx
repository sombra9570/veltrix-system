'use client';
// Alertas de servicio del restaurante: se ven (tarjeta arriba) y se escuchan (sonido propio por tipo) en cualquier pantalla.
// Qué le llega a cada persona lo decide la base según sus permisos (Permisos → "Aviso de …"):
// pedido nuevo para preparar, pedido nuevo de mesa, en preparación, plato listo, para llevar listo y pedido demorado.
import { useCallback, useEffect, useRef, useState, useSyncExternalStore } from 'react';
import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { useLive } from '../../_nucleo/datos/live';
import { IconClose } from '../../../icons';

export type Kind = 'kitchen_new' | 'table_new' | 'preparing' | 'ready' | 'togo' | 'late' | 'void';
type Ev = { k: Kind; id: string; title: string | null; type: string; n: number; items?: string | null; opt?: boolean; mine?: boolean };
type Res = { now: string; on: boolean; events: Ev[] } | null;
type Shown = Ev & { key: string; at: number };

/* ---- Historial de avisos de este equipo (lo muestra la campana) ---- */
export type AlertItem = Ev & { at: number };
const HIST_KEY = 'vx_alert_hist';
const DAY_MS = 12 * 3_600_000;
let hist: AlertItem[] = [];
let seenAt = 0;
let svcOn = false;
const subs = new Set<() => void>();
// Cada cambio (aviso nuevo, visto, servicio encendido) sube la versión y avisa a las campanas abiertas
let version = 0;
const changed = () => { version += 1; subs.forEach((f) => f()); };
const subscribe = (f: () => void) => { subs.add(f); return () => { subs.delete(f); }; };
try {
  const raw = JSON.parse(localStorage.getItem(HIST_KEY) ?? 'null') as { items: AlertItem[]; seenAt: number } | null;
  if (raw) { hist = raw.items.filter((x) => Date.now() - x.at < DAY_MS); seenAt = raw.seenAt ?? 0; }
} catch { /* sin almacenamiento */ }
const saveHist = () => { try { localStorage.setItem(HIST_KEY, JSON.stringify({ items: hist, seenAt })); } catch { /* */ } changed(); };
function pushHist(list: Ev[]) {
  const now = Date.now();
  hist = [...list.map((e) => ({ ...e, at: now })), ...hist].filter((x) => now - x.at < DAY_MS).slice(0, 40);
  saveHist();
}
/* Pedidos enviados desde ESTE equipo: no se avisa aquí de lo que uno mismo acaba de mandar,
   pero sí en los demás equipos (la tablet de cocina puede tener la misma cuenta abierta) */
const sentHere = new Map<string, number>();
export function markSentHere(orderId: string) { sentHere.set(orderId, Date.now()); }
const justSentHere = (id: string) => { const at = sentHere.get(id); return !!at && Date.now() - at < 120_000; };

/** Campana: avisos recientes del servicio, cuántos sin ver y marcar como vistos */
export function useAlertHistory() {
  // En el servidor (y al hidratar) no hay historial: -1; en el navegador, la versión actual
  const ready = useSyncExternalStore(subscribe, () => version, () => -1) >= 0;
  const items = ready ? hist : [];
  return { on: ready && svcOn, items, unread: items.filter((x) => x.at > seenAt).length, markRead: () => { seenAt = Date.now(); saveHist(); } };
}
export const alertLook = (k: Kind) => LOOK[k];
export { target as alertTarget };

const LOOK: Record<Kind, { icon: string; cls: string; label: DictKey; sticky?: boolean }> = {
  kitchen_new: { icon: '🔔', cls: 'border-blue-500 bg-blue-600', label: 'al.kitchen_new' },
  table_new: { icon: '🍽️', cls: 'border-violet-500 bg-violet-600', label: 'al.table_new' },
  preparing: { icon: '👨‍🍳', cls: 'border-sky-500 bg-sky-600', label: 'al.preparing' },
  ready: { icon: '✅', cls: 'border-emerald-500 bg-emerald-600', label: 'al.ready', sticky: true },
  togo: { icon: '🥡', cls: 'border-emerald-500 bg-emerald-600', label: 'al.togo', sticky: true },
  late: { icon: '⏰', cls: 'border-red-500 bg-red-600', label: 'al.late', sticky: true },
  void: { icon: '🚫', cls: 'border-red-700 bg-red-700', label: 'al.void', sticky: true },
};

// Sonidos distintos para reconocer el aviso sin mirar la pantalla
const TONES: Record<Kind, { f: number; d: number; w?: OscillatorType }[]> = {
  kitchen_new: [{ f: 880, d: 0.18 }, { f: 660, d: 0.28 }, { f: 0, d: 0.12 }, { f: 880, d: 0.18 }, { f: 660, d: 0.28 }],
  table_new: [{ f: 740, d: 0.16 }, { f: 988, d: 0.26 }, { f: 0, d: 0.1 }, { f: 740, d: 0.16 }, { f: 988, d: 0.26 }],
  preparing: [{ f: 523, d: 0.22 }],
  ready: [{ f: 660, d: 0.16 }, { f: 880, d: 0.16 }, { f: 1175, d: 0.32 }],
  togo: [{ f: 784, d: 0.16 }, { f: 1047, d: 0.3 }, { f: 0, d: 0.1 }, { f: 784, d: 0.16 }, { f: 1047, d: 0.3 }],
  void: [{ f: 988, d: 0.18 }, { f: 784, d: 0.18 }, { f: 587, d: 0.18 }, { f: 392, d: 0.34 }],
  late: [{ f: 1000, d: 0.14, w: 'square' }, { f: 0, d: 0.08 }, { f: 1000, d: 0.14, w: 'square' }, { f: 0, d: 0.08 }, { f: 1000, d: 0.14, w: 'square' }, { f: 0, d: 0.08 }, { f: 1000, d: 0.3, w: 'square' }],
};

let audio: AudioContext | null = null;
function ctx() {
  try {
    if (!audio) audio = new (window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext)();
    if (audio.state === 'suspended') void audio.resume();
    return audio;
  } catch { return null; }
}
function play(k: Kind) {
  const c = ctx();
  if (!c) return;
  let t = c.currentTime + 0.02;
  for (const n of TONES[k]) {
    if (n.f > 0) {
      const o = c.createOscillator(); const g = c.createGain();
      o.type = n.w ?? 'sine'; o.frequency.value = n.f;
      g.gain.setValueAtTime(0.0001, t);
      g.gain.exponentialRampToValueAtTime(n.w === 'square' ? 0.08 : 0.22, t + 0.02);
      g.gain.exponentialRampToValueAtTime(0.0001, t + n.d);
      o.connect(g); g.connect(c.destination); o.start(t); o.stop(t + n.d + 0.02);
    }
    t += n.d;
  }
}


/** A qué pantalla lleva cada aviso según el panel de quien lo recibe */
function target(k: Kind, path: string) {
  const base = path.split('/').slice(0, 3).join('/');
  if (k === 'kitchen_new' || k === 'late' || k === 'void') return base === '/dashboard/kitchen' ? base : ['/dashboard/owner', '/dashboard/supervisor'].includes(base) ? `${base}/cocina` : null;
  if (k === 'togo') return base === '/dashboard/cashier' || base === '/dashboard/vendor' ? base : base === '/dashboard/owner' ? '/dashboard/owner/cocina' : null;
  if (base === '/dashboard/waiter' || base === '/dashboard/cashier') return base;
  return ['/dashboard/owner', '/dashboard/supervisor'].includes(base) ? `${base}/mesas` : null;
}

export function ServiceAlerts() {
  const { t } = useT();
  const path = usePathname() ?? '';
  const [on, setOn] = useState(false);
  const [shown, setShown] = useState<Shown[]>([]);
  const [muted, setMuted] = useState(() => { try { return localStorage.getItem('vx_alert_mute') === '1'; } catch { return false; } });
  const since = useRef<string | null>(null);
  const seen = useRef<Set<string>>(new Set());
  const busy = useRef(false);
  const pathRef = useRef(path);
  const mutedRef = useRef(muted);
  useEffect(() => { pathRef.current = path; mutedRef.current = muted; }, [path, muted]);

  const poll = useCallback(async () => {
    if (busy.current) return;
    busy.current = true;
    try {
      const r = await rpc<Res>('my_service_alerts', { p_since: since.current });
      if (!r) return;
      setOn(r.on);
      if (svcOn !== r.on) { svcOn = r.on; changed(); }
      since.current = r.now;
      // El administrador recibe "pedido nuevo para preparar", "en preparación" y "listo" solo si está en Cocina o Mesas
      const news = (r.events ?? []).filter((e) => {
        // Lo que este mismo equipo acaba de enviar no se avisa aquí (sí en los demás equipos)
        if ((e.k === 'kitchen_new' || e.k === 'table_new') && justSentHere(e.id)) return false;
        const key = `${e.k}:${e.id}:${e.n}`;
        if (seen.current.has(key)) return false;
        seen.current.add(key);
        return true;
      });
      if (seen.current.size > 300) seen.current = new Set(Array.from(seen.current).slice(-150));
      if (!news.length) return;
      // Todo queda en la campana; tarjeta y sonido según la pantalla
      pushHist(news);
      // El administrador recibe todo con tarjeta y sonido, menos "en preparación" (solo queda en la campana)
      const fresh = news.filter((e) => !(e.opt && e.k === 'preparing'));
      if (!fresh.length) return;
      const now = Date.now();
      setShown((s) => [...fresh.map((e) => ({ ...e, key: `${e.k}:${e.id}:${now}`, at: now })), ...s.filter((x) => !fresh.some((f) => f.k === x.k && f.id === x.id))].slice(0, 5));
      // El más importante suena (demorado > listo > nuevo > en preparación)
      const order: Kind[] = ['void', 'late', 'ready', 'togo', 'kitchen_new', 'table_new', 'preparing'];
      const top = order.find((k) => fresh.some((e) => e.k === k))!;
      if (!mutedRef.current) {
        play(top);
        try { navigator.vibrate?.(top === 'late' ? [300, 120, 300, 120, 300] : [200, 100, 200]); } catch { /* */ }
      }
      if (typeof document !== 'undefined' && document.hidden && typeof Notification !== 'undefined' && Notification.permission === 'granted') {
        for (const e of fresh.slice(0, 3)) {
          try { new Notification(`${LOOK[e.k].icon} ${t(LOOK[e.k].label)}`, { body: [e.title, e.items].filter(Boolean).join(' · '), tag: `svc-${e.k}-${e.id}` }); } catch { /* */ }
        }
      }
    } catch { /* sin conexión: se reintenta */ }
    finally { busy.current = false; }
  }, [t]);

  useEffect(() => {
    void poll();
    // El navegador solo deja sonar después de un toque: se habilita con la primera interacción
    const unlock = () => { ctx(); };
    window.addEventListener('pointerdown', unlock, { once: true });
    window.addEventListener('keydown', unlock, { once: true });
    return () => { window.removeEventListener('pointerdown', unlock); window.removeEventListener('keydown', unlock); };
  }, [poll]);
  useEffect(() => {
    if (!on) return;
    const id = setInterval(() => { void poll(); }, 15_000);
    return () => clearInterval(id);
  }, [on, poll]);
  useLive('tables', () => { void poll(); }, on, true);

  // Los avisos comunes se van solos; "listo", "para llevar" y "demorado" quedan hasta cerrarlos
  useEffect(() => {
    if (!shown.some((s) => !LOOK[s.k].sticky)) return;
    const id = setInterval(() => setShown((s) => s.filter((x) => LOOK[x.k].sticky || Date.now() - x.at < 15_000)), 3000);
    return () => clearInterval(id);
  }, [shown]);

  const toggleMute = () => {
    const v = !muted; setMuted(v);
    try { localStorage.setItem('vx_alert_mute', v ? '1' : '0'); } catch { /* */ }
    if (!v) play('preparing');
  };

  if (!on || shown.length === 0) return null;
  return (
    <div className="pointer-events-none fixed inset-x-3 top-3 z-[60] flex flex-col items-end gap-2 sm:inset-x-auto sm:right-4 sm:w-96" role="status" aria-live="assertive">
      {shown.map((e) => {
        const L = LOOK[e.k];
        const href = target(e.k, path);
        const close = () => setShown((s) => s.filter((x) => x.key !== e.key));
        return (
          <div key={e.key} className={`pointer-events-auto flex w-full items-start gap-3 rounded-2xl border-2 p-3 text-white shadow-xl ${L.cls}`}>
            <span className="text-2xl leading-none">{L.icon}</span>
            <div className="min-w-0 flex-1">
              <p className="text-sm font-extrabold uppercase tracking-wide">{t(L.label)}</p>
              <p className="truncate text-base font-black">{[e.title, e.type === 'dine_in' && e.title ? '' : t(`rest.type.${e.type}` as DictKey)].filter(Boolean).join(' · ')}</p>
              <p className="text-xs font-semibold opacity-90">{e.items ? e.items : t('al.units', { n: Number(e.n) })}</p>
              <div className="mt-2 flex flex-wrap gap-1.5">
                {href && href !== path && <Link href={href} onClick={close} className="rounded-lg bg-white px-3 py-1 text-xs font-extrabold text-slate-900">{t('al.view')}</Link>}
                <button type="button" onClick={toggleMute} className="rounded-lg bg-white/20 px-3 py-1 text-xs font-bold cursor-pointer">{muted ? `🔊 ${t('al.unmute')}` : `🔇 ${t('al.mute')}`}</button>
              </div>
            </div>
            <button type="button" onClick={close} aria-label={t('al.close')} className="grid h-7 w-7 shrink-0 place-items-center rounded-lg bg-white/20 text-sm font-bold cursor-pointer"><IconClose className="h-4 w-4" /></button>
          </div>
        );
      })}
    </div>
  );
}
