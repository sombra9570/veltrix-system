'use client';
// Belleza: pantalla única del módulo de agenda del salón para todos los roles. Cada pestaña aparece solo si el rol tiene
// su permiso: Agenda (citas por profesional, llegada, cobro, seña y lista de espera), Clientes (ficha con preferencias,
// alergias, fórmulas, fotos, paquetes, tarjetas de regalo y consentimiento), Ajustes (servicios, sillones y cabinas,
// horarios, paquetes, reglas de la seña y del consentimiento) e Informes (avisos, comisiones, informe y tarjetas de regalo).
// El profesional ve solo su agenda, sus clientes y sus comisiones.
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
import { slError, type Perms, type Setup, type SlBranch } from './tipos';
import { Agenda } from './agenda';
import { Clientes } from './clientes';
import { Ficha } from './cliente';
import { Ajustes } from './ajustes';
import { InformeBelleza } from './informes';

type Tab = 'agenda' | 'clients' | 'setup' | 'reports';
const has = (p: Perms, ...keys: string[]) => keys.some((k) => !!p[`salon.${k}`]);
const TABS: { id: Tab; icon: string; label: DictKey; show: (p: Perms, b: SlBranch) => boolean }[] = [
  { id: 'agenda', icon: '📅', label: 'sl.tab.agenda', show: (p, b) => b.staff_only || has(p, 'book', 'cancel', 'agenda_all', 'checkin', 'no_show', 'checkout', 'deposit', 'waitlist') },
  { id: 'clients', icon: '👥', label: 'sl.tab.clients', show: (p) => has(p, 'client_notes', 'formulas', 'photos', 'packages', 'gift_cards', 'consent') },
  { id: 'setup', icon: '⚙️', label: 'sl.tab.setup', show: (p) => has(p, 'setup', 'services', 'resources', 'hours', 'deposit_setup', 'packages_setup', 'consent_setup', 'consumption') },
  { id: 'reports', icon: '📊', label: 'sl.tab.reports', show: (p) => has(p, 'alerts', 'commissions', 'pay_commission', 'reports', 'gift_cards') },
];

export function BellezaScreen() {
  const { t, lang } = useT();
  const soloLectura = useSoloLectura();
  const manyBranches = useManyBranches();
  const [msg, , flash] = useNotice();
  const [branches, setBranches] = useState<SlBranch[] | null>(null);
  const [branchId, setBranchId] = useState('');
  const [setup, setSetup] = useState<{ key: string; data: Setup | null } | null>(null);
  const [tab, setTab] = useState<Tab | null>(null);
  const [open, setOpen] = useState<string | null>(null);
  const [refresh, setRefresh] = useState(0);

  useEffect(() => {
    rpc<SlBranch[]>('sl_branches')
      .then((b) => { setBranches(b ?? []); if (b?.length) setBranchId(b[0].id); })
      .catch(() => setBranches([]));
  }, []);
  const branch = branches?.find((b) => b.id === branchId);
  const fmt = useCallback((n: number) => money(Number(n), branch?.currency ?? 'USD', lang), [branch?.currency, lang]);

  useEffect(() => {
    if (!branchId) return;
    const key = `${branchId}|${refresh}`;
    rpc<Setup>('sl_setup', { p_branch: branchId })
      .then((data) => setSetup({ key, data }))
      .catch((e) => { setSetup({ key, data: null }); flash(false, slError((e as Error).message, t)); });
  }, [branchId, refresh, flash, t]);
  const changed = useCallback(() => setRefresh((n) => n + 1), []);

  if (branches === null) return <Loading />;
  if (!branch) return <Card><p className={`text-sm ${ui.muted}`}>{t('sl.e.off')}</p></Card>;

  const tabs = TABS.filter((x) => x.show(branch.perms, branch));
  const current = tab && tabs.some((x) => x.id === tab) ? tab : tabs[0]?.id;
  const data = setup?.key.startsWith(`${branchId}|`) ? setup.data : undefined;
  const common = { branch, onChanged: changed, flash, fmt, soloLectura };

  return (
    <div className="space-y-5 pb-24 desk:pb-0">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div className="min-w-0">
          <h1 className="text-xl font-extrabold sm:text-2xl">💇 {t('sl.title')}</h1>
          <p className={`text-sm ${ui.muted}`}>{manyBranches ? `${branch.company} · ${branch.name}` : branch.company}</p>
        </div>
        {branches.length > 1 && (
          <select aria-label={t('pos.branch')} value={branchId} onChange={(e) => { setBranchId(e.target.value); setOpen(null); }} className={`${ui.input} !w-auto`}>
            {branches.map((b) => <option key={b.id} value={b.id}>{b.company} · {b.name}</option>)}
          </select>
        )}
      </div>
      <NoticeBox msg={msg} />
      {data === undefined ? <Loading /> : data === null ? null : open ? (
        <Ficha key={`${open}|${refresh}`} customerId={open} setup={data} onClose={() => setOpen(null)} {...common} />
      ) : tabs.length === 0 ? (
        <Card><p className={`text-sm ${ui.muted}`}>{t('sl.noAccess')}</p></Card>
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
          {current === 'agenda' && <Agenda key={refresh} setup={data} onOpen={setOpen} {...common} />}
          {current === 'clients' && <Clientes setup={data} onOpen={setOpen} {...common} />}
          {current === 'setup' && <Ajustes setup={data} {...common} />}
          {current === 'reports' && <InformeBelleza key={refresh} onOpen={setOpen} {...common} />}
        </>
      )}
    </div>
  );
}
