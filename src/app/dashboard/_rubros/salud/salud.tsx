'use client';
// Salud: pantalla única del módulo del consultorio para todos los roles. Cada pestaña aparece solo si el rol tiene su permiso:
// Agenda (citas por profesional y consultorio, llegada, cobro y lista de espera), Pacientes (ficha con datos clínicos,
// historia clínica, recetas y documentos, archivos, convenios, paquetes, ingreso y escalas), Ajustes (servicios, plantillas,
// consultorios, horarios, profesionales, convenios, paquetes e ingreso) e Informes (avisos, seguros e informe).
// El profesional ve solo su agenda y la historia de sus pacientes.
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
import { clError, type ClBranch, type Perms, type Setup } from './tipos';
import { Agenda } from './agenda';
import { Pacientes } from './pacientes';
import { Ficha } from './paciente';
import { Ajustes } from './ajustes';
import { InformeSalud } from './informes';

type Tab = 'agenda' | 'patients' | 'setup' | 'reports';
const has = (p: Perms, ...keys: string[]) => keys.some((k) => !!p[`clinic.${k}`]);
const TABS: { id: Tab; icon: string; label: DictKey; show: (p: Perms) => boolean }[] = [
  { id: 'agenda', icon: '📅', label: 'cl.tab.agenda', show: (p) => has(p, 'book', 'cancel', 'agenda_all', 'checkin', 'no_show', 'checkout', 'records', 'waitlist') },
  { id: 'patients', icon: '👥', label: 'cl.tab.patients', show: (p) => has(p, 'patient_info', 'records', 'records_all', 'files', 'packages', 'plans', 'intake', 'scales') },
  { id: 'setup', icon: '⚙️', label: 'cl.tab.setup', show: (p) => has(p, 'setup', 'services', 'templates', 'rooms', 'hours', 'plans_setup', 'packages_setup', 'intake_setup') },
  { id: 'reports', icon: '📊', label: 'cl.tab.reports', show: (p) => has(p, 'alerts', 'reports', 'claims') },
];

export function SaludScreen() {
  const { t, lang } = useT();
  const soloLectura = useSoloLectura();
  const manyBranches = useManyBranches();
  const [msg, , flash] = useNotice();
  const [branches, setBranches] = useState<ClBranch[] | null>(null);
  const [branchId, setBranchId] = useState('');
  const [setup, setSetup] = useState<{ key: string; data: Setup | null } | null>(null);
  const [tab, setTab] = useState<Tab | null>(null);
  const [open, setOpen] = useState<{ id: string; appointment: string | null } | null>(null);
  const [refresh, setRefresh] = useState(0);

  useEffect(() => {
    rpc<ClBranch[]>('cl_branches')
      .then((b) => { setBranches(b ?? []); if (b?.length) setBranchId(b[0].id); })
      .catch(() => setBranches([]));
  }, []);
  const branch = branches?.find((b) => b.id === branchId);
  const fmt = useCallback((n: number) => money(Number(n), branch?.currency ?? 'USD', lang), [branch?.currency, lang]);

  useEffect(() => {
    if (!branchId) return;
    const key = `${branchId}|${refresh}`;
    rpc<Setup>('cl_setup', { p_branch: branchId })
      .then((data) => setSetup({ key, data }))
      .catch((e) => { setSetup({ key, data: null }); flash(false, clError((e as Error).message, t)); });
  }, [branchId, refresh, flash, t]);
  const changed = useCallback(() => setRefresh((n) => n + 1), []);
  const openPatient = useCallback((id: string, appointment: string | null = null) => setOpen({ id, appointment }), []);

  if (branches === null) return <Loading />;
  if (!branch) return <Card><p className={`text-sm ${ui.muted}`}>{t('cl.e.off')}</p></Card>;

  const tabs = TABS.filter((x) => x.show(branch.perms));
  const current = tab && tabs.some((x) => x.id === tab) ? tab : tabs[0]?.id;
  const data = setup?.key.startsWith(`${branchId}|`) ? setup.data : undefined;
  const common = { branch, onChanged: changed, flash, fmt, soloLectura };

  return (
    <div className="space-y-5 pb-24 desk:pb-0">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div className="min-w-0">
          <h1 className="text-xl font-extrabold sm:text-2xl">🩺 {t('cl.title')}</h1>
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
        <Ficha key={`${open.id}|${refresh}`} customerId={open.id} appointmentId={open.appointment} setup={data} onClose={() => setOpen(null)} {...common} />
      ) : tabs.length === 0 ? (
        <Card><p className={`text-sm ${ui.muted}`}>{t('cl.noAccess')}</p></Card>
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
          {current === 'agenda' && <Agenda key={refresh} setup={data} onOpen={openPatient} {...common} />}
          {current === 'patients' && <Pacientes onOpen={openPatient} {...common} />}
          {current === 'setup' && <Ajustes setup={data} {...common} />}
          {current === 'reports' && <InformeSalud key={refresh} onOpen={openPatient} {...common} />}
        </>
      )}
    </div>
  );
}
