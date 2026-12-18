'use client';
// Hotel: informe de ocupación (permiso "Informes del hotel") y registro de huéspedes (permiso "Registro de huéspedes").
// Ocupación = noches vendidas ÷ noches disponibles; ADR = ingreso de alojamiento ÷ noches vendidas; RevPAR = ingreso ÷ noches disponibles.
// El registro de extranjeros es el que se entrega a Migración (DS 1923 art. 35).
import { useCallback, useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { Loading } from '../../_nucleo/interfaz/fit';
import { hotelError, plusDays, type Channel } from './tipos';

type Report = {
  rooms: number; days: number; available: number; sold: number; revenue: number;
  occupancy: number | null; adr: number | null; revpar: number | null;
  arrivals: number; departures: number; cancelled: number; no_show: number; guests: number; foreign: number;
  channels: Partial<Record<Channel, number>>;
};
type RegisterRow = {
  full_name: string; doc_type: string; doc_number: string; nationality: string; birth_date: string | null;
  profession: string | null; origin: string | null; destination: string | null; room: string;
  checked_in_at: string | null; arrival: string; departure: string; checked_out_at: string | null;
};

function Range({ from, to, setFrom, setTo }: { from: string; to: string; setFrom: (v: string) => void; setTo: (v: string) => void }) {
  const { t } = useT();
  return (
    <>
      <div>
        <label className={ui.label}>{t('sales.from')}</label>
        <input type="date" value={from} max={to} onChange={(e) => e.target.value && setFrom(e.target.value)} className={ui.input} />
      </div>
      <div>
        <label className={ui.label}>{t('sales.to')}</label>
        <input type="date" value={to} min={from} onChange={(e) => e.target.value && setTo(e.target.value)} className={ui.input} />
      </div>
    </>
  );
}

export function InformeHotel({ branchId, today, fmt }: { branchId: string; today: string; fmt: (n: number) => string }) {
  const { t, lang } = useT();
  const [from, setFrom] = useState(plusDays(today, -29));
  const [to, setTo] = useState(today);
  const key = `${branchId}|${from}|${to}`;
  const [res, setRes] = useState<{ key: string; data: Report | null; err: string } | null>(null);

  const load = useCallback(() => {
    rpc<Report>('hotel_report', { p_branch: branchId, p_from: from, p_to: to })
      .then((data) => setRes({ key, data, err: '' }))
      .catch((e) => setRes({ key, data: null, err: hotelError((e as Error).message, t) }));
  }, [branchId, from, to, key, t]);
  useEffect(() => { load(); }, [load]);

  const n = (v: number) => Number(v).toLocaleString(lang, { maximumFractionDigits: 1 });
  const r = res?.key === key ? res.data : undefined;
  const tile = (label: string, value: string, hint?: string) => (
    <Card className="!p-3">
      <p className={`text-xs ${ui.muted}`}>{label}</p>
      <p className="text-xl font-extrabold">{value}</p>
      {hint && <p className={`text-xs ${ui.muted}`}>{hint}</p>}
    </Card>
  );

  return (
    <div className="space-y-3">
      <div className="flex flex-wrap items-end gap-2"><Range from={from} to={to} setFrom={setFrom} setTo={setTo} /></div>
      {res?.key !== key ? <Loading /> : res.err ? (
        <Card><p className="text-sm text-red-600 dark:text-red-400">{res.err}</p></Card>
      ) : r && (
        <>
          <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
            {tile(t('hotel.occupancy'), r.occupancy == null ? '—' : `${n(r.occupancy)} %`, t('hotel.nightsOf', { sold: n(r.sold), available: n(r.available) }))}
            {tile(t('hotel.adr'), r.adr == null ? '—' : fmt(r.adr), t('hotel.adrHint'))}
            {tile(t('hotel.revpar'), r.revpar == null ? '—' : fmt(r.revpar), t('hotel.revparHint'))}
            {tile(t('hotel.lodgingRevenue'), fmt(r.revenue), t('hotel.roomsCount', { n: r.rooms }))}
          </div>
          <Card className="grid grid-cols-2 gap-x-4 gap-y-1 text-sm sm:grid-cols-3">
            <p>{t('hotel.arrivals')}: <b>{r.arrivals}</b></p>
            <p>{t('hotel.departures')}: <b>{r.departures}</b></p>
            <p>{t('hotel.guests')}: <b>{r.guests}</b></p>
            <p>{t('hotel.foreignGuests')}: <b>{r.foreign}</b></p>
            <p>{t('hotel.st.cancelled')}: <b>{r.cancelled}</b></p>
            <p>{t('hotel.st.no_show')}: <b>{r.no_show}</b></p>
          </Card>
          {Object.keys(r.channels).length > 0 && (
            <Card className="space-y-1 text-sm">
              <p className="font-bold">{t('hotel.byChannel')}</p>
              {(Object.entries(r.channels) as [Channel, number][]).sort((a, b) => b[1] - a[1]).map(([c, k]) => (
                <p key={c} className="flex justify-between"><span>{t(`hotel.ch.${c}` as DictKey)}</span><b>{k}</b></p>
              ))}
            </Card>
          )}
        </>
      )}
    </div>
  );
}

export function RegistroHuespedes({ branchId, today }: { branchId: string; today: string }) {
  const { t, lang } = useT();
  const [from, setFrom] = useState(plusDays(today, -29));
  const [to, setTo] = useState(today);
  const [foreign, setForeign] = useState(false);
  const key = `${branchId}|${from}|${to}|${foreign}`;
  const [res, setRes] = useState<{ key: string; rows: RegisterRow[] | null; err: string } | null>(null);

  const load = useCallback(() => {
    rpc<RegisterRow[]>('hotel_guest_register', { p_branch: branchId, p_from: from, p_to: to, p_foreign_only: foreign })
      .then((rows) => setRes({ key, rows: rows ?? [], err: '' }))
      .catch((e) => setRes({ key, rows: null, err: hotelError((e as Error).message, t) }));
  }, [branchId, from, to, foreign, key, t]);
  useEffect(() => { load(); }, [load]);

  const when = (at: string | null) => (at ? new Date(at).toLocaleString(lang, { dateStyle: 'short', timeStyle: 'short' }) : '');
  const doc = (x: string) => t(`hotel.doc.${x}` as DictKey);

  const exportCsv = (rows: RegisterRow[]) => {
    const q = (v: string | number) => `"${String(v).replace(/"/g, '""')}"`;
    const table: (string | number)[][] = [
      [foreign ? t('hotel.foreignRegister') : t('hotel.guestRegister')], [t('sales.from'), from], [t('sales.to'), to], [],
      [t('hotel.fullName'), t('hotel.docType'), t('hotel.docNumber'), t('hotel.nationality'), t('hotel.birthDate'), t('hotel.profession'),
        t('hotel.origin'), t('hotel.destination'), t('hotel.room'), t('hotel.checkinAt'), t('hotel.departure'), t('hotel.checkoutAt')],
      ...rows.map((r) => [r.full_name, doc(r.doc_type), r.doc_number, r.nationality, r.birth_date ?? '', r.profession ?? '',
        r.origin ?? '', r.destination ?? '', r.room, when(r.checked_in_at), r.departure, when(r.checked_out_at)]),
    ];
    const csv = '\uFEFF' + table.map((row) => row.map(q).join(',')).join('\r\n');
    const url = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' }));
    const a = document.createElement('a');
    a.href = url; a.download = `veltrix-registro-huespedes-${from}_${to}.csv`; a.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  };

  const rows = res?.key === key ? res.rows : undefined;
  return (
    <div className="space-y-3">
      <div className="flex flex-wrap items-end gap-2">
        <Range from={from} to={to} setFrom={setFrom} setTo={setTo} />
        <label className="flex items-center gap-2 py-2 text-sm">
          <input type="checkbox" checked={foreign} onChange={(e) => setForeign(e.target.checked)} />
          {t('hotel.foreignOnly')}
        </label>
        {rows && rows.length > 0 && (
          <button type="button" onClick={() => exportCsv(rows)} className={`${ui.btnGhost} max-sm:w-full`}>⬇️ {t('rep.export')}</button>
        )}
      </div>
      {res?.key !== key ? <Loading /> : res.err ? (
        <Card><p className="text-sm text-red-600 dark:text-red-400">{res.err}</p></Card>
      ) : !rows?.length ? (
        <Card><p className={`text-sm ${ui.muted}`}>{t('hotel.noGuests')}</p></Card>
      ) : (
        <Card className="divide-y divide-slate-200 !p-0 dark:divide-slate-800">
          {rows.map((r, i) => (
            <div key={`${r.doc_number}-${i}`} className="p-3">
              <p className="text-sm font-semibold">{r.full_name} <span className={`font-normal ${ui.muted}`}>· {r.nationality}</span></p>
              <p className={`text-xs ${ui.muted}`}>{doc(r.doc_type)} {r.doc_number}{r.profession ? ` · ${r.profession}` : ''}{r.origin || r.destination ? ` · ${r.origin ?? '—'} → ${r.destination ?? '—'}` : ''}</p>
              <p className={`text-xs ${ui.muted}`}>{t('hotel.roomN', { n: r.room })} · {when(r.checked_in_at) || r.arrival} → {when(r.checked_out_at) || r.departure}</p>
            </div>
          ))}
        </Card>
      )}
    </div>
  );
}
