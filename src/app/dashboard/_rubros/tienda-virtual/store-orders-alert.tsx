'use client';
import { useCallback, useRef, useState } from 'react';
import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { useLive } from '../../_nucleo/datos/live';
import { useLanguage } from '../../../language-selector';
import { useNotificationPermission, usePush } from '../../../push-client';
import { BellPanel } from '../../_nucleo/interfaz/bell-panel';
import { useAlertHistory, alertLook, alertTarget } from '../restaurante/service-alerts';
import { useLoadOnOpen } from '../../../../lib/hooks';
import { useVeltrixNotices } from '../../_nucleo/comunicacion/announcements';

type Alert = { eligible: boolean; pending: number; assigned: number; waiting: number; total: number };

/** Pedidos de la tienda pendientes de atender (nuevos, delegados a mí o con mensaje del cliente). Se actualiza por aviso en vivo. */
function useStoreOrdersAlert() {
  const { t } = useT();
  const [a, setA] = useState<Alert | null>(null);
  const last = useRef<number | null>(null);
  const load = useCallback(async () => {
    try {
      const d = await rpc<Alert>('my_store_orders_alert');
      if (!d) return;
      // Aviso del navegador y sonido corto cuando llega algo nuevo con la pantalla abierta
      if (last.current !== null && d.total > last.current) {
        try {
          if (typeof Notification !== 'undefined' && Notification.permission === 'granted') new Notification(`🧾 ${t('so.title')}`, { body: t('sa.pending', { n: d.total }), tag: 'store-orders' });
          const ctx = new (window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext)();
          const o = ctx.createOscillator(); const g = ctx.createGain();
          o.connect(g); g.connect(ctx.destination); o.frequency.value = 880; g.gain.value = 0.05; o.start(); o.stop(ctx.currentTime + 0.25);
        } catch { /* sin audio o permiso */ }
      }
      last.current = d.total;
      setA(d);
    } catch { /* sin conexión */ }
  }, [t]);
  useLoadOnOpen(load);
  useLive('delivery', load, true, true);
  return a;
}

const storeHref = (path: string) => `${path.split('/').slice(0, 3).join('/')}/tienda`;

/** Campana de la barra superior: avisos de Veltrix al dueño, pedidos de la tienda (si tiene acceso) y avisos del servicio del restaurante. */
export function StoreOrdersBell() {
  const { t, lang: uiLang } = useT();
  const a = useStoreOrdersAlert();
  const svc = useAlertHistory();
  const vn = useVeltrixNotices();
  const path = usePathname();
  const [open, setOpen] = useState(false);
  const [perm, askPerm] = useNotificationPermission();
  const { lang } = useLanguage();
  const push = usePush(lang);
  const ios = typeof navigator !== 'undefined' && /iphone|ipad|ipod/i.test(navigator.userAgent);
  const store = !!a?.eligible;
  const notices = vn.eligible || vn.items.length > 0;
  if (!store && !notices && !svc.on && svc.items.length === 0) return null;
  const href = storeHref(path);
  const badge = (store ? a!.total : 0) + svc.unread + vn.unread;
  const toggle = () => setOpen((o) => { if (!o && svc.unread > 0) svc.markRead(); if (!o && vn.unread > 0) void vn.markRead(); return !o; });
  return (
    <div className="relative">
      <button type="button" onClick={toggle} aria-label={t('al.bell')}
        className="relative grid h-10 w-10 shrink-0 place-items-center rounded-lg border border-slate-300 text-lg cursor-pointer dark:border-slate-700">
        🔔
        {badge > 0 && <span className="absolute -end-1.5 -top-1.5 min-w-5 rounded-full bg-red-600 px-1.5 text-center text-[11px] font-bold text-white">{badge > 99 ? '99+' : badge}</span>}
      </button>
      <BellPanel open={open} onClose={() => setOpen(false)} className="border-slate-200 bg-white text-blue-900 dark:border-slate-700 dark:bg-slate-900 dark:text-white">
        <div className="space-y-2">
          {/* Avisos de Veltrix al dueño (recordatorios de pago y otros) */}
          {notices && (
            <div className="space-y-1.5">
              <p className="text-sm font-extrabold">📣 {t('vn.title')}</p>
              {vn.items.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('vn.none')}</p> : (
                <ul className="max-h-72 divide-y divide-slate-100 overflow-y-auto dark:divide-slate-800">
                  {vn.items.map((x) => (
                    <li key={x.id} className="py-1.5 text-sm">
                      <span className="flex items-start gap-2">
                        <span className="min-w-0 flex-1">
                          <span className={`block break-words ${x.read ? 'font-semibold' : 'font-extrabold'}`}>{x.title}</span>
                          <span className={`block whitespace-pre-line break-words text-xs ${ui.muted}`}>{x.body}</span>
                        </span>
                        <span className={`shrink-0 text-xs tabular-nums ${ui.muted}`}>{new Date(x.at).toLocaleDateString(uiLang, { day: '2-digit', month: 'short' })}</span>
                      </span>
                    </li>
                  ))}
                </ul>
              )}
              {vn.eligible && <Link href="/dashboard/owner/plan" onClick={() => setOpen(false)} className={`${ui.btnGhost} w-full text-xs`}>{t('nav.plan')}</Link>}
            </div>
          )}
          {/* Avisos del servicio (cocina, mesas, para llevar) */}
          {(svc.on || svc.items.length > 0) && (
            <div className="space-y-1.5">
              <p className="text-sm font-extrabold">🔔 {t('al.recent')}</p>
              {svc.items.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('al.none')}</p> : (
                <ul className="max-h-72 divide-y divide-slate-100 overflow-y-auto dark:divide-slate-800">
                  {svc.items.map((x, i) => {
                    const L = alertLook(x.k);
                    const go = alertTarget(x.k, path);
                    const body = (
                      <span className="flex items-start gap-2 py-1.5 text-sm">
                        <span className="shrink-0">{L.icon}</span>
                        <span className="min-w-0 flex-1">
                          <span className="block font-semibold">{t(L.label)}</span>
                          <span className={`block truncate text-xs ${ui.muted}`}>{[x.title, x.items].filter(Boolean).join(' · ')}</span>
                        </span>
                        <span className={`shrink-0 text-xs tabular-nums ${ui.muted}`}>{new Date(x.at).toLocaleTimeString(uiLang, { hour: '2-digit', minute: '2-digit', hourCycle: 'h23' })}</span>
                      </span>
                    );
                    return <li key={`${x.k}-${x.id}-${i}`}>{go ? <Link href={go} onClick={() => setOpen(false)} className="block rounded-lg px-1 hover:bg-slate-50 dark:hover:bg-slate-800">{body}</Link> : <div className="px-1">{body}</div>}</li>;
                  })}
                </ul>
              )}
            </div>
          )}
          {/* Pedidos de la tienda online: en restaurante solo aparecen cuando hay alguno pendiente */}
          {store && (a!.total > 0 || (!svc.on && svc.items.length === 0)) && <>
          <p className="text-sm font-extrabold">🧾 {t('so.title')}</p>
          {a!.total === 0 && <p className={`text-sm ${ui.muted}`}>{t('sa.none')}</p>}
          {a!.pending > 0 && <p className="text-sm font-semibold">🆕 {t('sa.pending', { n: a!.pending })}</p>}
          {a!.assigned > 0 && <p className="text-sm font-semibold">👷 {t('sa.assigned', { n: a!.assigned })}</p>}
          {a!.waiting > 0 && <p className="text-sm font-semibold">💬 {t('sa.waiting', { n: a!.waiting })}</p>}
          <Link href={`${href}#pedidos-tienda`} onClick={() => setOpen(false)} className={`${ui.btnPrimary} w-full`}>{t('sa.viewStore')}</Link>
          </>}
          {push.state === 'off' && <button type="button" disabled={push.busy} onClick={() => void push.enable()} className={`${ui.btnGhost} w-full text-xs`}>📲 {t('sa.pushOff')}</button>}
          {push.state === 'on' && <button type="button" disabled={push.busy} onClick={() => void push.disable()} className={`${ui.btnGhost} w-full text-xs`}>✅ {t('sa.pushOn')}</button>}
          {push.state === 'denied' && <p className={`text-xs ${ui.muted}`}>{t('sa.pushDenied')}</p>}
          {push.state === 'unsupported' && ios && <p className={`text-xs ${ui.muted}`}>{t('sa.pushIos')}</p>}
          {(push.state === 'unsupported' || push.state === 'unconfigured') && perm !== 'granted' && perm !== 'none' && perm !== 'denied' && (
            <button type="button" onClick={() => void askPerm()} className={`${ui.btnGhost} w-full text-xs`}>🔔 {t('sa.enable')}</button>
          )}
        </div>
      </BellPanel>
    </div>
  );
}

/** Aviso destacado en el panel principal cuando hay pedidos esperando. */
export function StoreOrdersBanner() {
  const { t } = useT();
  const a = useStoreOrdersAlert();
  const path = usePathname();
  if (!a?.eligible || a.total === 0) return null;
  return (
    <Card className="flex flex-wrap items-center gap-3 border-2 !border-amber-400">
      <span className="text-3xl">🧾</span>
      <div className="min-w-0 flex-1">
        <p className="font-extrabold">{t('sa.banner', { n: a.total })}</p>
        <p className={`text-xs ${ui.muted}`}>
          {[a.pending > 0 ? t('sa.pending', { n: a.pending }) : '', a.assigned > 0 ? t('sa.assigned', { n: a.assigned }) : '', a.waiting > 0 ? t('sa.waiting', { n: a.waiting }) : ''].filter(Boolean).join(' · ')}
        </p>
      </div>
      <Link href={`${storeHref(path)}#pedidos-tienda`} className={ui.btnPrimary}>{t('sa.viewStore')}</Link>
    </Card>
  );
}
