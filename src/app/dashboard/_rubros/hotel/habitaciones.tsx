'use client';
// Hotel: tipos de habitación con su tarifa por noche, y las habitaciones (número, piso y tipo). Permiso "Habitaciones y tarifas".
import { useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { parseAmount } from '../../_nucleo/datos/format';
import { hotelError, type Room, type RoomType } from './tipos';

export function Habitaciones({ branchId, types, rooms, onChanged, flash, fmt, soloLectura }: {
  branchId: string; types: RoomType[]; rooms: Room[]; onChanged: () => void;
  flash: (ok: boolean, text: string) => void; fmt: (n: number) => string; soloLectura: boolean;
}) {
  const { t } = useT();
  const [busy, setBusy] = useState(false);
  const [type, setType] = useState<{ id: string | null; name: string; capacity: string; rate: string } | null>(null);
  const [room, setRoom] = useState<{ id: string | null; number: string; floor: string; type: string } | null>(null);

  const run = async (fn: () => Promise<unknown>, ok: string, after: () => void) => {
    setBusy(true);
    try { await fn(); flash(true, ok); after(); onChanged(); }
    catch (e) { flash(false, hotelError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  const saveType = () => {
    if (!type) return;
    const rate = parseAmount(type.rate || '');
    if (Number.isNaN(rate) || rate < 0) return flash(false, t('cash.invalidAmount'));
    void run(() => rpc('hotel_room_type_save', { p_id: type.id, p_branch: branchId, p_name: type.name.trim(), p_capacity: Number(type.capacity) || 2, p_rate: rate }),
      t('hotel.typeSaved'), () => setType(null));
  };
  const saveRoom = () => {
    if (!room) return;
    void run(() => rpc('hotel_room_save', { p_id: room.id, p_branch: branchId, p_type: room.type, p_number: room.number.trim(), p_floor: room.floor.trim() || null }),
      t('hotel.roomSaved'), () => setRoom(null));
  };
  const removeType = (x: RoomType) => {
    if (!window.confirm(t('hotel.removeAsk', { name: x.name }))) return;
    void run(() => rpc('hotel_room_type_remove', { p_id: x.id }), t('hotel.removed'), () => setType(null));
  };
  const removeRoom = (x: Room) => {
    if (!window.confirm(t('hotel.removeAsk', { name: x.number }))) return;
    void run(() => rpc('hotel_room_remove', { p_id: x.id }), t('hotel.removed'), () => setRoom(null));
  };

  const edit = !soloLectura;
  return (
    <div className="space-y-4">
      <Card className="space-y-3">
        <div className="flex items-center justify-between gap-2">
          <h3 className="font-bold">🏷️ {t('hotel.roomTypes')}</h3>
          {edit && !type && <button type="button" onClick={() => setType({ id: null, name: '', capacity: '2', rate: '' })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('hotel.newType')}</button>}
        </div>
        {type && (
          <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
            <div className="grid grid-cols-3 gap-2">
              <div className="col-span-3 sm:col-span-1"><label className={ui.label}>{t('hotel.typeName')}</label><input value={type.name} maxLength={60} onChange={(e) => setType({ ...type, name: e.target.value })} className={ui.input} /></div>
              <div><label className={ui.label}>{t('hotel.capacity')}</label><input inputMode="numeric" value={type.capacity} onChange={(e) => setType({ ...type, capacity: e.target.value })} className={ui.input} /></div>
              <div className="col-span-2 sm:col-span-1"><label className={ui.label}>{t('hotel.rateNight')}</label><input inputMode="decimal" value={type.rate} onChange={(e) => setType({ ...type, rate: e.target.value })} className={ui.input} /></div>
            </div>
            <div className="flex gap-2">
              <button type="button" disabled={busy || !type.name.trim()} onClick={saveType} className={`${ui.btnPrimary} flex-1`}>{busy ? t('common.wait') : t('prod.save')}</button>
              <button type="button" onClick={() => setType(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
            </div>
          </div>
        )}
        {types.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('hotel.noTypes')}</p> : (
          <ul className="divide-y divide-slate-200 dark:divide-slate-800">
            {types.map((x) => (
              <li key={x.id} className="flex items-center justify-between gap-2 py-2 text-sm">
                <span className="min-w-0"><b>{x.name}</b> <span className={ui.muted}>· {x.capacity} 👤 · {t('hotel.roomsCount', { n: x.rooms })}</span></span>
                <span className="flex shrink-0 items-center gap-2">
                  <b>{fmt(x.rate)}</b>
                  {edit && <button type="button" onClick={() => setType({ id: x.id, name: x.name, capacity: String(x.capacity), rate: String(x.rate) })} className={`text-xs ${ui.muted} hover:underline`}>✏️</button>}
                  {edit && x.rooms === 0 && <button type="button" disabled={busy} onClick={() => removeType(x)} aria-label={t('pos.removeItem')} className={`text-xs ${ui.muted} hover:underline`}>✕</button>}
                </span>
              </li>
            ))}
          </ul>
        )}
      </Card>

      <Card className="space-y-3">
        <div className="flex items-center justify-between gap-2">
          <h3 className="font-bold">🛏️ {t('hotel.rooms')}</h3>
          {edit && !room && types.length > 0 && <button type="button" onClick={() => setRoom({ id: null, number: '', floor: '', type: types[0].id })} className={`${ui.btnGhost} !py-1.5 text-sm`}>➕ {t('hotel.newRoom')}</button>}
        </div>
        {room && (
          <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
            <div className="grid grid-cols-3 gap-2">
              <div><label className={ui.label}>{t('hotel.roomNumber')}</label><input value={room.number} maxLength={12} onChange={(e) => setRoom({ ...room, number: e.target.value })} className={ui.input} /></div>
              <div><label className={ui.label}>{t('hotel.floor')}</label><input value={room.floor} maxLength={20} onChange={(e) => setRoom({ ...room, floor: e.target.value })} className={ui.input} /></div>
              <div><label className={ui.label}>{t('hotel.roomType')}</label>
                <select value={room.type} onChange={(e) => setRoom({ ...room, type: e.target.value })} className={ui.input}>
                  {types.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
                </select>
              </div>
            </div>
            <div className="flex gap-2">
              <button type="button" disabled={busy || !room.number.trim()} onClick={saveRoom} className={`${ui.btnPrimary} flex-1`}>{busy ? t('common.wait') : t('prod.save')}</button>
              <button type="button" onClick={() => setRoom(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
            </div>
          </div>
        )}
        {rooms.length === 0 ? <p className={`text-sm ${ui.muted}`}>{types.length === 0 ? t('hotel.typesFirst') : t('hotel.noRooms')}</p> : (
          <ul className="divide-y divide-slate-200 dark:divide-slate-800">
            {rooms.map((x) => (
              <li key={x.id} className="flex items-center justify-between gap-2 py-2 text-sm">
                <span className="min-w-0"><b>{x.number}</b> <span className={ui.muted}>· {x.type}{x.floor ? ` · ${t('hotel.floorN', { n: x.floor })}` : ''}</span></span>
                {edit && (
                  <span className="flex shrink-0 items-center gap-2">
                    <button type="button" onClick={() => setRoom({ id: x.id, number: x.number, floor: x.floor ?? '', type: x.type_id })} className={`text-xs ${ui.muted} hover:underline`}>✏️</button>
                    <button type="button" disabled={busy} onClick={() => removeRoom(x)} aria-label={t('pos.removeItem')} className={`text-xs ${ui.muted} hover:underline`}>✕</button>
                  </span>
                )}
              </li>
            ))}
          </ul>
        )}
      </Card>
    </div>
  );
}
