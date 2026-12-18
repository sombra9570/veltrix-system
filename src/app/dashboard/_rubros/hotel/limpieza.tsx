'use client';
// Hotel: limpieza y mantenimiento. Cada habitación está sucia, limpia, revisada o fuera de servicio.
// Limpiar (camarera de pisos), revisar (quien supervisa) y sacar de servicio (mantenimiento) son permisos separados.
import { useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { hotelError, type HkStatus, type Perms, type Room } from './tipos';

const ORDER: HkStatus[] = ['dirty', 'clean', 'inspected', 'out_of_service'];
const badge: Record<HkStatus, string> = {
  dirty: 'bg-amber-100 text-amber-800 dark:bg-amber-500/15 dark:text-amber-300',
  clean: 'bg-blue-100 text-blue-800 dark:bg-blue-500/15 dark:text-blue-300',
  inspected: 'bg-emerald-100 text-emerald-800 dark:bg-emerald-500/15 dark:text-emerald-300',
  out_of_service: 'bg-red-100 text-red-800 dark:bg-red-500/15 dark:text-red-300',
};

export function Limpieza({ rooms, perms, onChanged, flash, soloLectura }: {
  rooms: Room[]; perms: Perms; onChanged: () => void;
  flash: (ok: boolean, text: string) => void; soloLectura: boolean;
}) {
  const { t, lang } = useT();
  const [filter, setFilter] = useState<HkStatus | 'all'>('all');
  const [busy, setBusy] = useState('');
  const [oos, setOos] = useState<{ room: string; note: string } | null>(null);

  const set = async (room: Room, status: HkStatus, note?: string) => {
    setBusy(room.id);
    try {
      await rpc('hotel_room_status', { p_room: room.id, p_status: status, p_note: note ?? null });
      flash(true, t('hotel.hkSaved', { room: room.number, status: t(`hotel.hk.${status}` as DictKey) }));
      setOos(null); onChanged();
    } catch (e) {
      flash(false, hotelError((e as Error).message, t));
    } finally {
      setBusy('');
    }
  };

  const count = (s: HkStatus) => rooms.filter((r) => r.hk_status === s).length;
  const list = rooms.filter((r) => filter === 'all' || r.hk_status === filter)
    .sort((a, b) => ORDER.indexOf(a.hk_status) - ORDER.indexOf(b.hk_status) || a.number.localeCompare(b.number, lang, { numeric: true }));
  const btn = `${ui.btnGhost} !py-1.5 text-xs`;

  return (
    <div className="space-y-3">
      <div className="flex flex-wrap gap-2">
        <button type="button" onClick={() => setFilter('all')} className={`rounded-full px-3 py-1 text-sm font-semibold ${filter === 'all' ? 'bg-slate-800 text-white dark:bg-slate-200 dark:text-slate-900' : 'border border-slate-300 dark:border-slate-700'}`}>
          {t('hotel.all')} · {rooms.length}
        </button>
        {ORDER.map((s) => (
          <button key={s} type="button" onClick={() => setFilter(s)} className={`rounded-full px-3 py-1 text-sm font-semibold ${filter === s ? 'ring-2 ring-slate-500' : ''} ${badge[s]}`}>
            {t(`hotel.hk.${s}` as DictKey)} · {count(s)}
          </button>
        ))}
      </div>
      {list.length === 0 ? <Card><p className={`text-sm ${ui.muted}`}>{t('hotel.noRoomsHere')}</p></Card> : (
        <Card className="divide-y divide-slate-200 !p-0 dark:divide-slate-800">
          {list.map((r) => (
            <div key={r.id} className="space-y-2 p-3">
              <div className="flex items-start justify-between gap-2">
                <div className="min-w-0">
                  <p className="font-bold">{t('hotel.roomN', { n: r.number })} <span className={`font-normal ${ui.muted}`}>· {r.type}{r.floor ? ` · ${t('hotel.floorN', { n: r.floor })}` : ''}</span></p>
                  <p className={`text-xs ${ui.muted}`}>
                    {r.occupied ? `🧳 ${t('hotel.occupied')}` : t('hotel.vacant')}
                    {r.hk_at ? ` · ${new Date(r.hk_at).toLocaleString(lang, { dateStyle: 'short', timeStyle: 'short' })}${r.hk_by ? ` · ${r.hk_by}` : ''}` : ''}
                  </p>
                  {r.hk_note && <p className="text-xs">📝 {r.hk_note}</p>}
                </div>
                <span className={`shrink-0 rounded-md px-2 py-0.5 text-xs font-bold ${badge[r.hk_status]}`}>{t(`hotel.hk.${r.hk_status}` as DictKey)}</span>
              </div>
              {!soloLectura && (
                <div className="flex flex-wrap gap-2">
                  {r.hk_status === 'dirty' && perms['hotel.housekeeping'] && <button type="button" disabled={!!busy} onClick={() => set(r, 'clean')} className={btn}>🧹 {t('hotel.markClean')}</button>}
                  {r.hk_status === 'clean' && perms['hotel.inspect'] && <button type="button" disabled={!!busy} onClick={() => set(r, 'inspected')} className={btn}>✅ {t('hotel.markInspected')}</button>}
                  {(r.hk_status === 'clean' || r.hk_status === 'inspected') && perms['hotel.housekeeping'] && <button type="button" disabled={!!busy} onClick={() => set(r, 'dirty')} className={btn}>↩️ {t('hotel.markDirty')}</button>}
                  {r.hk_status !== 'out_of_service' && !r.occupied && perms['hotel.out_of_service'] && oos?.room !== r.id && (
                    <button type="button" disabled={!!busy} onClick={() => setOos({ room: r.id, note: '' })} className={btn}>🔧 {t('hotel.markOos')}</button>
                  )}
                  {r.hk_status === 'out_of_service' && perms['hotel.out_of_service'] && <button type="button" disabled={!!busy} onClick={() => set(r, 'dirty')} className={btn}>🔓 {t('hotel.backToService')}</button>}
                </div>
              )}
              {oos?.room === r.id && (
                <div className="flex gap-2">
                  <input value={oos.note} maxLength={300} onChange={(e) => setOos({ ...oos, note: e.target.value })} placeholder={t('hotel.oosReason')} aria-label={t('hotel.oosReason')} className={`${ui.input} !py-2 text-sm`} />
                  <button type="button" disabled={!!busy || !oos.note.trim()} onClick={() => set(r, 'out_of_service', oos.note.trim())} className={`${ui.btnPrimary} shrink-0 !bg-red-600 !py-2 text-sm`}>{t('prod.save')}</button>
                  <button type="button" onClick={() => setOos(null)} className={`${ui.btnGhost} shrink-0 !py-2 text-sm`}>✕</button>
                </div>
              )}
            </div>
          ))}
        </Card>
      )}
    </div>
  );
}
