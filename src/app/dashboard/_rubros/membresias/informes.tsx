'use client';
// Gimnasio y academia: informe de activos, congelados, vencidos, bajas, altas, ingresos y asistencia (permiso "Informes"),
// la lista de quienes deben y la emisión de mensualidades (permiso "Emitir mensualidades").
import { useCallback, useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { Loading } from '../../_nucleo/interfaz/fit';
import { whatsappLink } from '../../_nucleo/datos/format';
import { mbError, plusDays, word, type MbBranch } from './tipos';

type Report = {
  active: number; frozen: number; expired: number; new: number; cancelled: number; renewed: number; checkins: number;
  attendance: { present: number; total: number }; billed: number; debt: number; debtors: number;
  plans: { name: string; active: number }[]; groups: { name: string; capacity: number; present: number; total: number }[];
};
type Debtor = { membership_id: string; name: string; phone: string | null; plan: string; number: number; period_from: string; balance: number; days: number };

export function InformeMembresias({ branch, onOpen, onChanged, flash, fmt, soloLectura }: {
  branch: MbBranch; onOpen: (id: string) => void; onChanged: () => void;
  flash: (ok: boolean, text: string) => void; fmt: (n: number) => string; soloLectura: boolean;
}) {
  const { t } = useT();
  const p = branch.perms;
  const [from, setFrom] = useState(plusDays(branch.today, -29));
  const [to, setTo] = useState(branch.today);
  const [until, setUntil] = useState(plusDays(branch.today, 7));
  const [busy, setBusy] = useState(false);
  const key = `${branch.id}|${from}|${to}`;
  const [res, setRes] = useState<{ key: string; data: Report | null; err: string } | null>(null);
  const [debtors, setDebtors] = useState<Debtor[] | null>(null);

  const load = useCallback(() => {
    if (!p['members.reports']) return;
    rpc<Report>('mb_report', { p_branch: branch.id, p_from: from, p_to: to })
      .then((data) => setRes({ key, data, err: '' }))
      .catch((e) => setRes({ key, data: null, err: mbError((e as Error).message, t) }));
  }, [branch.id, from, to, key, t, p]);
  useEffect(() => { load(); }, [load]);
  const loadDebtors = useCallback(() => {
    rpc<Debtor[]>('mb_debtors', { p_branch: branch.id }).then((d) => setDebtors(d ?? [])).catch(() => setDebtors([]));
  }, [branch.id]);
  useEffect(() => { loadDebtors(); }, [loadDebtors]);

  const issue = async () => {
    if (!window.confirm(t('mb.issueAsk', { date: until }))) return;
    setBusy(true);
    try {
      const n = await rpc<number>('mb_issue_dues', { p_branch: branch.id, p_until: until });
      flash(true, t('mb.issued', { n: n ?? 0 }));
      loadDebtors(); load(); onChanged();
    } catch (e) { flash(false, mbError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  const r = res?.key === key ? res.data : undefined;
  const tile = (label: string, value: string, hint?: string) => (
    <Card className="!p-3">
      <p className={`text-xs ${ui.muted}`}>{label}</p>
      <p className="text-xl font-extrabold">{value}</p>
      {hint && <p className={`text-xs ${ui.muted}`}>{hint}</p>}
    </Card>
  );
  const pct = (a: { present: number; total: number }) => (a.total > 0 ? `${Math.round((a.present * 100) / a.total)} %` : '—');

  return (
    <div className="space-y-4">
      {p['members.dues'] && !soloLectura && (
        <Card className="space-y-2">
          <h3 className="font-bold">🧾 {t('mb.issueDues')}</h3>
          <p className={`text-xs ${ui.muted}`}>{t('mb.issueHint')}</p>
          <div className="flex flex-wrap items-end gap-2">
            <div><label className={ui.label}>{t('mb.issueUntil')}</label><input type="date" value={until} min={branch.today} max={plusDays(branch.today, 31)} onChange={(e) => e.target.value && setUntil(e.target.value)} className={ui.input} /></div>
            <button type="button" disabled={busy} onClick={() => void issue()} className={ui.btnPrimary}>{busy ? t('common.wait') : t('mb.issueDues')}</button>
          </div>
        </Card>
      )}

      {debtors !== null && (
        <div className="space-y-1">
          <h3 className={`text-sm font-bold ${ui.muted}`}>💳 {t('mb.debtors')} · {new Set(debtors.map((d) => d.membership_id)).size}</h3>
          {debtors.length === 0 ? <Card><p className={`text-sm ${ui.muted}`}>{t('mb.noDebtors')}</p></Card> : (
            <Card className="divide-y divide-slate-200 !p-0 dark:divide-slate-800">
              {debtors.map((d) => (
                <div key={`${d.membership_id}|${d.number}`} className="flex items-center justify-between gap-3 p-3">
                  <button type="button" onClick={() => onOpen(d.membership_id)} className="min-w-0 text-left">
                    <p className="truncate font-semibold hover:underline">{d.name}</p>
                    <p className={`text-xs ${ui.muted}`}>{d.plan} · #{d.number} · {t('mb.daysOwed', { n: d.days })}</p>
                  </button>
                  <span className="flex shrink-0 items-center gap-2 text-sm">
                    <b className="text-red-600 dark:text-red-400">{fmt(d.balance)}</b>
                    {d.phone && <a href={whatsappLink(d.phone)} target="_blank" rel="noreferrer" aria-label={t('mb.whatsapp')} className="text-lg">💬</a>}
                  </span>
                </div>
              ))}
            </Card>
          )}
        </div>
      )}

      {p['members.reports'] && (
        <div className="space-y-3">
          <div className="flex flex-wrap items-end gap-2">
            <div><label className={ui.label}>{t('sales.from')}</label><input type="date" value={from} max={to} onChange={(e) => e.target.value && setFrom(e.target.value)} className={ui.input} /></div>
            <div><label className={ui.label}>{t('sales.to')}</label><input type="date" value={to} min={from} onChange={(e) => e.target.value && setTo(e.target.value)} className={ui.input} /></div>
          </div>
          {res?.key !== key ? <Loading /> : res.err ? <Card><p className="text-sm text-red-600 dark:text-red-400">{res.err}</p></Card> : r && (
            <>
              <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
                {tile(t('mb.r.active'), String(r.active), t('mb.r.frozen', { n: r.frozen }))}
                {tile(t('mb.r.expired'), String(r.expired), t('mb.r.expiredHint'))}
                {tile(t('mb.r.new'), String(r.new), t('mb.r.cancelled', { n: r.cancelled }))}
                {tile(t('mb.r.billed'), fmt(r.billed), t('mb.r.renewed', { n: r.renewed }))}
                {tile(t('mb.r.debt'), fmt(r.debt), t('mb.r.debtors', { n: r.debtors }))}
                {branch.kind === 'gym' && tile(t('mb.r.checkins'), String(r.checkins))}
                {tile(t('mb.attendance'), pct(r.attendance), `${r.attendance.present} / ${r.attendance.total}`)}
              </div>
              {r.plans.length > 0 && (
                <Card className="space-y-1 text-sm">
                  <h3 className="font-bold">{word(t, branch.kind, 'plans')}</h3>
                  {r.plans.map((x) => <p key={x.name} className="flex justify-between gap-2"><span>{x.name}</span><b>{t('mb.activeN', { n: x.active })}</b></p>)}
                </Card>
              )}
              {r.groups.length > 0 && (
                <Card className="space-y-1 text-sm">
                  <h3 className="font-bold">{word(t, branch.kind, 'groups')}</h3>
                  {r.groups.map((x) => <p key={x.name} className="flex justify-between gap-2"><span>{x.name}</span><b>{t('mb.attendance')} {pct(x)}</b></p>)}
                </Card>
              )}
            </>
          )}
        </div>
      )}
    </div>
  );
}
