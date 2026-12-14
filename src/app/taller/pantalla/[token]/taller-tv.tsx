'use client';
// Tablero del taller para la TV: las órdenes abiertas en columnas por estado (vehículo, placa y técnico, sin datos del
// cliente). Usa el mismo enlace de la sucursal que la pantalla de pedidos listos y se actualiza sola cada 5 segundos.
import { useEffect, useState } from 'react';
import { supabase } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import type { Status } from '../../../dashboard/_rubros/taller/tipos';

type Row = { no: string; status: Status; asset: string | null; plate: string | null; technician: string | null; promised_at: string | null };
type Data = { name: string; orders: Row[] };

const COLUMNS: { key: DictKey; at: Status[]; cls: string }[] = [
  { key: 'shop.s.received', at: ['received', 'diagnosing'], cls: 'border-slate-500' },
  { key: 'shop.s.waiting_approval', at: ['waiting_approval', 'waiting_parts'], cls: 'border-amber-400' },
  { key: 'shop.s.in_progress', at: ['in_progress'], cls: 'border-blue-500' },
  { key: 'shop.s.done', at: ['done'], cls: 'border-emerald-500' },
];

export function TallerTv({ token }: { token: string }) {
  const { t, lang } = useT();
  const [d, setD] = useState<Data | null | undefined>(undefined);
  useEffect(() => {
    let stop = false;
    const tick = async () => {
      const { data } = await supabase.rpc('public_workshop_screen', { p_token: token });
      if (!stop) setD((data as Data | null) ?? null);
    };
    void tick();
    const id = setInterval(() => { if (document.visibilityState === 'visible') void tick(); }, 5000);
    return () => { stop = true; clearInterval(id); };
  }, [token]);

  if (d === undefined) return <main className="min-h-dvh bg-slate-950" />;
  if (d === null) return <main className="grid min-h-dvh place-items-center bg-slate-950 p-6 text-center text-xl font-bold text-white">{t('scr.invalid')}</main>;
  return (
    <main className="flex h-dvh flex-col overflow-hidden bg-slate-950 p-4 text-white">
      <h1 className="pb-3 text-center text-[clamp(1.25rem,2.5vw,3rem)] font-extrabold">🔧 {d.name}</h1>
      <div className="grid min-h-0 flex-1 grid-cols-2 gap-3 lg:grid-cols-4">
        {COLUMNS.map((c) => {
          const rows = d.orders.filter((o) => c.at.includes(o.status));
          return (
            <section key={c.key} className={`flex min-h-0 flex-col rounded-2xl border-t-4 bg-slate-900 p-3 ${c.cls}`}>
              <h2 className="pb-2 text-[clamp(1rem,1.6vw,1.75rem)] font-extrabold">{t(c.key)} · {rows.length}</h2>
              <ul className="min-h-0 flex-1 space-y-2 overflow-hidden">
                {rows.map((o) => (
                  <li key={o.no} className="rounded-xl bg-slate-800 p-3">
                    <p className="truncate text-[clamp(1rem,1.4vw,1.6rem)] font-bold">{o.plate ?? o.no}</p>
                    <p className="truncate text-[clamp(.8rem,1vw,1.1rem)] text-slate-300">{[o.asset, o.technician].filter(Boolean).join(' · ')}</p>
                    {o.promised_at && <p className="text-[clamp(.75rem,.9vw,1rem)] text-slate-400">📅 {new Date(o.promised_at).toLocaleString(lang, { dateStyle: 'short', timeStyle: 'short' })}</p>}
                  </li>
                ))}
              </ul>
            </section>
          );
        })}
      </div>
    </main>
  );
}
