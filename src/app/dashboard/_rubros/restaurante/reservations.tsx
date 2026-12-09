'use client';
import { useCallback, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { isoDay } from '../../_nucleo/interfaz/sheet';
import { useLive } from '../../_nucleo/datos/live';
import { friendlyError, type ErrorRule, type Translate } from '../../_nucleo/datos/errores';
import { useLoadOnOpen, useAhora } from '../../../../lib/hooks';

type Res = { id: string; table_id: string | null; table: string | null; name: string; phone: string | null; guests: number; at: string; notes: string | null; status: 'booked' | 'seated' | 'cancelled' | 'no_show' };
type Form = { id: string | null; name: string; phone: string; guests: string; at: string; table: string; notes: string };

const pad = (n: number) => String(n).padStart(2, '0');
/** Fecha y hora local para <input type="datetime-local"> */
const localDT = (d: Date) => `${isoDay(d)}T${pad(d.getHours())}:${pad(d.getMinutes())}`;

/** Errores de reservas (además de los comunes) */
const RES_ERRORS: ErrorRule[] = [
  { match: 'RES_CONFLICT', key: 'res.e.conflict' },
  { match: 'RES_TIME', key: 'res.e.time' },
  { match: 'RES_NAME', key: 'res.e.name' },
  { match: 'RES_GUESTS', key: 'res.e.guests' },
  { match: 'RES_CLOSED', key: 'res.e.closed' },
  { match: 'TABLE_BUSY', key: 'rest.busy' },
];
export const resError = (m: string, t: Translate) => friendlyError(m, t, RES_ERRORS);

/** Reservas de mesa del día: anotar, sentar al cliente (abre la mesa), "no vino" o cancelar. */
export function ReservationsPanel({ branchId, tables, onSeat, flash }: {
  branchId: string;
  tables: { id: string; name: string; active: boolean; order_id: string | null }[];
  onSeat: (tableId: string, guests: number) => Promise<void>;
  flash: (ok: boolean, text: string) => void;
}) {
  const { t, lang } = useT();
  const [day, setDay] = useState(() => isoDay(new Date()));
  const ahora = useAhora();
  const [data, setData] = useState<{ can: boolean; items: Res[] } | null>(null);
  const [form, setForm] = useState<Form | null>(null);
  const [busy, setBusy] = useState(false);

  const load = useCallback(async () => {
    if (!branchId) return;
    try { setData(await rpc<{ can: boolean; items: Res[] }>('reservations_list', { p_branch: branchId, p_day: day })); } catch { setData({ can: false, items: [] }); }
  }, [branchId, day]);
  useLoadOnOpen(load);
  useLive('tables', load);

  const today = isoDay(new Date(ahora));
  const tomorrow = isoDay(new Date(ahora + 86400000));
  const time = (iso: string) => new Date(iso).toLocaleTimeString(lang, { hour: '2-digit', minute: '2-digit' });

  const startNew = () => {
    const d = new Date(`${day}T20:00`);
    if (day === today) { const n = new Date(Date.now() + 60 * 60000); n.setMinutes(n.getMinutes() < 30 ? 30 : 60, 0, 0); d.setTime(n.getTime()); }
    setForm({ id: null, name: '', phone: '', guests: '2', at: localDT(d), table: '', notes: '' });
  };

  const save = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!form) return;
    setBusy(true);
    try {
      await rpc('save_reservation', {
        p_id: form.id, p_branch: branchId, p_table: form.table || null, p_name: form.name, p_phone: form.phone,
        p_guests: parseInt(form.guests, 10) || 0, p_at: new Date(form.at).toISOString(), p_notes: form.notes,
      });
      flash(true, t('res.saved'));
      setDay(form.at.slice(0, 10));
      setForm(null);
      await load();
    } catch (err) { flash(false, resError((err as Error).message, t)); }
    finally { setBusy(false); }
  };

  const setStatus = async (r: Res, status: 'seated' | 'cancelled' | 'no_show') => {
    setBusy(true);
    try {
      if (status === 'seated' && r.table_id) {
        const tb = tables.find((x) => x.id === r.table_id);
        if (tb?.order_id) { flash(false, t('rest.busy')); return; }
      }
      await rpc('set_reservation_status', { p_id: r.id, p_status: status });
      if (status === 'seated' && r.table_id) await onSeat(r.table_id, r.guests);
      await load();
    } catch (err) { flash(false, resError((err as Error).message, t)); }
    finally { setBusy(false); }
  };

  const pill: Record<Res['status'], string> = {
    booked: 'bg-blue-100 text-blue-800 dark:bg-blue-500/20 dark:text-blue-200',
    seated: 'bg-emerald-100 text-emerald-800 dark:bg-emerald-500/20 dark:text-emerald-200',
    cancelled: 'bg-slate-100 text-slate-600 dark:bg-slate-800 dark:text-slate-300',
    no_show: 'bg-red-100 text-red-700 dark:bg-red-500/20 dark:text-red-300',
  };

  return (
    <Card className="space-y-3">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h2 className="font-bold">📅 {t('res.title')}</h2>
        {data?.can && !form && <button type="button" onClick={startNew} className={`${ui.btnPrimary} !py-2 text-sm`}>+ {t('res.new')}</button>}
      </div>
      <div className="flex flex-wrap items-center gap-2">
        {[[today, t('res.today')], [tomorrow, t('res.tomorrow')]].map(([d, label]) => (
          <button key={d} type="button" aria-pressed={day === d} onClick={() => setDay(d)}
            className={`rounded-xl px-3 py-1.5 text-sm font-bold cursor-pointer ${day === d ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>{label}</button>
        ))}
        <input type="date" value={day} onChange={(e) => e.target.value && setDay(e.target.value)} className={`${ui.input} !w-auto !py-1.5`} aria-label={t('res.day')} />
      </div>

      {form && (
        <form onSubmit={save} className="grid grid-cols-2 gap-3 rounded-xl border border-blue-200 bg-blue-50/50 p-3 dark:border-blue-500/20 dark:bg-blue-500/5">
          <div className="col-span-2">
            <label className={ui.label}>{t('res.name')}</label>
            <input required autoFocus value={form.name} maxLength={80} onChange={(e) => setForm({ ...form, name: e.target.value })} className={ui.input} />
          </div>
          <div>
            <label className={ui.label}>{t('res.phone')}</label>
            <input type="tel" inputMode="tel" value={form.phone} maxLength={30} onChange={(e) => setForm({ ...form, phone: e.target.value })} className={ui.input} />
          </div>
          <div>
            <label className={ui.label}>{t('res.guests')}</label>
            <input inputMode="numeric" value={form.guests} onChange={(e) => setForm({ ...form, guests: e.target.value.replace(/\D/g, '').slice(0, 3) })} className={ui.input} />
          </div>
          <div className="col-span-2 sm:col-span-1">
            <label className={ui.label}>{t('res.at')}</label>
            <input required type="datetime-local" value={form.at} onChange={(e) => setForm({ ...form, at: e.target.value })} className={ui.input} />
          </div>
          <div className="col-span-2 sm:col-span-1">
            <label className={ui.label}>{t('res.table')}</label>
            <select value={form.table} onChange={(e) => setForm({ ...form, table: e.target.value })} className={ui.input}>
              <option value="">{t('res.anyTable')}</option>
              {tables.filter((x) => x.active).map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
            </select>
          </div>
          <div className="col-span-2">
            <label className={ui.label}>{t('res.notes')}</label>
            <input value={form.notes} maxLength={300} onChange={(e) => setForm({ ...form, notes: e.target.value })} className={ui.input} />
          </div>
          <div className="col-span-2 grid grid-cols-2 gap-2">
            <button type="button" onClick={() => setForm(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
            <button type="submit" disabled={busy} className={ui.btnPrimary}>{t('prod.save')}</button>
          </div>
        </form>
      )}

      {data === null ? <div className="h-16 animate-pulse rounded-xl bg-slate-100 dark:bg-slate-800" /> : data.items.length === 0 ? (
        <p className={`text-sm ${ui.muted}`}>{t('res.empty')}</p>
      ) : (
        <ul className="divide-y divide-slate-200 dark:divide-slate-800">
          {data.items.map((r) => (
            <li key={r.id} className="space-y-2 py-2.5">
              <div className="flex items-start gap-3">
                <span className="w-14 shrink-0 text-lg font-extrabold text-blue-700 dark:text-blue-300">{time(r.at)}</span>
                <span className="min-w-0 flex-1">
                  <span className="block font-bold [overflow-wrap:anywhere]">{r.name}</span>
                  <span className={`block text-xs ${ui.muted}`}>👤 {r.guests}{r.table ? ` · ${r.table}` : ''}{r.phone ? ` · ${r.phone}` : ''}</span>
                  {r.notes && <span className={`block text-xs ${ui.muted}`}>📝 {r.notes}</span>}
                </span>
                <span className={`shrink-0 rounded-full px-2 py-0.5 text-xs font-bold ${pill[r.status]}`}>{t(`res.st.${r.status}` as DictKey)}</span>
              </div>
              {r.status === 'booked' && (
                <div className="flex flex-wrap gap-2 ps-[4.25rem]">
                  <button type="button" disabled={busy} onClick={() => setStatus(r, 'seated')} className="rounded-lg bg-emerald-600 px-3 py-1.5 text-xs font-bold text-white cursor-pointer">✅ {t('res.seat')}</button>
                  {data.can && <button type="button" disabled={busy} onClick={() => setForm({ id: r.id, name: r.name, phone: r.phone ?? '', guests: String(r.guests), at: localDT(new Date(r.at)), table: r.table_id ?? '', notes: r.notes ?? '' })} className={`${ui.btnGhost} !min-h-0 !px-3 !py-1.5 text-xs`}>{t('prod.edit')}</button>}
                  {data.can && <button type="button" disabled={busy} onClick={() => setStatus(r, 'no_show')} className={`${ui.btnGhost} !min-h-0 !px-3 !py-1.5 text-xs`}>{t('res.noShow')}</button>}
                  {data.can && <button type="button" disabled={busy} onClick={() => setStatus(r, 'cancelled')} className="rounded-lg border border-red-300 px-3 py-1.5 text-xs font-bold text-red-700 cursor-pointer dark:border-red-500/40 dark:text-red-300">{t('res.cancel')}</button>}
                </div>
              )}
            </li>
          ))}
        </ul>
      )}
    </Card>
  );
}
