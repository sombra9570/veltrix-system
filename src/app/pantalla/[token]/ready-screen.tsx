'use client';
import { useEffect, useRef, useState } from 'react';
import { supabase } from '../../../lib/supabase';
import { useT } from '../../i18n';
import { money } from '../../dashboard/format';
import { storeImageUrl } from '../../dashboard/image';

type Product = { name: string; price: number; photo: string };
type Data = { name: string; currency?: string; brand?: boolean; preparing: number[]; ready: number[]; products?: Product[] };

/**
 * Pantalla para la TV del local. Arriba pasan en horizontal los productos que hoy se pueden pedir (foto, nombre y precio);
 * abajo, la franja con los números de pedido en preparación y listos para retirar. Se actualiza sola.
 * Si el negocio lo permite (Servicios del restaurante), al pie salen el nombre de la app y la hora local.
 */
export function ReadyScreen({ token }: { token: string }) {
  const { t, lang } = useT();
  const [d, setD] = useState<Data | null | undefined>(undefined);
  const prevReady = useRef<number[]>([]);
  const [fresh, setFresh] = useState<number[]>([]);
  const [clock, setClock] = useState('');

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
                className="flex w-[22vw] min-w-56 max-w-sm shrink-0 flex-col overflow-hidden rounded-3xl bg-slate-900 shadow-lg">
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img src={storeImageUrl(p.photo) ?? ''} alt="" loading="lazy" className="aspect-[4/3] w-full shrink-0 bg-slate-800 object-cover" />
                <div className="space-y-2 p-4">
                  <p className="line-clamp-2 min-h-[2.5em] text-[clamp(1.25rem,2.1vw,2.75rem)] font-extrabold leading-[1.25]">{p.name}</p>
                  <p className="inline-block rounded-xl bg-amber-400 px-3 py-1 text-[clamp(1.25rem,2.2vw,2.75rem)] font-black text-slate-950">{fmt(p.price)}</p>
                </div>
              </article>
            ))}
          </div>
        )}
      </section>

      {/* Franja de pedidos: en preparación y listos para retirar */}
      <section className="grid shrink-0 grid-cols-[1fr_2fr] border-t-4 border-emerald-500 bg-slate-900">
        <div className="min-w-0 border-e border-slate-800 px-5 py-4">
          <h2 className="text-[clamp(1rem,1.8vw,2.25rem)] font-extrabold uppercase tracking-wide text-amber-300">⏳ {t('scr.preparing')}</h2>
          <div className="mt-2 flex flex-wrap gap-2.5">
            {d.preparing.length === 0 ? <span className="text-2xl font-bold text-slate-600">—</span>
              : d.preparing.map((n) => <span key={n} className="min-w-16 rounded-xl bg-slate-800 px-3 py-1 text-center text-[clamp(1.75rem,3vw,4rem)] font-extrabold">{n}</span>)}
          </div>
        </div>
        <div className="min-w-0 bg-emerald-950 px-5 py-4">
          <h2 className="text-[clamp(1rem,1.8vw,2.25rem)] font-extrabold uppercase tracking-wide text-emerald-300">✅ {t('scr.ready')}</h2>
          <div className="mt-2 flex flex-wrap gap-3">
            {d.ready.length === 0 ? <span className="text-2xl font-bold text-emerald-800">—</span>
              : d.ready.map((n) => (
                <span key={n} className={`min-w-20 rounded-2xl px-4 py-1.5 text-center text-[clamp(2.25rem,4.5vw,6rem)] font-black ${fresh.includes(n) ? 'animate-pulse bg-emerald-400 text-slate-950' : 'bg-emerald-700'}`}>{n}</span>
              ))}
          </div>
        </div>
      </section>

      {/* Pie: nombre de la app y hora local (si el negocio lo permite) */}
      {d.brand !== false && (
        <footer className="flex shrink-0 items-center justify-between bg-black px-5 py-1.5 text-[clamp(0.875rem,1.2vw,1.5rem)] font-semibold text-slate-400">
          <span>Veltrix</span>
          <span className="tabular-nums text-white">🕒 {clock}</span>
        </footer>
      )}
    </main>
  );
}
