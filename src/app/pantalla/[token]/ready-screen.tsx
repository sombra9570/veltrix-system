'use client';
import { useEffect, useRef, useState } from 'react';
import { supabase } from '../../../lib/supabase';
import { useT } from '../../i18n';

type Data = { name: string; preparing: number[]; ready: number[] };

/** Pantalla para la TV del local: números en preparación y listos para retirar. Se actualiza sola. */
export function ReadyScreen({ token }: { token: string }) {
  const { t } = useT();
  const [d, setD] = useState<Data | null | undefined>(undefined);
  const prevReady = useRef<number[]>([]);
  const [fresh, setFresh] = useState<number[]>([]);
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

  if (d === undefined) return <main className="min-h-dvh bg-slate-950" />;
  if (d === null) return <main className="grid min-h-dvh place-items-center bg-slate-950 p-6 text-center text-xl font-bold text-white">{t('scr.invalid')}</main>;
  return (
    <main className="flex min-h-dvh flex-col bg-slate-950 p-6 text-white">
      <h1 className="text-center text-3xl font-extrabold sm:text-5xl">{d.name}</h1>
      <div className="mt-6 grid flex-1 gap-6 md:grid-cols-2">
        <section className="rounded-3xl bg-slate-900 p-6">
          <h2 className="text-center text-2xl font-extrabold text-amber-300 sm:text-4xl">⏳ {t('scr.preparing')}</h2>
          <div className="mt-6 flex flex-wrap justify-center gap-4">
            {d.preparing.map((n) => <span key={n} className="min-w-24 rounded-2xl bg-slate-800 px-5 py-3 text-center text-4xl font-extrabold sm:text-6xl">{n}</span>)}
          </div>
        </section>
        <section className="rounded-3xl bg-emerald-950 p-6">
          <h2 className="text-center text-2xl font-extrabold text-emerald-300 sm:text-4xl">✅ {t('scr.ready')}</h2>
          <div className="mt-6 flex flex-wrap justify-center gap-4">
            {d.ready.map((n) => <span key={n} className={`min-w-24 rounded-2xl px-5 py-3 text-center text-4xl font-extrabold sm:text-6xl ${fresh.includes(n) ? 'animate-pulse bg-emerald-500 text-slate-950' : 'bg-emerald-700'}`}>{n}</span>)}
          </div>
        </section>
      </div>
    </main>
  );
}
