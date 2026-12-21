'use client';
// Gimnasio y academia: pantalla única del módulo de membresías para todos los roles. Cada pestaña aparece solo si el rol
// tiene su permiso: Ingreso por cédula (gimnasio), Socios o Alumnos (vender, renovar, congelar, dar de baja, ingreso,
// notas y certificado, entrenamiento personal, lista de espera y ficha de progreso), Clases o Grupos (horario, reservas,
// lista de espera y asistencia), Planes y horarios, e Informes (avisos, comisiones, mensualidades).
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
import { mbError, word, type MbBranch, type Perms, type Setup } from './tipos';
import { Ingreso } from './ingreso';
import { Socios } from './socios';
import { Ficha } from './ficha';
import { Clases } from './clases';
import { Planes } from './planes';
import { InformeMembresias } from './informes';

type Tab = 'kiosk' | 'members' | 'classes' | 'setup' | 'reports';
const has = (p: Perms, ...keys: string[]) => keys.some((k) => !!p[`members.${k}`]);
const TABS: { id: Tab; icon: string; label: DictKey | null; show: (p: Perms, b: MbBranch) => boolean }[] = [
  { id: 'kiosk', icon: '🪪', label: 'mb.tab.kiosk', show: (p, b) => b.kind === 'gym' && has(p, 'kiosk') },
  // El instructor o docente entra a la lista solo para sus clientes de entrenamiento personal y la ficha de progreso
  { id: 'members', icon: '👥', label: null, show: (p, b) => (b.staff_only ? has(p, 'training', 'progress')
      : has(p, 'sell', 'trial', 'renew', 'dues', 'freeze', 'cancel', 'checkin', 'certificate', 'grades', 'book', 'waitlist', 'trainer', 'training', 'progress',
            'penalty_waive', 'family', 'consent', 'change_plan', 'card')) },
  { id: 'classes', icon: '📅', label: null, show: (p) => has(p, 'attendance', 'book', 'grades', 'groups') },
  { id: 'setup', icon: '⚙️', label: 'mb.tab.setup', show: (p) => has(p, 'plans', 'groups', 'agreements', 'consent_setup') },
  { id: 'reports', icon: '📊', label: 'mb.tab.reports', show: (p) => has(p, 'reports', 'dues', 'alerts', 'commissions') },
];

export function MembresiasScreen() {
  const { t, lang } = useT();
  const soloLectura = useSoloLectura();
  const manyBranches = useManyBranches();
  const [msg, , flash] = useNotice();
  const [branches, setBranches] = useState<MbBranch[] | null>(null);
  const [branchId, setBranchId] = useState('');
  const [setup, setSetup] = useState<{ key: string; data: Setup | null } | null>(null);
  const [tab, setTab] = useState<Tab | null>(null);
  const [open, setOpen] = useState<string | null>(null);
  const [refresh, setRefresh] = useState(0);

  useEffect(() => {
    rpc<MbBranch[]>('mb_branches')
      .then((b) => { setBranches(b ?? []); if (b?.length) setBranchId(b[0].id); })
      .catch(() => setBranches([]));
  }, []);
  const branch = branches?.find((b) => b.id === branchId);
  const fmt = useCallback((n: number) => money(Number(n), branch?.currency ?? 'USD', lang), [branch?.currency, lang]);

  const loadSetup = useCallback(() => {
    if (!branchId) return;
    const key = `${branchId}|${refresh}`;
    rpc<Setup>('mb_setup', { p_branch: branchId })
      .then((data) => setSetup({ key, data }))
      .catch((e) => { setSetup({ key, data: null }); flash(false, mbError((e as Error).message, t)); });
  }, [branchId, refresh, flash, t]);
  useEffect(() => { loadSetup(); }, [loadSetup]);
  const changed = useCallback(() => setRefresh((n) => n + 1), []);

  if (branches === null) return <Loading />;
  if (!branch) return <Card><p className={`text-sm ${ui.muted}`}>{t('mb.e.off')}</p></Card>;

  const perms = branch.perms;
  const tabs = TABS.filter((x) => x.show(perms, branch));
  const current = tab && tabs.some((x) => x.id === tab) ? tab : tabs[0]?.id;
  const data = setup?.key.startsWith(`${branchId}|`) ? setup.data : undefined;
  const label = (x: (typeof TABS)[number]) => (x.label ? t(x.label) : x.id === 'members' ? word(t, branch.kind, 'members') : word(t, branch.kind, 'groups'));

  return (
    <div className="space-y-5 pb-24 desk:pb-0">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div className="min-w-0">
          <h1 className="text-xl font-extrabold sm:text-2xl">{branch.kind === 'education' ? '🎓' : '🏋️'} {word(t, branch.kind, 'title')}</h1>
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
        <Ficha membershipId={open} branch={branch} setup={data} onClose={() => setOpen(null)} onChanged={changed}
          flash={flash} fmt={fmt} soloLectura={soloLectura} />
      ) : tabs.length === 0 ? (
        <Card><p className={`text-sm ${ui.muted}`}>{t('mb.noAccess')}</p></Card>
      ) : (
        <>
          {tabs.length > 1 && (
            <div className="flex gap-2 overflow-x-auto pb-1" role="tablist">
              {tabs.map((x) => (
                <button key={x.id} type="button" role="tab" aria-selected={current === x.id} onClick={() => setTab(x.id)}
                  className={`shrink-0 rounded-xl px-3 py-2 text-sm font-bold ${current === x.id ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
                  {x.icon} {label(x)}
                </button>
              ))}
            </div>
          )}
          {current === 'kiosk' && <Ingreso branchId={branch.id} soloLectura={soloLectura} />}
          {current === 'members' && <Socios key={refresh} branch={branch} setup={data} onOpen={setOpen} onChanged={changed} flash={flash} fmt={fmt} soloLectura={soloLectura} />}
          {current === 'classes' && <Clases key={refresh} branch={branch} onOpen={setOpen} flash={flash} soloLectura={soloLectura} />}
          {current === 'setup' && <Planes branch={branch} setup={data} onChanged={changed} flash={flash} fmt={fmt} soloLectura={soloLectura} />}
          {current === 'reports' && <InformeMembresias key={refresh} branch={branch} onOpen={setOpen} onChanged={changed} flash={flash} fmt={fmt} soloLectura={soloLectura} />}
        </>
      )}
    </div>
  );
}
