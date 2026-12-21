'use client';
// Gimnasio y academia: socios o alumnos. Búsqueda por nombre, teléfono o cédula y filtro por estado; vender una
// membresía o inscribir en un curso (permiso "Vender membresías"); la clase de prueba va con su propio permiso y el
// paquete de entrenamiento personal, con su entrenador. La primera cuota queda para cobrar en caja.
import { useCallback, useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { Loading } from '../../_nucleo/interfaz/fit';
import { parseAmount } from '../../_nucleo/datos/format';
import { mbError, stateTone, word, TRAINER_ROLES, type MbBranch, type MemberRow, type Plan, type Setup } from './tipos';

const FILTERS = ['', 'active', 'frozen', 'expired', 'debt'] as const;

export function Socios({ branch, setup, onOpen, onChanged, flash, fmt, soloLectura }: {
  branch: MbBranch; setup: Setup; onOpen: (id: string) => void; onChanged: () => void;
  flash: (ok: boolean, text: string) => void; fmt: (n: number) => string; soloLectura: boolean;
}) {
  const { t } = useT();
  const p = branch.perms;
  const [q, setQ] = useState('');
  const [state, setState] = useState<(typeof FILTERS)[number]>('');
  const [rows, setRows] = useState<{ key: string; list: MemberRow[] | null; err: string } | null>(null);
  const [sell, setSell] = useState(false);
  const key = `${branch.id}|${q.trim()}|${state}`;
  // Planes que este rol puede vender: la prueba con "Dar clase de prueba"; los demás con "Vender membresías"
  const sellable = setup.plans.filter((x) => (x.trial ? p['members.trial'] : p['members.sell']));
  const canSell = !!(p['members.sell'] || p['members.trial']);

  const load = useCallback(() => {
    rpc<MemberRow[]>('mb_members', { p_branch: branch.id, p_q: q.trim() || null, p_state: state || null })
      .then((list) => setRows({ key, list: list ?? [], err: '' }))
      .catch((e) => setRows({ key, list: null, err: mbError((e as Error).message, t) }));
  }, [branch.id, q, state, key, t]);
  useEffect(() => { const id = window.setTimeout(load, 250); return () => window.clearTimeout(id); }, [load]);

  if (sell) return <SellForm branch={branch} setup={setup} plans={sellable} flash={flash} fmt={fmt} onCancel={() => setSell(false)}
    onDone={(id) => { setSell(false); onChanged(); onOpen(id); }} />;

  return (
    <div className="space-y-3">
      <div className="flex flex-wrap items-end gap-2">
        <input value={q} onChange={(e) => setQ(e.target.value)} placeholder={t('mb.search')} aria-label={t('mb.search')} className={`${ui.input} min-w-0 flex-1`} />
        <select value={state} onChange={(e) => setState(e.target.value as (typeof FILTERS)[number])} aria-label={t('mb.filter')} className={`${ui.input} !w-auto`}>
          {FILTERS.map((f) => <option key={f} value={f}>{t(f ? (`mb.f.${f}` as DictKey) : 'mb.f.all')}</option>)}
        </select>
        {canSell && !soloLectura && (
          <button type="button" disabled={sellable.length === 0} onClick={() => setSell(true)} className={ui.btnPrimary}>➕ {word(t, branch.kind, 'sell')}</button>
        )}
      </div>
      {sellable.length === 0 && canSell && <p className={`text-sm ${ui.muted}`}>{t('mb.plansFirst')}</p>}
      {rows?.key !== key ? <Loading list /> : rows.err ? (
        <Card><p className="text-sm text-red-600 dark:text-red-400">{rows.err}</p></Card>
      ) : (rows.list ?? []).length === 0 ? (
        <Card><p className={`text-sm ${ui.muted}`}>{t('mb.noMembers')}</p></Card>
      ) : (
        <Card className="divide-y divide-slate-200 !p-0 dark:divide-slate-800">
          {(rows.list ?? []).map((m) => (
            <button key={m.id} type="button" onClick={() => onOpen(m.id)} className="flex w-full items-start justify-between gap-3 p-3 text-left hover:bg-slate-50 dark:hover:bg-slate-800/40">
              <div className="min-w-0">
                <p className="truncate font-semibold">{m.name}</p>
                <p className={`text-xs ${ui.muted}`}>
                  {m.plan}{m.group ? ` · ${m.group}` : ''}{m.trainer ? ` · ${m.trainer}` : ''}{m.titular ? ` · ${t('mb.titularOf', { name: m.titular })}` : ''} · {t('mb.endsOn', { date: m.ends_on })}
                  {m.sessions_left != null && <> · {t('mb.sessionsLeft', { n: m.sessions_left })}</>}
                </p>
              </div>
              <span className="flex shrink-0 flex-col items-end gap-1 text-right text-xs">
                <span className={`rounded-full px-2 py-0.5 font-bold ${stateTone[m.state]}`}>{t(`mb.s.${m.state}` as DictKey)}</span>
                {m.debt > 0 && <span className="font-bold text-red-600 dark:text-red-400">{t('mb.owes', { amount: fmt(m.debt) })}</span>}
              </span>
            </button>
          ))}
        </Card>
      )}
    </div>
  );
}

function SellForm({ branch, setup, plans, flash, fmt, onCancel, onDone }: {
  branch: MbBranch; setup: Setup; plans: Plan[]; flash: (ok: boolean, text: string) => void; fmt: (n: number) => string;
  onCancel: () => void; onDone: (membershipId: string) => void;
}) {
  const { t } = useT();
  const [plan, setPlan] = useState(plans[0]?.id ?? '');
  const pl = plans.find((x) => x.id === plan);
  const trainers = setup.staff.filter((x, i, all) => TRAINER_ROLES.includes(x.role) && all.findIndex((y) => y.id === x.id) === i);
  const [trainer, setTrainer] = useState('');
  const [agreement, setAgreement] = useState('');
  const [birth, setBirth] = useState('');
  const ag = setup.agreements.find((x) => x.id === agreement);
  const trainerId = trainers.some((x) => x.id === trainer) ? trainer : '';
  const groups = setup.groups.filter((g) => g.plan_id === plan);
  const [group, setGroup] = useState('');
  const [starts, setStarts] = useState(branch.today);
  const [name, setName] = useState('');
  const [phone, setPhone] = useState('');
  const [doc, setDoc] = useState('');
  const [price, setPrice] = useState('');
  const [busy, setBusy] = useState(false);
  const groupId = groups.some((g) => g.id === group) ? group : (groups[0]?.id ?? '');

  const save = async () => {
    if (!pl) return;
    let p: number | null = null;
    if (price.trim()) {
      p = parseAmount(price);
      if (Number.isNaN(p) || p < 0) return flash(false, t('cash.invalidAmount'));
    }
    setBusy(true);
    try {
      const id = await rpc<string>('mb_sell', {
        p_branch: branch.id, p_plan: pl.id, p_group: groupId || null, p_starts: starts, p_name: name.trim(), p_phone: phone.trim() || null,
        p_doc: doc.trim(), p_customer: null, p_price: p, p_trainer: pl.personal ? trainerId || null : null,
        p_agreement: !pl.trial && ag ? ag.id : null, p_birth: birth || null,
      });
      flash(true, t('mb.sold'));
      onDone(id);
    } catch (e) { flash(false, mbError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  const base = pl ? (ag && !pl.trial ? Math.round(pl.price * (100 - Number(ag.discount_pct))) / 100 : Number(pl.price)) : 0;
  const first = pl ? Number(price.trim() ? parseAmount(price) || 0 : base) + Number(pl.enrollment_fee) : 0;
  return (
    <Card className="space-y-3">
      <h3 className="font-bold">➕ {word(t, branch.kind, 'sell')}</h3>
      <div className="grid grid-cols-2 gap-2">
        <div className="col-span-2 sm:col-span-1"><label className={ui.label}>{word(t, branch.kind, 'plan')}</label>
          <select value={plan} onChange={(e) => { setPlan(e.target.value); setGroup(''); }} className={ui.input}>
            {plans.map((x) => <option key={x.id} value={x.id}>{x.name} · {fmt(x.price)}</option>)}
          </select>
        </div>
        {pl?.personal && (
          <div className="col-span-2 sm:col-span-1"><label className={ui.label}>{t('mb.trainer')}</label>
            <select value={trainerId} onChange={(e) => setTrainer(e.target.value)} className={ui.input}>
              <option value="">—</option>
              {trainers.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
            </select>
          </div>
        )}
        {(groups.length > 0 || pl?.requires_group) && (
          <div className="col-span-2 sm:col-span-1"><label className={ui.label}>{word(t, branch.kind, 'group')}</label>
            <select value={groupId} onChange={(e) => setGroup(e.target.value)} className={ui.input}>
              {groups.length === 0 && <option value="">{t('mb.noGroupsForPlan')}</option>}
              {groups.map((g) => <option key={g.id} value={g.id}>{g.name} · {g.start_time} · {t('mb.taken', { n: g.enrolled ?? 0, cap: g.capacity })}</option>)}
            </select>
          </div>
        )}
        <div><label className={ui.label}>{t('mb.startsOn')}</label><input type="date" value={starts} min={branch.today} onChange={(e) => e.target.value && setStarts(e.target.value)} className={ui.input} /></div>
        <div><label className={ui.label}>{t('mb.doc')}</label><input value={doc} maxLength={24} onChange={(e) => setDoc(e.target.value)} className={ui.input} /></div>
        <div className="col-span-2 sm:col-span-1"><label className={ui.label}>{t('mb.name')}</label><input value={name} maxLength={120} onChange={(e) => setName(e.target.value)} className={ui.input} /></div>
        <div className="col-span-2 sm:col-span-1"><label className={ui.label}>{t('mb.phone')}</label><input inputMode="tel" value={phone} maxLength={30} onChange={(e) => setPhone(e.target.value)} className={ui.input} /></div>
        {setup.agreements.length > 0 && !pl?.trial && (
          <div className="col-span-2 sm:col-span-1"><label className={ui.label}>{t('mb.agreement')}</label>
            <select value={agreement} onChange={(e) => setAgreement(e.target.value)} className={ui.input}>
              <option value="">—</option>
              {setup.agreements.map((x) => <option key={x.id} value={x.id}>{x.name} · {t('mb.discountN', { n: Number(x.discount_pct) })}</option>)}
            </select>
          </div>
        )}
        <div><label className={ui.label}>{t('mb.birthDate')}</label><input type="date" value={birth} max={branch.today} onChange={(e) => setBirth(e.target.value)} className={ui.input} /></div>
        {branch.perms['members.price'] && (
          <div><label className={ui.label}>{t('mb.pricePeriod')}</label><input inputMode="decimal" value={price} placeholder={pl ? String(base) : ''} onChange={(e) => setPrice(e.target.value)} className={ui.input} /></div>
        )}
      </div>
      <p className={`text-xs ${ui.muted}`}>{t('mb.docHint')}</p>
      {pl?.trial && <p className={`text-xs ${ui.muted}`}>{t('mb.trialHint')}</p>}
      {pl && <p className="text-sm">{t('mb.firstDue', { amount: fmt(first) })}{Number(pl.enrollment_fee) > 0 && <> · {t('mb.withFee', { amount: fmt(pl.enrollment_fee) })}</>}</p>}
      <div className="flex gap-2">
        <button type="button" disabled={busy || !pl || !doc.trim() || (pl.requires_group && !groupId) || (pl.personal && !trainerId)} onClick={() => void save()} className={`${ui.btnPrimary} flex-1`}>
          {busy ? t('common.wait') : word(t, branch.kind, 'sell')}
        </button>
        <button type="button" onClick={onCancel} className={ui.btnGhost}>{t('prod.cancel')}</button>
      </div>
    </Card>
  );
}
