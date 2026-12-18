'use client';
// Hotel: pantalla única del rubro Hospedaje para todos los roles. Cada pestaña aparece solo si el rol tiene su permiso:
// Recepción y Reservas (reservar, check-in, check-out, anticipos y cuenta), Limpieza (camarera de pisos, revisión y
// mantenimiento), Habitaciones y tarifas, Informes y Registro de huéspedes.
import { useCallback, useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { useSoloLectura } from '../../../auth-system';
import { Card } from '../../_nucleo/interfaz/shell';
import { Loading } from '../../_nucleo/interfaz/fit';
import { money } from '../../_nucleo/datos/format';
import { useNotice } from '../../_nucleo/datos/notice';
import { NoticeBox } from '../../_nucleo/interfaz/aviso';
import { useManyBranches } from '../../_nucleo/organizacion/many-branches';
import { hotelError, type HotelBranch, type Perms, type Setup } from './tipos';
import { Recepcion } from './recepcion';
import { Reservas } from './reservas';
import { StayPanel } from './estadia';
import { Limpieza } from './limpieza';
import { Habitaciones } from './habitaciones';
import { InformeHotel, RegistroHuespedes } from './informes';

type Tab = 'today' | 'board' | 'hk' | 'rooms' | 'reports' | 'register';
const TABS: { id: Tab; icon: string; label: DictKey; show: (p: Perms) => boolean }[] = [
  { id: 'today', icon: '🛎️', label: 'hotel.tab.today', show: (p) => !!(p['hotel.checkin'] || p['hotel.checkout'] || p['hotel.deposit'] || p['hotel.charge']) },
  { id: 'board', icon: '📅', label: 'hotel.tab.board', show: (p) => !!(p['hotel.reserve'] || p['hotel.checkin'] || p['hotel.cancel']) },
  { id: 'hk', icon: '🧹', label: 'hotel.tab.hk', show: (p) => !!(p['hotel.housekeeping'] || p['hotel.inspect'] || p['hotel.out_of_service']) },
  { id: 'rooms', icon: '🛏️', label: 'hotel.tab.rooms', show: (p) => !!p['hotel.rooms'] },
  { id: 'reports', icon: '📊', label: 'hotel.tab.reports', show: (p) => !!p['hotel.reports'] },
  { id: 'register', icon: '🪪', label: 'hotel.tab.register', show: (p) => !!p['hotel.guest_register'] },
];

export function HotelScreen() {
  const { t, lang } = useT();
  const soloLectura = useSoloLectura();
  const manyBranches = useManyBranches();
  const [msg, , flash] = useNotice();
  const [branches, setBranches] = useState<HotelBranch[] | null>(null);
  const [branchId, setBranchId] = useState('');
  const [setup, setSetup] = useState<{ key: string; data: Setup | null } | null>(null);
  const [tab, setTab] = useState<Tab | null>(null);
  const [stay, setStay] = useState<string | null>(null);
  const [refresh, setRefresh] = useState(0);

  useEffect(() => {
    rpc<HotelBranch[]>('hotel_branches')
      .then((b) => { setBranches(b ?? []); if (b?.length) setBranchId(b[0].id); })
      .catch(() => setBranches([]));
  }, []);
  const branch = branches?.find((b) => b.id === branchId);
  const fmt = useCallback((n: number) => money(Number(n), branch?.currency ?? 'USD', lang), [branch?.currency, lang]);

  const loadSetup = useCallback(() => {
    if (!branchId) return;
    const key = `${branchId}|${refresh}`;
    rpc<Setup>('hotel_setup', { p_branch: branchId })
      .then((data) => setSetup({ key, data }))
      .catch((e) => { setSetup({ key, data: null }); flash(false, hotelError((e as Error).message, t)); });
  }, [branchId, refresh, flash, t]);
  useEffect(() => { loadSetup(); }, [loadSetup]);
  const changed = useCallback(() => setRefresh((n) => n + 1), []);

  if (branches === null) return <Loading />;
  if (!branch) return <Card><p className={`text-sm ${ui.muted}`}>{t('hotel.e.off')}</p></Card>;

  const perms = branch.perms;
  const tabs = TABS.filter((x) => x.show(perms));
  const current = tab && tabs.some((x) => x.id === tab) ? tab : tabs[0]?.id;
  const data = setup?.key.startsWith(`${branchId}|`) ? setup.data : undefined;

  return (
    <div className="space-y-5 pb-24 desk:pb-0">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div className="min-w-0">
          <h1 className="text-xl font-extrabold sm:text-2xl">🏨 {t('nav.hotel')}</h1>
          <p className={`text-sm ${ui.muted}`}>{manyBranches ? `${branch.company} · ${branch.name}` : branch.company}</p>
        </div>
        {branches.length > 1 && (
          <select aria-label={t('pos.branch')} value={branchId} onChange={(e) => { setBranchId(e.target.value); setStay(null); }} className={`${ui.input} !w-auto`}>
            {branches.map((b) => <option key={b.id} value={b.id}>{b.company} · {b.name}</option>)}
          </select>
        )}
      </div>
      <NoticeBox msg={msg} />
      {data === undefined ? <Loading /> : data === null ? null : stay ? (
        <StayPanel stayId={stay} branch={branch} rooms={data.rooms} onClose={() => setStay(null)} onChanged={changed}
          flash={flash} fmt={fmt} soloLectura={soloLectura} />
      ) : tabs.length === 0 ? (
        <Card><p className={`text-sm ${ui.muted}`}>{t('hotel.noAccess')}</p></Card>
      ) : (
        <>
          {tabs.length > 1 && (
            <div className="flex gap-2 overflow-x-auto pb-1" role="tablist">
              {tabs.map((x) => (
                <button key={x.id} type="button" role="tab" aria-selected={current === x.id} onClick={() => setTab(x.id)}
                  className={`shrink-0 rounded-xl px-3 py-2 text-sm font-bold ${current === x.id ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
                  {x.icon} {t(x.label)}
                </button>
              ))}
            </div>
          )}
          {current === 'today' && <Recepcion branch={branch} refresh={refresh} onOpen={setStay} fmt={fmt} />}
          {current === 'board' && <Reservas key={refresh} branch={branch} rooms={data.rooms} onOpen={setStay} flash={flash} fmt={fmt} soloLectura={soloLectura} />}
          {current === 'hk' && <Limpieza rooms={data.rooms} perms={perms} onChanged={changed} flash={flash} soloLectura={soloLectura} />}
          {current === 'rooms' && <Habitaciones branchId={branch.id} types={data.types} rooms={data.rooms} onChanged={changed} flash={flash} fmt={fmt} soloLectura={soloLectura} />}
          {current === 'reports' && <InformeHotel key={refresh} branchId={branch.id} today={branch.today} fmt={fmt} />}
          {current === 'register' && <RegistroHuespedes key={refresh} branchId={branch.id} today={branch.today} />}
        </>
      )}
    </div>
  );
}
