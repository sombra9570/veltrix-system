'use client';
import Link from 'next/link';
import { useEffect, useState } from 'react';
import { rpc, supabase } from '../../../lib/supabase';
import { useOwner } from './owner-context';
import { Card, UsageBar, useHeaderSlot } from '../_nucleo/interfaz/shell';
import { MenuTile, TileGrid } from '../collector/tiles';
import { useBackButton } from '../_nucleo/datos/use-back';
import { useScrollMemory } from '../_nucleo/datos/scroll-memory';
import type { DictKey } from '../../i18n/es';
import { ApprovalsTray } from '../_nucleo/organizacion/approvals';
import { StoreOrdersBanner } from '../_rubros/tienda-virtual/store-orders-alert';
import { ui } from '../../site-header';
import { useT } from '../../i18n';
import { GrowthCurves } from './growth';
import { FitText, Skel, Loading } from '../_nucleo/interfaz/fit';
import { BrandingCard } from '../_nucleo/organizacion/branding';
import { useAhora } from '../../../lib/hooks';

function money(amount: number, currency: string, lang: string) {
  try {
    return new Intl.NumberFormat(lang, { style: 'currency', currency, maximumFractionDigits: 2 }).format(amount);
  } catch {
    return `${currency} ${amount.toFixed(2)}`;
  }
}

type CFund = { id: string; name: string; currency: string; balance: number; portfolio: number; days?: { day: string; cash: number; digital: number; lent: number }[] };

type GPeriods = { id: string; periods: { at: string | null; collected: number; lent: number }[] };
type GRoute = { id: string; name: string; currency: string; days: { day: string; cash: number; digital: number; lent: number }[] };

function Bars({ vals, labels, color }: { vals: number[]; labels: string[]; color: string }) {
  const max = Math.max(...vals, 0.0001);
  return (
    <div className="flex h-28 items-end gap-1">
      {vals.map((v, i) => (
        <div key={i} className="flex h-full min-w-0 flex-1 flex-col items-center justify-end gap-1">
          <div className={`w-full rounded-t-md ${color} ${i === vals.length - 1 ? '' : 'opacity-60'}`} style={{ height: `${Math.max(2, (v / max) * 100)}%` }} title={String(v)} />
          <span className={`truncate text-[9px] ${ui.muted}`}>{labels[i]}</span>
        </div>
      ))}
    </div>
  );
}

/** Indicador de crecimiento: cobro o préstamo, día a día o semana a semana, todas las rutas o ruta por ruta */
function GrowthCard() {
  const { orgId } = useOwner();
  const { t, lang } = useT();
  const [data, setData] = useState<GRoute[] | null>(null);
  const [metric, setMetric] = useState<'collect' | 'loan'>('collect');
  const [gran, setGran] = useState<'day' | 'week'>('week');
  const [scope, setScope] = useState('all');
  const [per, setPer] = useState<GPeriods[]>([]);
  const ahora = useAhora();
  useEffect(() => { if (orgId) rpc<GPeriods[]>('route_growth_periods', { p_org: orgId, p_n: 3 }).then((r) => setPer(r ?? [])).catch(() => setPer([])); }, [orgId]);
  useEffect(() => { if (orgId) rpc<GRoute[]>('route_growth', { p_org: orgId }).then((r) => setData(r ?? [])).catch(() => setData([])); }, [orgId]);
  if (!data) return <Card className="space-y-4"><Skel className="h-8 w-40" /><Skel className="h-10" /><Skel className="h-4 w-32" /><Skel className="h-28" /></Card>;
  if (data.length === 0) return null;
  const cur = data[0].currency;
  const val = (d: GRoute['days'][number]) => (metric === 'collect' ? Number(d.cash) + Number(d.digital) : Number(d.lent));
  const series = (rs: GRoute[]) => {
    const n = gran === 'day' ? 14 : 3;
    const out: number[] = [];
    // Por periodo: cada barra es de una liquidación a la siguiente (los 2 últimos cerrados + el actual)
    if (gran === 'week') {
      for (let k = n - 1; k >= 0; k--) {
        out.push(rs.reduce((a, r) => {
          const ps = per.find((x) => x.id === r.id)?.periods ?? [];
          const p = ps[ps.length - 1 - k];
          return a + (p ? Number(metric === 'collect' ? p.collected : p.lent) : 0);
        }, 0));
      }
      return out;
    }
    for (let k = n - 1; k >= 0; k--) {
      out.push(rs.reduce((a, r) => {
        const ds = r.days ?? [];
        return a + (gran === 'day' ? (ds[k] ? val(ds[k]) : 0) : ds.slice(k * 7, k * 7 + 7).reduce((x, d) => x + val(d), 0));
      }, 0));
    }
    return out;
  };
  const labels = gran === 'day'
    ? Array.from({ length: 14 }, (_, i) => { const d = new Date(ahora - (13 - i) * 86_400_000); return String(d.getDate()); })
    : [2, 1, 0].map((k) => { const at = per.flatMap((x) => x.periods).filter((p) => p.at).map((p) => p.at as string).sort(); return k === 0 ? t('day.sinceLiqShort') : (at[at.length - k] ? new Date(at[at.length - k]).toLocaleDateString(lang, { day: '2-digit', month: '2-digit' }) : '—'); });
  const color = metric === 'collect' ? 'bg-emerald-500' : 'bg-violet-500';
  const delta = (v: number[]) => {
    const a = v[v.length - 1], b = v[v.length - 2];
    if (!(b > 0)) return null;
    const pct = Math.round(((a - b) / b) * 100);
    return pct >= 0 ? <span className="font-bold text-emerald-600 dark:text-emerald-400">{t('gr.up', { pct })}</span> : <span className="font-bold text-red-600 dark:text-red-400">{t('gr.down', { pct: Math.abs(pct) })}</span>;
  };
  const chosen = scope === 'all' ? data : data.filter((r) => r.id === scope);
  const groups = scope === 'each' ? data.map((r) => ({ name: r.name, rs: [r] })) : [{ name: scope === 'all' ? t('gr.all') : chosen[0]?.name ?? '', rs: chosen }];
  const seg = (on: boolean) => `rounded-lg px-3 py-1.5 text-sm font-semibold cursor-pointer ${on ? 'bg-blue-600 text-white' : ''}`;
  void lang;
  return (
    <Card className="space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h2 className="font-bold">📈 {t('gr.title')}</h2>
        <div className="flex flex-wrap gap-2">
          <div className="grid grid-cols-2 gap-1 rounded-xl border border-slate-300 p-1 dark:border-slate-700">
            <button type="button" className={seg(metric === 'collect')} onClick={() => setMetric('collect')}>{t('gr.collect')}</button>
            <button type="button" className={seg(metric === 'loan')} onClick={() => setMetric('loan')}>{t('gr.loan')}</button>
          </div>
          <div className="grid grid-cols-2 gap-1 rounded-xl border border-slate-300 p-1 dark:border-slate-700">
            <button type="button" className={seg(gran === 'day')} onClick={() => setGran('day')}>{t('cx.sum.day')}</button>
            <button type="button" className={seg(gran === 'week')} onClick={() => setGran('week')}>{t('day.sinceLiqShort')}</button>
          </div>
        </div>
      </div>
      <select value={scope} onChange={(e) => setScope(e.target.value)} className={`${ui.input} !w-auto max-sm:!w-full`}>
        <option value="all">{t('gr.all')}</option>
        {data.length > 1 && <option value="each">{t('gr.each')}</option>}
        {data.map((r) => <option key={r.id} value={r.id}>{r.name}</option>)}
      </select>
      <div className={`grid gap-4 ${groups.length > 1 ? 'sm:grid-cols-2 xl:grid-cols-3' : ''}`}>
        {groups.map((g) => {
          const v = series(g.rs);
          return (
            <div key={g.name} className="space-y-2">
              <div className="flex flex-wrap items-baseline justify-between gap-2 text-xs">
                <b>{g.name}</b>
                <span>{money(v[v.length - 1], cur, lang)} · {delta(v)}</span>
              </div>
              <Bars vals={v} labels={labels} color={color} />
            </div>
          );
        })}
      </div>
    </Card>
  );
}

/** Inicio de una empresa de cobranza: cifras de todas las rutas juntas, por día o por semana */
type HomeScreen = 'home' | 'curves' | 'routes' | 'brand';

/**
 * Inicio de una empresa de cobranza: en el celular cabe en una sola pantalla (las 4 cifras y tres botones);
 * las curvas, las rutas y los datos de la empresa se abren aparte.
 */
function CobranzaHome() {
  const { userName, orgId } = useOwner();
  const { t, lang } = useT();
  const [funds, setFunds] = useState<CFund[] | null>(null);
  const [period, setPeriod] = useState<'day' | 'week'>('day');
  const [screen, setScreen] = useState<HomeScreen>('home');
  useEffect(() => { if (orgId) rpc<CFund[]>('route_funds_admin', { p_org: orgId }).then((f) => setFunds(f ?? [])).catch(() => setFunds([])); }, [orgId]);
  // Sin rutas todavía: la moneda es la de la empresa (no dólares)
  const [baseCur, setBaseCur] = useState<string | null>(null);
  useEffect(() => {
    if (!orgId) return;
    supabase.from('companies').select('base_currency').eq('org_id', orgId).is('deleted_at', null).limit(1)
      .then(({ data }) => setBaseCur(data?.[0]?.base_currency ?? null));
  }, [orgId]);
  const back = () => setScreen('home');
  useBackButton(screen !== 'home' ? 1 : 0, back);
  useScrollMemory(screen);
  const titles: Record<Exclude<HomeScreen, 'home'>, DictKey> = { curves: 'gr2.title', routes: 'nav.routes', brand: 'brand.title' };
  useHeaderSlot(screen === 'home' ? null : { title: t(titles[screen]), onBack: back }, [screen, lang]);

  const cur = funds?.[0]?.currency ?? baseCur ?? 'USD';
  const rows = (f: CFund) => period === 'day' ? (f.days ?? []).slice(0, 1) : (f.days ?? []);
  const collected = (f: CFund) => rows(f).reduce((a, d) => a + Number(d.cash) + Number(d.digital), 0);
  const lent = (f: CFund) => rows(f).reduce((a, d) => a + Number(d.lent), 0);
  const sum = (fn: (f: CFund) => number) => (funds ?? []).reduce((a, f) => a + fn(f), 0);
  const lbl = `text-xs font-semibold uppercase tracking-wide ${ui.muted}`;
  const per = period === 'day' ? t('cx.sum.day') : t('day.sinceLiqShort');
  const periodToggle = (
    <div className="grid grid-cols-2 gap-1 rounded-xl border border-slate-300 p-1 dark:border-slate-700">
      {(['day', 'week'] as const).map((p) => (
        <button key={p} type="button" onClick={() => setPeriod(p)}
          className={`rounded-lg px-4 py-1.5 text-sm font-semibold cursor-pointer ${period === p ? 'bg-blue-600 text-white' : ''}`}>{t(p === 'day' ? 'cx.sum.day' : 'day.sinceLiqShort')}</button>
      ))}
    </div>
  );

  if (screen === 'curves') return <div className="space-y-5"><GrowthCurves /><GrowthCard /></div>;
  if (screen === 'brand') return orgId ? <BrandingCard orgId={orgId} /> : null;
  if (screen === 'routes') {
    return (
      <div className="space-y-4">
        <div className="flex justify-end">{periodToggle}</div>
        <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
          {funds === null ? <><Skel className="h-40" /><Skel className="h-40 max-sm:hidden" /></> : funds.length === 0 ? <Card><p className={`text-sm ${ui.muted}`}>{t('routes.empty')}</p></Card> : funds.map((f) => (
            <Card key={f.id}>
              <p className={`mb-2 text-xs font-bold ${ui.muted}`}>{f.name} · {per}</p>
              <div className="grid grid-cols-2 gap-2 text-xs">
                <p><span className={ui.muted}>{t('cx.sum.collected')}</span><br /><FitText className="text-base font-bold">{money(collected(f), f.currency, lang)}</FitText></p>
                <p><span className={ui.muted}>{t('cx.sum.lent')}</span><br /><FitText className="text-base font-bold">{money(lent(f), f.currency, lang)}</FitText></p>
                <p><span className={ui.muted}>{t('cx.sum.current')}</span><br /><FitText className="text-base font-bold">{money(Number(f.balance), f.currency, lang)}</FitText></p>
                <p><span className={ui.muted}>{t('cx.sum.portfolio')}</span><br /><FitText className="text-base font-bold">{money(Number(f.balance) + Number(f.portfolio), f.currency, lang)}</FitText></p>
              </div>
            </Card>
          ))}
        </div>
      </div>
    );
  }

  return (
    <div className="space-y-5">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div>
          <h1 className="text-xl font-extrabold sm:text-2xl">{t('owner.welcome', { name: userName.split(' ')[0] || '' })}</h1>
          <p className={`text-sm ${ui.muted}`}>{t('rep.cobSubtitle')}</p>
        </div>
        {periodToggle}
      </div>
      <StoreOrdersBanner />
      <ApprovalsTray />
      <div className="grid grid-cols-2 gap-3 desk:grid-cols-4">
        <Card><p className={lbl}>{t('cx.sum.collected')} · {per}</p>
          {funds === null ? <Skel className="mt-2 h-8 w-24" /> : <FitText className="mt-2 text-2xl font-extrabold text-emerald-600 dark:text-emerald-400">{money(sum(collected), cur, lang)}</FitText>}</Card>
        <Card><p className={lbl}>{t('cx.sum.lent')} · {per}</p>
          {funds === null ? <Skel className="mt-2 h-8 w-24" /> : <FitText className="mt-2 text-2xl font-extrabold text-violet-600 dark:text-violet-400">{money(sum(lent), cur, lang)}</FitText>}</Card>
        <Card><p className={lbl}>{t('cx.sum.current')}</p>
          {funds === null ? <Skel className="mt-2 h-8 w-24" /> : <FitText className="mt-2 text-2xl font-extrabold">{money(sum((f) => Number(f.balance)), cur, lang)}</FitText>}</Card>
        <Card><p className={lbl}>{t('cx.sum.portfolio')}</p>
          {funds === null ? <Skel className="mt-2 h-8 w-24" /> : <FitText className="mt-2 text-2xl font-extrabold">{money(sum((f) => Number(f.balance) + Number(f.portfolio)), cur, lang)}</FitText>}</Card>
      </div>
      <TileGrid cols={3} deskCols={4}>
        <MenuTile icon="refresh" tone="blue" label={t('gr2.title')} onClick={() => setScreen('curves')} />
        <MenuTile icon="pin" tone="plain" label={t('nav.routes')} onClick={() => setScreen('routes')} />
        {orgId && <MenuTile icon="sliders" tone="plain" label={t('brand.title')} onClick={() => setScreen('brand')} />}
      </TileGrid>
    </div>
  );
}

export default function OwnerHome() {
  const { cobranza, orgId } = useOwner();
  // Cobranza: los datos de la empresa se abren desde un botón del inicio (el inicio cabe en una pantalla)
  if (cobranza) return <CobranzaHome />;
  return (
    <div className="space-y-6">
      <GenericHome />
      {orgId && <BrandingCard orgId={orgId} />}
    </div>
  );
}

function GenericHome() {
  const { overview, userName } = useOwner();
  const { t, lang } = useT();
  const firstName = userName.split(' ')[0] || '';

  if (!overview) {
    return <Loading />;
  }
  const u = overview.usage;
  const plan = overview.org.plan_name;

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-xl font-extrabold sm:text-2xl">{t('owner.welcome', { name: firstName })}</h1>
        <p className={`text-sm ${ui.muted}`}>{t('owner.subtitle')}</p>
      </div>

      <StoreOrdersBanner />
      <ApprovalsTray />

      {/* HOY */}
      <div className="grid grid-cols-2 gap-3 sm:gap-4 desk:grid-cols-4">
        <Card className="col-span-2">
          <p className={`text-xs font-semibold uppercase tracking-wide ${ui.muted}`}>{t('owner.collectedToday')}</p>
          {overview.today.length === 0 ? (
            <p className="mt-2 text-sm text-slate-500 dark:text-slate-400">{t('owner.noPaymentsToday')}</p>
          ) : (
            <div className="mt-2 space-y-1">
              {overview.today.map((x) => (
                <p key={x.currency} className="text-2xl font-extrabold sm:text-3xl">
                  {money(Number(x.amount), x.currency, lang)}
                  <span className={`block text-sm font-semibold sm:ml-2 sm:inline ${ui.muted}`}>{t('owner.payments', { n: x.count })}</span>
                </p>
              ))}
            </div>
          )}
        </Card>
        <Card>
          <p className={`text-xs font-semibold uppercase tracking-wide ${ui.muted}`}>{t('owner.openShifts')}</p>
          <p className="mt-2 text-2xl font-extrabold sm:text-3xl">{overview.open_shifts}</p>
        </Card>
        <Card>
          <p className={`text-xs font-semibold uppercase tracking-wide ${ui.muted}`}>{t('owner.toReview')}</p>
          <p className="mt-2 text-2xl font-extrabold sm:text-3xl">{overview.pending_reversals + overview.pending_settlements}</p>
          <p className={`mt-1 text-xs ${ui.muted}`}>
            {t('owner.pendingReversals', { n: overview.pending_reversals })} · {t('owner.pendingSettlements', { n: overview.pending_settlements })}
          </p>
        </Card>
      </div>

      <GrowthCurves />

      <div className="grid gap-4 desk:grid-cols-3">
        {/* USO DEL PLAN */}
        <Card className="desk:col-span-2">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <h2 className="font-bold">{t('owner.planUsage')}</h2>
            <span className="rounded-full bg-blue-50 px-3 py-1 text-xs font-bold text-blue-700 dark:bg-blue-500/10 dark:text-blue-300">
              {t('owner.planName', { plan })}
            </span>
          </div>
          <div className="mt-4 space-y-4">
            <UsageBar label={t('owner.usageBranches')} used={u.branches.used} max={u.branches.max} />
            <UsageBar label={t('owner.usageUsers')} used={u.users.used} max={u.users.max} />
            <UsageBar label={t('owner.usageCompanies')} used={u.companies.used} max={u.companies.max} />
          </div>
          <p className={`mt-4 text-xs ${ui.muted}`}>{t('owner.extrasHint')}</p>
        </Card>

        {/* ACCESOS RÁPIDOS */}
        <Card>
          <h2 className="font-bold">{t('owner.quickActions')}</h2>
          <div className="mt-4 grid gap-2">
            <Link href="/dashboard/owner/equipo" className={`${ui.btnPrimary} justify-start`}>👥 {t('owner.addWorker')}</Link>
            <Link href="/dashboard/owner/sucursales" className={`${ui.btnGhost} justify-start`}>🏢 {t('owner.addBranch')}</Link>
          </div>
        </Card>
      </div>
    </div>
  );
}
