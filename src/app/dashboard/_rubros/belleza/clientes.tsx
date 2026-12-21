'use client';
// Belleza: buscar clientes de la empresa (por nombre, teléfono o documento) para abrir su ficha, y el selector de cliente
// de los formularios de la agenda (uno ya registrado o uno nuevo con su nombre y teléfono).
import { useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { Loading } from '../../_nucleo/interfaz/fit';
import { slError, type ClientRow, type ScreenProps, type Setup } from './tipos';

/** Busca clientes con una pausa al escribir; con menos de 2 letras no busca */
function useClientSearch(branchId: string, q: string) {
  const { t } = useT();
  const term = q.trim();
  const key = `${branchId}|${term}`;
  const [res, setRes] = useState<{ key: string; list: ClientRow[]; err: string } | null>(null);
  useEffect(() => {
    if (term.length < 2) return;
    const id = window.setTimeout(() => {
      rpc<ClientRow[]>('sl_clients', { p_branch: branchId, p_q: term })
        .then((list) => setRes({ key, list: list ?? [], err: '' }))
        .catch((e) => setRes({ key, list: [], err: slError((e as Error).message, t) }));
    }, 250);
    return () => window.clearTimeout(id);
  }, [branchId, term, key, t]);
  return term.length < 2 ? { list: [] as ClientRow[], err: '', loading: false } : res?.key === key ? { ...res, loading: false } : { list: [], err: '', loading: true };
}

export function Clientes({ branch, onOpen }: ScreenProps & { setup: Setup; onOpen: (id: string) => void }) {
  const { t } = useT();
  const [q, setQ] = useState('');
  const r = useClientSearch(branch.id, q);
  return (
    <div className="space-y-3">
      <input value={q} onChange={(e) => setQ(e.target.value)} placeholder={t('sl.searchClient')} aria-label={t('sl.searchClient')} className={ui.input} />
      {q.trim().length < 2 ? <p className={`text-sm ${ui.muted}`}>{t('sl.searchHint')}</p> : r.loading ? <Loading list /> : r.err ? (
        <Card><p className="text-sm text-red-600 dark:text-red-400">{r.err}</p></Card>
      ) : r.list.length === 0 ? <Card><p className={`text-sm ${ui.muted}`}>{t('sl.noClients')}</p></Card> : (
        <Card className="divide-y divide-slate-200 !p-0 dark:divide-slate-800">
          {r.list.map((c) => (
            <button key={c.id} type="button" onClick={() => onOpen(c.id)} className="flex w-full items-center justify-between gap-3 px-4 py-3 text-left hover:bg-slate-50 dark:hover:bg-slate-900">
              <span className="min-w-0">
                <span className="block truncate font-bold">{c.name}</span>
                <span className={`block text-xs ${ui.muted}`}>{[c.phone, c.last_visit ? t('sl.lastVisit', { date: c.last_visit }) : '', c.next ? t('sl.nextVisit', { date: c.next }) : ''].filter(Boolean).join(' · ')}</span>
              </span>
              <span aria-hidden>›</span>
            </button>
          ))}
        </Card>
      )}
    </div>
  );
}

export type Picked = { id: string | null; name: string; phone: string };

/** Elegir un cliente registrado o escribir uno nuevo (nombre y teléfono) */
export function ClientPicker({ branchId, value, onChange }: { branchId: string; value: Picked; onChange: (v: Picked) => void }) {
  const { t } = useT();
  const [q, setQ] = useState('');
  const [isNew, setIsNew] = useState(false);
  const r = useClientSearch(branchId, isNew || value.id ? '' : q);

  if (value.id) {
    return (
      <div className="flex items-center justify-between gap-2 rounded-xl border border-slate-200 px-3 py-2 text-sm dark:border-slate-800">
        <span className="min-w-0 truncate"><b>{value.name}</b>{value.phone ? ` · ${value.phone}` : ''}</span>
        <button type="button" onClick={() => { onChange({ id: null, name: '', phone: '' }); setQ(''); }} className={`${ui.btnGhost} !py-1 text-xs`}>{t('sl.changeClient')}</button>
      </div>
    );
  }
  if (isNew) {
    return (
      <div className="space-y-2">
        <div className="grid grid-cols-2 gap-2">
          <div><label className={ui.label}>{t('sl.clientName')}</label><input value={value.name} maxLength={120} onChange={(e) => onChange({ ...value, name: e.target.value })} className={ui.input} /></div>
          <div><label className={ui.label}>{t('sl.clientPhone')}</label><input value={value.phone} inputMode="tel" maxLength={30} onChange={(e) => onChange({ ...value, phone: e.target.value })} className={ui.input} /></div>
        </div>
        <button type="button" onClick={() => { setIsNew(false); onChange({ id: null, name: '', phone: '' }); }} className={`${ui.btnGhost} !py-1 text-xs`}>{t('sl.searchClient')}</button>
      </div>
    );
  }
  return (
    <div className="space-y-2">
      <div className="flex gap-2">
        <input value={q} onChange={(e) => setQ(e.target.value)} placeholder={t('sl.searchClient')} aria-label={t('sl.searchClient')} className={`${ui.input} min-w-0 flex-1`} />
        <button type="button" onClick={() => { setIsNew(true); onChange({ id: null, name: q.trim(), phone: '' }); }} className={`${ui.btnGhost} shrink-0 text-sm`}>➕ {t('sl.newClient')}</button>
      </div>
      {r.err && <p className="text-sm text-red-600 dark:text-red-400">{r.err}</p>}
      {r.list.length > 0 && (
        <div className="max-h-48 divide-y divide-slate-200 overflow-y-auto rounded-xl border border-slate-200 dark:divide-slate-800 dark:border-slate-800">
          {r.list.map((c) => (
            <button key={c.id} type="button" onClick={() => onChange({ id: c.id, name: c.name, phone: c.phone ?? '' })} className="block w-full px-3 py-2 text-left text-sm hover:bg-slate-50 dark:hover:bg-slate-900">
              <b>{c.name}</b>{c.phone ? ` · ${c.phone}` : ''}
            </button>
          ))}
        </div>
      )}
    </div>
  );
}
