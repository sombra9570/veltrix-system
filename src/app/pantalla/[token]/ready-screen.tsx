'use client';
import { useEffect, useRef, useState } from 'react';
import { supabase } from '../../../lib/supabase';
import { useT } from '../../i18n';
import { money } from '../../dashboard/_nucleo/datos/format';
import { storeImageUrl } from '../../dashboard/_nucleo/datos/image';

type Product = { name: string; price: number; photo: string };
type Data = { name: string; currency?: string; brand?: boolean; ready: (number | string)[]; products?: Product[] };

/**
 * Pantalla para la TV del local. Arriba pasan en horizontal los productos que hoy se pueden pedir (foto, nombre y precio);
 * abajo, la franja con el último pedido listo para retirar. Se actualiza sola.
 * Si el negocio lo permite (Servicios del restaurante), al pie salen el nombre de la app y la hora local.
 */
export function ReadyScreen({ token }: { token: string }) {
  const { t, lang } = useT();
  const [d, setD] = useState<Data | null | undefined>(undefined);
  const prevReady = useRef<(number | string)[]>([]);
  const [fresh, setFresh] = useState<(number | string)[]>([]);
  const [clock, setClock] = useState('');
  // Pantalla completa (sin la barra del navegador): el navegador solo lo permite al tocar un botón
  const [full, setFull] = useState(false);
  const [showBtn, setShowBtn] = useState(true);
  useEffect(() => {
    const onChange = () => setFull(!!document.fullscreenElement);
    document.addEventListener('fullscreenchange', onChange);
    // El botón se esconde solo y vuelve al mover el mouse o tocar la pantalla
    let hide = setTimeout(() => setShowBtn(false), 8000);
    const wake = () => { setShowBtn(true); clearTimeout(hide); hide = setTimeout(() => setShowBtn(false), 5000); };
    window.addEventListener('pointermove', wake);
    window.addEventListener('pointerdown', wake);
    window.addEventListener('keydown', wake);
    return () => {
      clearTimeout(hide);
      document.removeEventListener('fullscreenchange', onChange);
      window.removeEventListener('pointermove', wake);
      window.removeEventListener('pointerdown', wake);
      window.removeEventListener('keydown', wake);
    };
  }, []);
  const toggleFull = async () => {
    try {
      if (document.fullscreenElement) await document.exitFullscreen();
      else await document.documentElement.requestFullscreen({ navigationUI: 'hide' });
    } catch { /* el navegador de la TV no lo permite */ }
  };

  useEffect(() => {
    let stop = false;
    const tick = async () => {
      const { data } = await supabase.rpc('public_ready_screen', { p_token: token });
      if (stop) return;
      const v = (data as Data | null) ?? null;
      if (v) {
        const nuevos = v.ready.filter((n) => !prevReady.current.includes(n));
        if (prevReady.current.length || nuevos.length) setFresh(nuevos);
        prevReady.current = v.ready;
      }
      setD(v);
    };
    void tick();
    const id = setInterval(() => { if (document.visibilityState === 'visible') void tick(); }, 5000);
    return () => { stop = true; clearInterval(id); };
  }, [token]);

  // Hora local de la TV, al minuto
  useEffect(() => {
    const set = () => setClock(new Date().toLocaleTimeString(lang, { hour: '2-digit', minute: '2-digit', hourCycle: 'h23' }));
    set();
    let id: ReturnType<typeof setInterval> | undefined;
    const first = setTimeout(() => { set(); id = setInterval(set, 60_000); }, (60 - new Date().getSeconds()) * 1000);
    return () => { clearTimeout(first); if (id) clearInterval(id); };
  }, [lang]);

  if (d === undefined) return <main className="min-h-dvh bg-slate-950" />;
  if (d === null) return <main className="grid min-h-dvh place-items-center bg-slate-950 p-6 text-center text-xl font-bold text-white">{t('scr.invalid')}</main>;

  const products = d.products ?? [];
  // Con pocos productos quedan quietos y centrados; con más, pasan en una cinta continua
  const moving = products.length > 4;
  const belt = moving ? [...products, ...products] : products;
  const secs = Math.max(20, products.length * 5);
  const fmt = (n: number) => money(Number(n), d.currency ?? 'USD', lang);

  return (
    <main className="flex h-dvh flex-col overflow-hidden bg-slate-950 text-white">
      <style>{`@keyframes vx-belt { from { transform: translateX(0); } to { transform: translateX(-50%); } }`}</style>
      <h1 className="px-6 pt-4 text-center text-[clamp(1.5rem,3vw,3.5rem)] font-extrabold">{d.name}</h1>

      {/* Productos disponibles */}
      <section className="flex min-h-0 flex-1 items-center overflow-hidden py-4" aria-label={t('scr.menu')}>
        {products.length === 0 ? (
          <p className="w-full text-center text-xl font-semibold text-slate-400">{t('scr.noProducts')}</p>
        ) : (
          <div className={`flex items-center gap-5 px-5 ${moving ? 'w-max' : 'w-full justify-center'}`}
            style={moving ? { animation: `vx-belt ${secs}s linear infinite` } : undefined}>
            {belt.map((p, i) => (
              <article key={i} aria-hidden={i >= products.length || undefined}
                className="flex w-[26vw] min-w-60 max-w-[36rem] shrink-0 flex-col overflow-hidden rounded-3xl bg-slate-900 shadow-lg">
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img src={storeImageUrl(p.photo) ?? ''} alt="" loading="lazy" className="aspect-square w-full shrink-0 bg-slate-800 object-cover" />
                <div className="flex items-center justify-between gap-2 px-3 py-2">
                  <p className="line-clamp-1 min-w-0 text-[clamp(0.95rem,1.3vw,1.75rem)] font-bold leading-tight">{p.name}</p>
                  <p className="shrink-0 rounded-lg bg-amber-400 px-2 py-0.5 text-[clamp(0.95rem,1.3vw,1.75rem)] font-black text-slate-950">{fmt(p.price)}</p>
                </div>
              </article>
            ))}
          </div>
        )}
      </section>

      {/* Franja del pedido listo: solo el último; cuando cocina termina el siguiente, el anterior sale de la pantalla */}
      <section className="flex shrink-0 items-center justify-center gap-[3vw] border-t-4 border-emerald-500 bg-emerald-950 px-5 py-3">
        <h2 className="text-[clamp(1.25rem,2.4vw,3rem)] font-extrabold uppercase tracking-wide text-emerald-300">✅ {t('scr.readyOne')}</h2>
        {d.ready.length === 0 ? <span className="text-[clamp(2.5rem,5vw,6.5rem)] font-black text-emerald-800">—</span>
          : d.ready.map((n) => (
            <span key={n} className={`min-w-[9vw] rounded-2xl px-6 py-1 text-center text-[clamp(2.5rem,6vw,8rem)] font-black leading-none ${fresh.includes(n) ? 'animate-pulse bg-emerald-400 text-slate-950' : 'bg-emerald-600 text-white'}`}>{n}</span>
          ))}
      </section>

      {/* Pie: nombre de la app y hora local (si el negocio lo permite) */}
      {d.brand !== false && (
        <footer className="flex shrink-0 items-center justify-between bg-black px-5 py-1.5 text-[clamp(0.875rem,1.2vw,1.5rem)] font-semibold text-slate-400">
          <span>Veltrix</span>
          <span className="tabular-nums text-white">🕒 {clock}</span>
        </footer>
      )}
      {/* Pantalla completa: solo un ícono discreto que aparece al mover el mouse o el control */}
      <button type="button" onClick={toggleFull} aria-label={full ? t('scr.exitFull') : t('scr.full')} title={full ? t('scr.exitFull') : t('scr.full')}
        className={`fixed bottom-12 right-4 z-10 grid h-11 w-11 place-items-center rounded-xl bg-white/10 text-white/80 backdrop-blur transition-opacity duration-500 hover:bg-white/20 cursor-pointer ${showBtn ? 'opacity-100' : 'pointer-events-none opacity-0'}`}>
        <svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
          {full
            ? <path d="M9 4v5H4M15 4v5h5M9 20v-5H4M15 20v-5h5" />
            : <path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5" />}
        </svg>
      </button>
    </main>
  );
}
