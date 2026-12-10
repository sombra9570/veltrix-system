'use client';
import { useEffect, useState } from 'react';
import { useT } from './i18n';
import { useDelNavegador } from '../lib/hooks';

type InstallEvent = Event & { prompt: () => Promise<void>; userChoice: Promise<{ outcome: string }> };

/** Quita la pantalla de arranque en cuanto la app ya pintó su primera pantalla. */
export function SplashHide() {
  useEffect(() => {
    const go = () => { const s = document.getElementById('vx-splash'); if (s) s.style.display = 'none'; };
    const id = requestAnimationFrame(() => requestAnimationFrame(go));
    return () => cancelAnimationFrame(id);
  }, []);
  return null;
}

/** Registra el service worker (necesario para instalar la app y abrirla sin internet). */
export function PwaRegister() {
  useEffect(() => {
    if ('serviceWorker' in navigator && window.location.protocol === 'https:') {
      navigator.serviceWorker.register('/sw.js').catch(() => {});
    }
  }, []);
  return null;
}

const MI_VERSION = process.env.NEXT_PUBLIC_VERSION ?? 'dev';
const MIN_FUERA = 5 * 60 * 1000; // al volver a la app después de 5 minutos fuera, se revisa de nuevo

/** Borra las páginas guardadas por el service worker (no los archivos con versión en el nombre ni la página sin conexión). */
async function borrarPaginasGuardadas() {
  for (const k of await caches.keys()) {
    const c = await caches.open(k);
    for (const req of await c.keys()) {
      const { pathname } = new URL(req.url);
      if (!pathname.startsWith('/_next/static/') && !pathname.startsWith('/icons/') && pathname !== '/offline.html') await c.delete(req);
    }
  }
}

/**
 * La app se abre al instante con la última copia guardada (sw.js). Al abrirse revisa si se publicó una versión
 * nueva: si la hay, borra las páginas guardadas y se recarga con la nueva. Sin internet no hace nada.
 */
export function VersionWatch() {
  useEffect(() => {
    if (MI_VERSION === 'dev' || !('caches' in window)) return;
    const revisar = async () => {
      try {
        const r = await fetch('/api/version', { cache: 'no-store' });
        const { v } = (await r.json()) as { v?: string };
        if (!v || v === 'dev' || v === MI_VERSION) return;
        // Una sola recarga por versión (si la nueva aún no llegó a todos los servidores, no se repite en bucle)
        if (sessionStorage.getItem('vx_version_recarga') === v) return;
        sessionStorage.setItem('vx_version_recarga', v);
        await borrarPaginasGuardadas();
        window.location.reload();
      } catch { /* sin internet o sin almacenamiento: sigue con la versión que tiene */ }
    };
    revisar();
    let salio = 0;
    const alVolver = () => {
      if (document.visibilityState === 'hidden') { salio = Date.now(); return; }
      if (salio && Date.now() - salio >= MIN_FUERA) revisar();
    };
    document.addEventListener('visibilitychange', alVolver);
    return () => document.removeEventListener('visibilitychange', alVolver);
  }, []);
  return null;
}

/**
 * La app no se agranda ni se achica: bloquea el zoom con dos dedos, el doble toque,
 * Ctrl + rueda del mouse y Ctrl + / Ctrl - en computadoras.
 */
export function NoZoom() {
  useEffect(() => {
    const stop = (e: Event) => e.preventDefault();
    const onTouch = (e: TouchEvent) => { if (e.touches.length > 1) e.preventDefault(); };
    const onWheel = (e: WheelEvent) => { if (e.ctrlKey || e.metaKey) e.preventDefault(); };
    const onKey = (e: KeyboardEvent) => {
      if ((e.ctrlKey || e.metaKey) && ['+', '-', '=', '0', '_'].includes(e.key)) e.preventDefault();
    };
    document.addEventListener('gesturestart', stop, { passive: false });
    document.addEventListener('gesturechange', stop, { passive: false });
    document.addEventListener('touchmove', onTouch, { passive: false });
    window.addEventListener('wheel', onWheel, { passive: false });
    window.addEventListener('keydown', onKey);
    return () => {
      document.removeEventListener('gesturestart', stop);
      document.removeEventListener('gesturechange', stop);
      document.removeEventListener('touchmove', onTouch);
      window.removeEventListener('wheel', onWheel);
      window.removeEventListener('keydown', onKey);
    };
  }, []);
  return null;
}

function isStandalone() {
  return (
    window.matchMedia('(display-mode: standalone)').matches ||
    (navigator as Navigator & { standalone?: boolean }).standalone === true
  );
}

/** Botón "Instalar app": en Android/PC abre el instalador; en iPhone muestra cómo hacerlo. */
export function InstallAppButton({ className = '' }: { className?: string }) {
  const { t } = useT();
  const [deferred, setDeferred] = useState<InstallEvent | null>(null);
  const ios = useDelNavegador(() => /iphone|ipad|ipod/i.test(navigator.userAgent), false);
  const [showIosHelp, setShowIosHelp] = useState(false);
  // Ya instalada (abierta como app) o recién instalada: el botón no se muestra (en el servidor tampoco)
  const standalone = useDelNavegador(isStandalone, true);
  const [justInstalled, setInstalled] = useState(false);
  const installed = standalone || justInstalled;

  useEffect(() => {
    const onPrompt = (e: Event) => { e.preventDefault(); setDeferred(e as InstallEvent); };
    const onInstalled = () => { setInstalled(true); setDeferred(null); };
    window.addEventListener('beforeinstallprompt', onPrompt);
    window.addEventListener('appinstalled', onInstalled);
    return () => {
      window.removeEventListener('beforeinstallprompt', onPrompt);
      window.removeEventListener('appinstalled', onInstalled);
    };
  }, []);

  if (installed || (!deferred && !ios)) return null;

  const onClick = async () => {
    if (deferred) {
      await deferred.prompt();
      await deferred.userChoice;
      setDeferred(null);
    } else {
      setShowIosHelp(true);
    }
  };

  return (
    <>
      <button type="button" onClick={onClick} className={className}>
        📲 {t('pwa.install')}
      </button>
      {showIosHelp && (
        <div className="fixed inset-0 z-50 flex items-end justify-center bg-black/50 p-4 sm:items-center" onClick={() => setShowIosHelp(false)}>
          <div className="w-full max-w-sm rounded-2xl bg-white p-5 text-blue-900 shadow-xl dark:bg-slate-900 dark:text-white" onClick={(e) => e.stopPropagation()}>
            <p className="text-lg font-bold">{t('pwa.iosTitle')}</p>
            <p className="mt-2 text-sm text-slate-600 dark:text-slate-300">{t('pwa.iosSteps')}</p>
            <button type="button" onClick={() => setShowIosHelp(false)} className="mt-4 w-full rounded-xl bg-blue-600 py-2.5 text-sm font-bold text-white cursor-pointer">
              {t('pwa.close')}
            </button>
          </div>
        </div>
      )}
    </>
  );
}
