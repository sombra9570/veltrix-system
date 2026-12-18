'use client';
// Hotel: calendario de reservas (habitaciones × días) y reserva nueva.
// La base no deja reservar una habitación ocupada en esas fechas (el día que sale uno puede llegar otro).
import { useCallback, useEffect, useState, type ReactElement } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { Loading } from '../../_nucleo/interfaz/fit';
import { parseAmount } from '../../_nucleo/datos/format';
import { CHANNELS, hotelError, nightsBetween, plusDays, type BoardStay, type Channel, type HotelBranch, type Room } from './tipos';

const DAYS = 14;
const tone: Record<string, string> = {
  reserved: 'bg-blue-500/80 text-white',
  in_house: 'bg-emerald-600 text-white',
  checked_out: 'bg-slate-400/70 text-white',
};

export function Reservas({ branch, rooms, onOpen, flash, fmt, soloLectura }: {
  branch: HotelBranch; rooms: Room[]; onOpen: (stayId: string) => void;
  flash: (ok: boolean, text: string) => void; fmt: (n: number) => string; soloLectura: boolean;
}) {
  const { t, lang } = useT();
  const [from, setFrom] = useState(branch.today);
  const [board, setBoard] = useState<{ key: string; stays: BoardStay[] } | null>(null);
  const [form, setForm] = useState<{ room: string; arrival: string; departure: string; name: string; phone: string; adults: string; children: string; channel: Channel; notes: string; rate: string } | null>(null);
  const [busy, setBusy] = useState(false);
  const canReserve = !!branch.perms['hotel.reserve'] && !soloLectura;
  const key = `${branch.id}|${from}`;

  const load = useCallback(() => {
    rpc<BoardStay[]>('hotel_board', { p_branch: branch.id, p_from: from, p_days: DAYS })
      .then((x) => setBoard({ key, stays: x ?? [] }))
      .catch((e) => { setBoard({ key, stays: [] }); flash(false, hotelError((e as Error).message, t)); });
  }, [branch.id, from, key, flash, t]);
  useEffect(() => { load(); }, [load]);

  const days = Array.from({ length: DAYS }, (_, i) => plusDays(from, i));
  const head = (d: string) => new Date(`${d}T12:00:00`).toLocaleDateString(lang, { weekday: 'narrow', day: 'numeric' });

  const startNew = (room: string, arrival: string) => {
    if (!canReserve) return;
    const r = rooms.find((x) => x.id === room);
    setForm({ room, arrival, departure: plusDays(arrival, 1), name: '', phone: '', adults: '1', children: '0', channel: 'phone', notes: '', rate: r ? String(r.rate) : '' });
  };

  const save = async () => {
    if (!form) return;
    const r = rooms.find((x) => x.id === form.room);
    const rate = parseAmount(form.rate || '');
    const changed = !!branch.perms['hotel.rate'] && r && !Number.isNaN(rate) && rate !== Number(r.rate);
    setBusy(true);
    try {
      const id = await rpc<string>('hotel_reserve', {
        p_branch: branch.id, p_room: form.room, p_arrival: form.arrival, p_departure: form.departure,
        p_name: form.name.trim(), p_phone: form.phone.trim() || null,
        p_adults: Number(form.adults) || 1, p_children: Number(form.children) || 0, p_channel: form.channel,
        p_notes: form.notes.trim() || null, p_rate: changed ? rate : null,
      });
      flash(true, t('hotel.reserved', { room: r?.number ?? '' }));
      setForm(null); load(); onOpen(id);
    } catch (e) {
      flash(false, hotelError((e as Error).message, t));
    } finally {
      setBusy(false);
    }
  };

  const stays = board?.key === key ? board.stays : null;
  const field = (label: string, node: ReactElement) => <div><label className={ui.label}>{label}</label>{node}</div>;
  const formRoom = form ? rooms.find((x) => x.id === form.room) : undefined;
  const nights = form && form.departure > form.arrival ? nightsBetween(form.arrival, form.departure) : 0;

  return (
    <div className="space-y-3">
      <div className="flex flex-wrap items-center gap-2">
        <button type="button" onClick={() => setFrom(plusDays(from, -7))} className={`${ui.btnGhost} !py-2 text-sm`}>‹</button>
        <input type="date" value={from} onChange={(e) => e.target.value && setFrom(e.target.value)} aria-label={t('sales.from')} className={`${ui.input} !w-auto !py-2`} />
        <button type="button" onClick={() => setFrom(plusDays(from, 7))} className={`${ui.btnGhost} !py-2 text-sm`}>›</button>
        {from !== branch.today && <button type="button" onClick={() => setFrom(branch.today)} className={`${ui.btnGhost} !py-2 text-sm`}>{t('hotel.today')}</button>}
        {canReserve && rooms.length > 0 && !form && (
          <button type="button" onClick={() => startNew(rooms[0].id, branch.today)} className={`${ui.btnPrimary} ms-auto !py-2 text-sm`}>➕ {t('hotel.newReservation')}</button>
        )}
      </div>

      {form && (
        <Card className="space-y-3">
          <h3 className="font-bold">{t('hotel.newReservation')}</h3>
          <div className="grid grid-cols-2 gap-2">
            {field(t('hotel.room'), (
              <select value={form.room} onChange={(e) => { const r = rooms.find((x) => x.id === e.target.value); setForm({ ...form, room: e.target.value, rate: r ? String(r.rate) : form.rate }); }} className={ui.input}>
                {rooms.filter((r) => r.hk_status !== 'out_of_service').map((r) => <option key={r.id} value={r.id}>{r.number} · {r.type} · {fmt(r.rate)}</option>)}
              </select>
            ))}
            {field(t('hotel.channel'), (
              <select value={form.channel} onChange={(e) => setForm({ ...form, channel: e.target.value as Channel })} className={ui.input}>
                {CHANNELS.map((c) => <option key={c} value={c}>{t(`hotel.ch.${c}` as DictKey)}</option>)}
              </select>
            ))}
            {field(t('hotel.arrival'), <input type="date" min={branch.today} value={form.arrival} onChange={(e) => setForm({ ...form, arrival: e.target.value, departure: e.target.value >= form.departure ? plusDays(e.target.value, 1) : form.departure })} className={ui.input} />)}
            {field(t('hotel.departure'), <input type="date" min={plusDays(form.arrival, 1)} value={form.departure} onChange={(e) => setForm({ ...form, departure: e.target.value })} className={ui.input} />)}
            {field(t('hotel.guestName'), <input value={form.name} maxLength={120} onChange={(e) => setForm({ ...form, name: e.target.value })} className={ui.input} />)}
            {field(t('cust.phone'), <input type="tel" value={form.phone} maxLength={30} onChange={(e) => setForm({ ...form, phone: e.target.value })} className={ui.input} />)}
            {field(t('hotel.adults'), <input inputMode="numeric" value={form.adults} onChange={(e) => setForm({ ...form, adults: e.target.value })} className={ui.input} />)}
            {field(t('hotel.children'), <input inputMode="numeric" value={form.children} onChange={(e) => setForm({ ...form, children: e.target.value })} className={ui.input} />)}
            {branch.perms['hotel.rate'] && field(t('hotel.rateNight'), <input inputMode="decimal" value={form.rate} onChange={(e) => setForm({ ...form, rate: e.target.value })} className={ui.input} />)}
          </div>
          {field(t('pos.notes'), <input value={form.notes} maxLength={500} onChange={(e) => setForm({ ...form, notes: e.target.value })} className={ui.input} />)}
          {formRoom && nights > 0 && (
            <p className="text-sm">{t('hotel.nightsN', { n: nights })} · <b>{fmt(nights * (branch.perms['hotel.rate'] ? (parseAmount(form.rate || '') || 0) : Number(formRoom.rate)))}</b></p>
          )}
          <div className="flex gap-2">
            <button type="button" disabled={busy || !form.name.trim() || nights <= 0} onClick={save} className={`${ui.btnPrimary} flex-1`}>{busy ? t('common.wait') : t('hotel.reserve')}</button>
            <button type="button" onClick={() => setForm(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
          </div>
        </Card>
      )}

      {!stays ? <Loading /> : rooms.length === 0 ? (
        <Card><p className={`text-sm ${ui.muted}`}>{t('hotel.noRooms')}</p></Card>
      ) : (
        <Card className="overflow-x-auto !p-0">
          <table className="w-full min-w-[640px] border-collapse text-xs">
            <thead>
              <tr>
                <th className="sticky start-0 bg-white p-2 text-start dark:bg-slate-900">{t('hotel.room')}</th>
                {days.map((d) => <th key={d} className={`p-1 text-center font-semibold ${d === branch.today ? 'text-blue-600 dark:text-blue-400' : ui.muted}`}>{head(d)}</th>)}
              </tr>
            </thead>
            <tbody>
              {rooms.map((r) => (
                <tr key={r.id} className="border-t border-slate-200 dark:border-slate-800">
                  <td className="sticky start-0 bg-white p-2 font-bold dark:bg-slate-900">{r.number}<span className={`block font-normal ${ui.muted}`}>{r.type}</span></td>
                  {days.map((d) => {
                    const st = stays.find((x) => x.room_id === r.id && x.arrival <= d && d < x.departure);
                    if (st) {
                      const first = st.arrival === d || d === from;
                      return (
                        <td key={d} className="p-0.5">
                          <button type="button" onClick={() => onOpen(st.id)} title={`${st.guest} · ${t(`hotel.st.${st.status}` as DictKey)}`}
                            className={`h-8 w-full truncate rounded px-1 text-start text-[11px] font-semibold ${tone[st.status] ?? ''}`}>
                            {first ? st.guest : ''}
                          </button>
                        </td>
                      );
                    }
                    const off = r.hk_status === 'out_of_service';
                    return (
                      <td key={d} className="p-0.5">
                        <button type="button" disabled={!canReserve || off || d < branch.today} onClick={() => startNew(r.id, d)}
                          aria-label={`${r.number} ${d}`}
                          className={`h-8 w-full rounded border border-dashed ${off ? 'border-red-300 bg-red-50 dark:border-red-500/30 dark:bg-red-500/10' : 'border-slate-200 hover:bg-blue-50 dark:border-slate-800 dark:hover:bg-blue-500/10'}`} />
                      </td>
                    );
                  })}
                </tr>
              ))}
            </tbody>
          </table>
        </Card>
      )}
    </div>
  );
}
