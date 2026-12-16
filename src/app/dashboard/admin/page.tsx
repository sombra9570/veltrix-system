'use client';
import { useState, useEffect, useCallback } from 'react';
import { useRouter } from 'next/navigation';
import { useLanguage } from '../../language-selector';
import { BrandMark } from '../../site-header';
import { LanguageDropdown, RegionalStatusBar, translations } from './regional-tools';
import { useVeltrixAuth } from '../../auth-system';
import { rpc, supabase } from '../../../lib/supabase';
import { Spinner } from '../../spinner';
import { TransferAdmin } from './transfer-admin';
import { StreetRequests } from './street-requests';
import { NetBanner } from '../_nucleo/datos/sync';
import { PlatformBell } from './platform-bell';
import { SweepFiles, AutoPurgePanel } from './purge-org';
import { ClientesPanel, RegistrarPago, loadPayTarget, targetLine, type ClientFilter, type MailDraft } from './clientes-panel';
import { AvisosPanel } from './avisos-panel';
import { RecursosPanel } from './recursos-panel';
import { ActividadPanel } from './actividad-panel';
import { ConocimientoPanel } from './conocimiento-panel';
import { DemoPanel } from './demo-panel';
import { IconClose, IconRefresh, EN_LINEA } from '../../icons';
import { ThemeToggle } from '../../theme';
import { useLoadOnOpen } from '../../../lib/hooks';

// Lo que devuelve la función platform_metrics() de la base de datos. Las demos van aparte y no cuentan en las cifras.
type OrgRow = {
  org_id: string; name: string; email: string; plan: string; price_usd: number;
  state: string; created_at: string; trial_ends_at: string | null; next_billing_date: string | null;
};
type MrrMovement = {
  month: string; new_usd: number; new_count: number; reactivation_usd: number;
  expansion_usd: number; contraction_usd: number; churn_usd: number; churn_count: number;
};
type Metrics = {
  generated_at: string;
  funnel: { total: number; trial: number; pilot: number; paid: number; debt: number; expired: number; demo: number };
  mrr_usd: number;
  arpu_usd: number | null;
  paying_accounts: number;
  mrr_movements: MrrMovement[];
  month_billing: { collected_usd: number; payments: number; pending_usd: number; pending_count: number };
  receivables: {
    total_usd: number;
    buckets: { label: string; count: number; usd: number }[];
    accounts: { org_id: string; name: string; email: string; days: number; debt_usd: number }[];
  };
  conversion: { trials_finished: number; converted: number };
  churn_30d: number;
  churn_30d_usd: number;
  churn_rate_30d: number | null;
  expired_trials_30d: number;
  trials_expiring: { org_id: string; name: string; email: string; plan: string; trial_ends_at: string; days_left: number }[];
  organizations: OrgRow[];
  growth: { month: string; new_orgs: number; revenue_usd: number }[];
};
type AdminTab = 'menu' | 'tests' | 'home' | 'clients' | 'billing' | 'plans' | 'notices' | 'usage' | 'activity' | 'knowledge' | 'tools';

const MONTHS = ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'];
const monthLabel = (ym: string) => MONTHS[Number(ym.slice(5, 7)) - 1] + ' ' + ym.slice(2, 4);
const fmtDate = (d: string | null) => (d ? new Date(d.length === 10 ? `${d}T12:00:00` : d).toLocaleDateString('es-BO') : '—');

function BarChart({
  data, color, format,
}: { data: { label: string; value: number }[]; color: string; format: (n: number) => string }) {
  const max = Math.max(1, ...data.map((d) => d.value));
  return (
    <div className="flex items-end gap-0.5 sm:gap-1.5 h-40 pt-4 min-w-0">
      {data.map((d) => (
        <div key={d.label} className="flex-1 min-w-0 flex flex-col items-center justify-end h-full gap-1 group">
          <span className="hidden sm:block text-[10px] text-slate-400 opacity-0 group-hover:opacity-100 transition truncate max-w-full">
            {format(d.value)}
          </span>
          <div
            className={`w-full rounded-t-md ${color} transition-all`}
            style={{ height: `${Math.max(d.value > 0 ? 4 : 1, (d.value / max) * 100)}%`, opacity: d.value > 0 ? 1 : 0.25 }}
            title={`${d.label}: ${format(d.value)}`}
          />
          <span className="text-[9px] sm:text-[10px] leading-tight text-center text-slate-500">
            {d.label.split(' ')[0]}<br />{d.label.split(' ')[1]}
          </span>
        </div>
      ))}
    </div>
  );
}

export default function GlobalCoreAdminPage() {
  const router = useRouter();
  const { lang, formatMoney } = useLanguage();
  const t = translations[lang] || translations.es;
  const { loaded, session, logout } = useVeltrixAuth();
  const isSuper = loaded && session?.role === 'superadmin'; // los datos de la plataforma se piden solo con la sesión del superadmin
  const [m, setM] = useState<Metrics | null>(null);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const [filter, setFilter] = useState<ClientFilter>('all');
  const [tab, setTab] = useState<AdminTab>('menu');
  // Correo desde el dominio de Veltrix (no desde el correo personal del teléfono)
  const [mail, setMail] = useState<MailDraft | null>(null);
  // Veltrix IA: cupo mensual por organización
  const [ai, setAi] = useState<{ org_id: string; name: string; quota: number; used: number; tokens_in: number; tokens_out: number }[]>([]);
  const [aiEdit, setAiEdit] = useState<Record<string, string>>({});
  const loadAi = useCallback(async () => { try { setAi(await rpc('ai_admin_overview') ?? []); } catch { /* */ } }, []);
  useLoadOnOpen(loadAi, isSuper);
  const saveQuota = async (org: string) => {
    const n = parseInt(aiEdit[org] ?? '', 10);
    if (Number.isNaN(n) || n < 0) return;
    try { await rpc('ai_set_quota', { p_org: org, p_quota: n }); setAiEdit((e) => { const c = { ...e }; delete c[org]; return c; }); await loadAi(); } catch { /* */ }
  };
  // Plan Piloto / Fundador
  type Pilot = { org_id: string; name: string; plan: string; price_usd: number; price_now: number; is_pilot: boolean;
    pilot_ends: string | null; founder_discount_pct: number; founder_until: string | null; referral_credit_pct?: number; next_billing_date: string | null;
    status: string; last_payment: string | null };
  const [pilots, setPilots] = useState<Pilot[]>([]);
  const [pForm, setPForm] = useState<{ org: string; a: string; b: string; c: string } | null>(null);
  const [payOrg, setPayOrg] = useState<string | null>(null);
  const [pMsg, setPMsg] = useState('');
  const loadPilots = useCallback(async () => { try { setPilots(await rpc<Pilot[]>('admin_pilots') ?? []); } catch { /* */ } }, []);
  useLoadOnOpen(loadPilots, isSuper);
  const savePilot = async () => {
    if (!pForm) return;
    setPMsg('');
    try {
      const t = await loadPayTarget(pForm.org);
      if (!window.confirm(`¿Activar piloto de ${pForm.a} días en ${targetLine(t)}?`)) return;
      await rpc('admin_set_pilot', { p_org: pForm.org, p_days: parseInt(pForm.a, 10), p_discount_pct: parseInt(pForm.b || '0', 10), p_founder_months: parseInt(pForm.c || '0', 10) });
      setPMsg('✅ Piloto activado.');
      setPForm(null);
      await Promise.all([loadPilots(), refresh()]);
    } catch (e) {
      const m = e instanceof Error ? e.message : '';
      setPMsg(m.includes('INVALID') ? '⚠️ Verifique los valores: días 1–180, descuento 0–90 %, meses 0–24.' : '⚠️ No se pudo guardar.');
    }
  };
  const clearPilot = async (org: string) => {
    if (!window.confirm('¿Quitar el descuento de fundador a esta empresa? Pagará el precio normal.')) return;
    try { await rpc('admin_clear_pilot', { p_org: org }); await loadPilots(); } catch { /* */ }
  };
  // Planes y precios (editables por el superadmin)
  type AdminPlan = { code: string; name: string; price_usd: number; price_global_usd: number; max_companies: number; max_branches: number;
    max_users: number; max_storage_mb: number; max_store_products: number; chat_retention_days: number; orgs: number };
  const [plans, setPlans] = useState<AdminPlan[]>([]);
  const [planEdit, setPlanEdit] = useState<Record<string, Record<string, string>>>({});
  const [planMsg, setPlanMsg] = useState('');
  const loadPlans = useCallback(async () => { try { setPlans(await rpc<AdminPlan[]>('admin_plans') ?? []); } catch { /* */ } }, []);
  useLoadOnOpen(loadPlans, isSuper);
  const PLAN_FIELDS: [keyof AdminPlan, string][] = [
    ['price_usd', 'Precio Latam (USD)'], ['price_global_usd', 'Precio resto del mundo (USD)'], ['max_companies', 'Empresas'],
    ['max_branches', 'Sucursales'], ['max_users', 'Usuarios'], ['max_storage_mb', 'Almacenamiento (MB)'],
    ['max_store_products', 'Productos en tienda'], ['chat_retention_days', 'Días de chat'],
  ];
  const planVal = (p: AdminPlan, k: keyof AdminPlan) => planEdit[p.code]?.[k as string] ?? String(p[k]);
  const savePlan = async (p: AdminPlan) => {
    const v = (k: keyof AdminPlan) => Number(planVal(p, k).replace(',', '.'));
    setPlanMsg('');
    try {
      await rpc('admin_save_plan', {
        p_code: p.code, p_name: planVal(p, 'name'), p_price_usd: v('price_usd'), p_price_global_usd: v('price_global_usd'),
        p_max_companies: v('max_companies'), p_max_branches: v('max_branches'), p_max_users: v('max_users'),
        p_max_storage_mb: v('max_storage_mb'), p_max_store_products: v('max_store_products'), p_chat_retention_days: v('chat_retention_days'),
      });
      setPlanEdit((e) => { const c = { ...e }; delete c[p.code]; return c; });
      setPlanMsg(`✅ Plan ${planVal(p, 'name')} guardado. La portada y "Mi plan" ya muestran los nuevos valores.`);
      await loadPlans();
    } catch (e) {
      const m = e instanceof Error ? e.message : '';
      setPlanMsg(m.includes('INVALID') ? '⚠️ Verifique los valores: precios desde 0 y límites desde 1.' : '⚠️ No se pudo guardar el plan.');
    }
  };
  // Plan de cobranza en calle (precios en bolivianos, propios de este rubro)
  type StreetCfg = { base_bs: number; collector_bs: number; base_usd: number; collector_usd: number; collectors_per_supervisor: number; manager_after_collectors: number; manager_free: boolean };
  const [street, setStreet] = useState<StreetCfg | null>(null);
  const [stEdit, setStEdit] = useState<Record<string, string>>({});
  const loadStreet = useCallback(async () => { try { setStreet(await rpc<StreetCfg>('public_street_plan')); } catch { /* */ } }, []);
  useLoadOnOpen(loadStreet, isSuper);
  const stVal = (k: keyof StreetCfg) => stEdit[k] ?? String(street?.[k] ?? '');
  const saveStreet = async () => {
    const n = (k: keyof StreetCfg) => Number(stVal(k).replace(',', '.'));
    setPlanMsg('');
    try {
      await rpc('admin_save_street_plan', { p_base_bs: n('base_bs'), p_collector_bs: n('collector_bs'), p_base_usd: n('base_usd'), p_collector_usd: n('collector_usd'), p_collectors_per_supervisor: n('collectors_per_supervisor'), p_manager_after_collectors: n('manager_after_collectors'), p_manager_free: stEdit.manager_free !== undefined ? stEdit.manager_free === 'true' : street?.manager_free ?? true });
      setStEdit({}); setPlanMsg('✅ Plan de cobranza en calle guardado.'); await loadStreet();
    } catch (e) {
      setPlanMsg((e instanceof Error ? e.message : '').includes('STREET_INVALID') ? '⚠️ Verifique los valores: precios desde 0, supervisor cada 1 a 100 cobradores.' : '⚠️ No se pudo guardar el plan.');
    }
  };

  // Extras pagados (usuarios, sucursales, almacenamiento)
  type AdminAddon = { code: string; price_usd: number; price_global_usd: number; max_units: number; unit_mb: number };
  const [addons, setAddons] = useState<AdminAddon[]>([]);
  const [adEdit, setAdEdit] = useState<Record<string, Record<string, string>>>({});
  const loadAddons = useCallback(async () => { try { setAddons(await rpc<AdminAddon[]>('admin_addons') ?? []); } catch { /* */ } }, []);
  useLoadOnOpen(loadAddons, isSuper);
  const ADDON_NAME: Record<string, string> = { user: '👤 Usuario adicional', branch: '🏪 Sucursal adicional', storage: '💾 Almacenamiento adicional' };
  const adVal = (a: AdminAddon, k: keyof AdminAddon) => adEdit[a.code]?.[k as string] ?? String(a[k]);
  const saveAddon = async (a: AdminAddon) => {
    const v = (k: keyof AdminAddon) => Number(adVal(a, k).replace(',', '.'));
    setPlanMsg('');
    try {
      await rpc('admin_save_addon', { p_code: a.code, p_price_usd: v('price_usd'), p_price_global_usd: v('price_global_usd'), p_max_units: v('max_units') });
      setAdEdit((e) => { const c = { ...e }; delete c[a.code]; return c; });
      setPlanMsg(`✅ ${ADDON_NAME[a.code] ?? a.code} guardado. Actualice también el precio en Paddle.`);
      await loadAddons();
    } catch (e) {
      const m = e instanceof Error ? e.message : '';
      setPlanMsg(m.includes('INVALID') ? '⚠️ Verifique los valores: precios desde 0 y máximo entre 0 y 500.' : '⚠️ No se pudo guardar el complemento.');
    }
  };
  // Borrar empresas de prueba: pasos y clave de borrado en purge-org.tsx
  const [purgeDone, setPurgeDone] = useState('');
  const [mailMsg, setMailMsg] = useState('');
  const [sending, setSending] = useState(false);
  const sendMail = async () => {
    if (!mail) return;
    setSending(true);
    setMailMsg('');
    try {
      const { data: s } = await supabase.auth.getSession();
      const res = await fetch('/api/email', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${s.session?.access_token ?? ''}` },
        body: JSON.stringify({ to: mail.to, subject: mail.subject, text: mail.text }),
      });
      const j = await res.json().catch(() => ({}));
      if (res.ok) {
        // Recordatorio desde la ficha de una cuenta: queda en su historial
        if (mail.org_id) await rpc('admin_log_reminder', { p_org: mail.org_id, p_subject: mail.subject }).catch(() => undefined);
        setMail(null); setMailMsg('✅ Correo enviado desde Veltrix.');
      }
      else setMailMsg(j.error === 'EMAIL_NOT_CONFIGURED'
        ? '⚠️ Falta configurar el correo de Veltrix (Resend).'
        : '⚠️ No se pudo enviar el correo. Intente nuevamente.');
    } catch {
      setMailMsg('⚠️ Sin conexión.');
    } finally {
      setSending(false);
    }
  };

  useEffect(() => {
    if (loaded && (!session || session.role !== 'superadmin')) router.replace('/');
  }, [loaded, session, router]);

  const refresh = useCallback(async () => {
    setBusy(true);
    setError('');
    try {
      setM(await rpc<Metrics>('platform_metrics'));
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudieron cargar las métricas');
    } finally {
      setBusy(false);
    }
  }, []);

  useLoadOnOpen(refresh, isSuper);

  if (!loaded || !session || session.role !== 'superadmin') {
    return <div className="grid min-h-dvh place-items-center bg-slate-50 dark:bg-slate-950"><Spinner /></div>;
  }

  const f = m?.funnel ?? { total: 0, trial: 0, pilot: 0, paid: 0, debt: 0, expired: 0, demo: 0 };
  const conv = m?.conversion ?? { trials_finished: 0, converted: 0 };
  const convPct = conv.trials_finished > 0 ? Math.round((conv.converted / conv.trials_finished) * 100) : null;
  const growth = m?.growth ?? [];

  const mb = m?.month_billing ?? { collected_usd: 0, payments: 0, pending_usd: 0, pending_count: 0 };
  const expected = Number(mb.collected_usd) + Number(mb.pending_usd);
  const collectedPct = expected > 0 ? Math.round((Number(mb.collected_usd) / expected) * 100) : null;
  const rec = m?.receivables ?? { total_usd: 0, buckets: [], accounts: [] };
  const moves = m?.mrr_movements ?? [];
  const net = (x: MrrMovement) => Number(x.new_usd) + Number(x.reactivation_usd) + Number(x.expansion_usd) - Number(x.contraction_usd) - Number(x.churn_usd);
  const openClients = (k: ClientFilter) => { setFilter(k); setTab('clients'); };

  // Etapas con los mismos grupos que la lista de Clientes
  const cards: { key: ClientFilter; label: string; value: number; on: string; text: string }[] = [
    { key: 'all',     label: 'Organizaciones',     value: f.total + f.demo, on: 'bg-blue-950/40 border-blue-500',       text: 'text-blue-900 dark:text-white' },
    { key: 'trial',   label: '🧪 En prueba',        value: f.trial,          on: 'bg-sky-950/40 border-sky-500',         text: 'text-sky-300' },
    { key: 'pilot',   label: '🤝 Piloto',           value: f.pilot,          on: 'bg-sky-950/40 border-sky-500',         text: 'text-sky-300' },
    { key: 'paid',    label: '🟢 Pagando',          value: f.paid,           on: 'bg-emerald-950/40 border-emerald-500', text: 'text-emerald-300' },
    { key: 'debt',    label: '🔴 Atrasados',        value: f.debt,           on: 'bg-red-950/40 border-red-500',         text: 'text-red-300' },
    { key: 'expired', label: '⌛ Prueba vencida',    value: f.expired,        on: 'bg-amber-950/40 border-amber-500',     text: 'text-amber-300' },
    { key: 'demo',    label: '🎭 Demo',             value: f.demo,           on: 'bg-slate-800/60 border-slate-500',     text: 'text-slate-300' },
  ];


  const funnelEl = (onPick: (k: ClientFilter) => void) => (
    <div className="grid grid-cols-2 gap-3 md:grid-cols-4 xl:grid-cols-7">
      {cards.map((c) => (
        <button key={c.key} onClick={() => onPick(c.key)}
          className={`cursor-pointer rounded-xl border p-4 text-left transition ${filter === c.key && tab === 'clients' ? c.on : 'border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900/50 hover:border-slate-400 dark:hover:border-slate-600'}`}>
          <p className="text-xs font-semibold text-slate-400">{c.label}</p>
          <p className={`mt-1 text-2xl font-extrabold ${c.text}`}>{c.value}</p>
        </button>
      ))}
    </div>
  );
  const TABS: { id: AdminTab; icon: string; label: string; d: string; n?: number }[] = [
    { id: 'home', icon: '📊', label: 'Resumen', d: 'Ingreso mensual, cobros del mes, cartera vencida, conversión y bajas' },
    { id: 'clients', icon: '🏢', label: 'Clientes', d: 'Organizaciones, empresas, sucursales, módulos y estado', n: f.total + f.demo },
    { id: 'billing', icon: '💵', label: 'Cobros', d: 'Suscripciones, pagos y vencimientos' },
    { id: 'plans', icon: '🏷️', label: 'Planes', d: 'Precios, límites y funciones de cada plan' },
    { id: 'notices', icon: '📣', label: 'Avisos', d: 'Mensajes visibles para los clientes en su aplicación' },
    { id: 'usage', icon: '📦', label: 'Recursos', d: 'Almacenamiento y consumo por cliente' },
    { id: 'activity', icon: '🧾', label: 'Actividad', d: 'Registro de acciones realizadas en la plataforma' },
    { id: 'knowledge', icon: '🧠', label: 'Conocimiento IA', d: 'Biblioteca verificada que usa Veltrix IA' },
    { id: 'tests', icon: '🧪', label: 'Zona de pruebas', d: 'Negocios de demostración por rubro y rol' },
    { id: 'tools', icon: '🛠️', label: 'Plataforma', d: 'Idioma, país, limpieza y mantenimiento' },
  ];

  return (
    <main className="min-h-dvh bg-slate-50 dark:bg-slate-950 text-blue-900 dark:text-white px-4 pt-[calc(1rem+env(safe-area-inset-top))] pb-[calc(1.5rem+env(safe-area-inset-bottom))] md:p-8">
      <div className="w-full max-w-[1600px] mx-auto space-y-6 min-w-0">
        <NetBanner />
        <header className="flex flex-wrap items-center justify-between gap-3 border-b border-slate-200 dark:border-slate-800 pb-4">
          <div className="min-w-0">
            <BrandMark size={28} className="mb-2 !text-blue-900 dark:!text-white" />
            <span className="block w-fit rounded-full border border-purple-500/20 bg-purple-500/10 px-3 py-1 text-[10px] font-semibold uppercase tracking-wider text-purple-400">
              🛡️ Superadmin
            </span>
            <h1 className="mt-2 text-xl font-bold sm:text-2xl">
              {t.globalConsole} <span className="text-blue-500">Veltrix Enterprise</span>
            </h1>
          </div>
          <div className="flex flex-wrap items-center gap-2">
            <div className="rounded-xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900 px-3 py-1.5">
              <p className="text-[10px] text-slate-400">Ingreso mensual (MRR)</p>
              <p className="text-sm font-bold text-emerald-400">{formatMoney(m?.mrr_usd ?? 0)}</p>
            </div>
            <button onClick={refresh} disabled={busy} aria-label="Actualizar"
              className="cursor-pointer rounded-lg border border-slate-300 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-2.5 text-xs font-semibold hover:bg-slate-100 dark:hover:bg-slate-800 disabled:opacity-50">
              {busy ? '…' : <IconRefresh className={EN_LINEA} />}
            </button>
            <ThemeToggle />
            <PlatformBell />
            <button onClick={logout}
              className="cursor-pointer rounded-lg border border-red-500/20 bg-red-500/10 px-3 py-2.5 text-xs font-semibold text-red-400 hover:bg-red-500/20">
              Salir
            </button>
          </div>
        </header>

        {error && (
          <div className="bg-red-500/10 border border-red-500/30 text-red-400 p-3 rounded-xl text-xs font-semibold">
            ⚠️ {error}
          </div>
        )}

        <div className="space-y-5">
        {tab === 'menu' ? (
          <nav className="grid grid-cols-2 gap-3 desk:grid-cols-3 xl:grid-cols-4" aria-label="Secciones">
            {TABS.map((x) => (
              <button key={x.id} type="button" onClick={() => setTab(x.id)}
                className="flex min-h-32 cursor-pointer flex-col items-start gap-1.5 rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900/60 p-4 text-start transition hover:border-blue-500 hover:bg-slate-900">
                <span className="flex w-full items-center justify-between"><span className="text-3xl" aria-hidden>{x.icon}</span>{x.n !== undefined && <span className="rounded-full bg-slate-100 dark:bg-slate-800 px-2 py-0.5 text-xs font-bold text-blue-900 dark:text-slate-200">{x.n}</span>}</span>
                <span className="text-base font-bold">{x.label}</span>
                <span className="text-xs leading-snug text-slate-400">{x.d}</span>
              </button>
            ))}
            <a href="/dashboard/admin/soporte" className="flex min-h-32 cursor-pointer flex-col items-start gap-1.5 rounded-2xl border border-sky-500/30 bg-sky-500/10 p-4 text-start transition hover:bg-sky-500/20">
              <span className="text-3xl" aria-hidden>🎧</span>
              <span className="text-base font-bold text-sky-200">Soporte</span>
              <span className="text-xs leading-snug text-sky-300/80">Tickets, consultas y equipo de atención</span>
            </a>
          </nav>
        ) : (
          <div className="flex items-center gap-3">
            <button type="button" onClick={() => setTab('menu')} className="cursor-pointer rounded-xl border border-slate-300 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-2 text-sm font-bold hover:bg-slate-100 dark:hover:bg-slate-800">← Menú</button>
            <h2 className="text-base font-bold">{TABS.find((x) => x.id === tab)?.icon} {TABS.find((x) => x.id === tab)?.label}</h2>
          </div>
        )}
        <div className="min-w-0 space-y-6">

        {tab === 'home' && (
        <>
        {funnelEl(openClients)}

        {/* INGRESO, CONVERSIÓN Y BAJAS */}
        <div className="grid grid-cols-1 gap-3 md:grid-cols-3 xl:grid-cols-5">
          <div className="p-4 rounded-xl border bg-white dark:bg-slate-900/50 border-slate-200 dark:border-slate-800">
            <p className="text-xs text-slate-400 font-semibold">Ingreso mensual (MRR)</p>
            <p className="text-2xl font-extrabold mt-1 text-emerald-400">{formatMoney(m?.mrr_usd ?? 0)}</p>
            <p className="text-[11px] text-slate-500 mt-1">{m?.paying_accounts ?? 0} cuentas con suscripción pagada</p>
          </div>
          <div className="p-4 rounded-xl border bg-white dark:bg-slate-900/50 border-slate-200 dark:border-slate-800">
            <p className="text-xs text-slate-400 font-semibold">Ingreso promedio por cuenta (ARPU)</p>
            <p className="text-2xl font-extrabold mt-1 text-blue-900 dark:text-white">{m?.arpu_usd == null ? '—' : formatMoney(m.arpu_usd)}</p>
            <p className="text-[11px] text-slate-500 mt-1">MRR dividido entre las cuentas que pagan</p>
          </div>
          <div className="p-4 rounded-xl border bg-white dark:bg-slate-900/50 border-slate-200 dark:border-slate-800">
            <p className="text-xs text-slate-400 font-semibold">Conversión de prueba a pago</p>
            <p className="text-2xl font-extrabold mt-1 text-blue-900 dark:text-white">{convPct === null ? '—' : `${convPct}%`}</p>
            <p className="text-[11px] text-slate-500 mt-1">
              {conv.converted} de {conv.trials_finished} pruebas terminadas pagaron
            </p>
          </div>
          <div className="p-4 rounded-xl border bg-white dark:bg-slate-900/50 border-slate-200 dark:border-slate-800">
            <p className="text-xs text-slate-400 font-semibold">Bajas últimos 30 días</p>
            <p className="text-2xl font-extrabold mt-1 text-red-300">{m?.churn_30d ?? 0}</p>
            <p className="text-[11px] text-slate-500 mt-1">
              Clientes que pagaban y pasaron a solo lectura
              {(m?.churn_30d ?? 0) > 0 && ` · ${formatMoney(m?.churn_30d_usd ?? 0)} al mes`}
              {m?.churn_rate_30d != null && ` · ${m.churn_rate_30d}%`}
            </p>
          </div>
          <div className="p-4 rounded-xl border bg-white dark:bg-slate-900/50 border-slate-200 dark:border-slate-800">
            <p className="text-xs text-slate-400 font-semibold">Pruebas activas</p>
            <p className="text-2xl font-extrabold mt-1 text-sky-300">{f.trial}</p>
            <p className="text-[11px] text-slate-500 mt-1">7 días gratis desde que se registran · {m?.expired_trials_30d ?? 0} vencieron sin pagar en 30 días</p>
          </div>
        </div>

        {/* COBROS DEL MES Y CARTERA VENCIDA */}
        <div className="grid grid-cols-1 desk:grid-cols-2 gap-4">
          <section className="bg-white dark:bg-slate-900/60 border border-slate-200 dark:border-slate-800 rounded-2xl p-5 space-y-3">
            <div>
              <h2 className="text-sm font-bold">💵 Cobrado este mes</h2>
              <p className="text-[11px] text-slate-500">Pagos registrados contra lo que vence en el mes</p>
            </div>
            <div className="flex flex-wrap items-end gap-x-6 gap-y-1">
              <p className="text-2xl font-extrabold text-emerald-400">{formatMoney(mb.collected_usd)}</p>
              <p className="text-xs text-slate-400">de {formatMoney(expected)} esperado{collectedPct !== null && ` · ${collectedPct}%`}</p>
            </div>
            <div className="h-2 w-full overflow-hidden rounded-full bg-slate-200 dark:bg-slate-800">
              <div className="h-full rounded-full bg-emerald-500" style={{ width: `${collectedPct ?? 0}%` }} />
            </div>
            <div className="grid grid-cols-2 gap-3 text-xs">
              <div className="rounded-xl border border-slate-200 dark:border-slate-800 p-3">
                <p className="text-slate-400">Pagos recibidos</p>
                <p className="mt-0.5 text-base font-bold">{mb.payments}</p>
              </div>
              <div className="rounded-xl border border-slate-200 dark:border-slate-800 p-3">
                <p className="text-slate-400">Por cobrar en el mes</p>
                <p className="mt-0.5 text-base font-bold text-amber-300">{formatMoney(mb.pending_usd)} · {mb.pending_count} cuentas</p>
              </div>
            </div>
          </section>
          <section className="bg-white dark:bg-slate-900/60 border border-slate-200 dark:border-slate-800 rounded-2xl p-5 space-y-3">
            <div className="flex items-start justify-between gap-2">
              <div>
                <h2 className="text-sm font-bold">🔴 Cartera vencida</h2>
                <p className="text-[11px] text-slate-500">Deuda de clientes atrasados, por días de atraso</p>
              </div>
              <p className="text-lg font-extrabold text-red-300">{formatMoney(rec.total_usd)}</p>
            </div>
            <div className="grid grid-cols-3 gap-2 text-xs">
              {rec.buckets.map((b) => (
                <div key={b.label} className="rounded-xl border border-slate-200 dark:border-slate-800 p-3">
                  <p className="text-slate-400">{b.label} días</p>
                  <p className="mt-0.5 text-base font-bold">{formatMoney(b.usd)}</p>
                  <p className="text-slate-500">{b.count} cuenta{b.count === 1 ? '' : 's'}</p>
                </div>
              ))}
            </div>
            {rec.accounts.length === 0 ? (
              <p className="text-xs text-slate-500">No hay clientes atrasados.</p>
            ) : (
              <div className="space-y-1.5">
                {rec.accounts.slice(0, 5).map((x) => (
                  <div key={x.org_id} className="flex items-center justify-between gap-2 rounded-lg border border-slate-200 dark:border-slate-800 px-3 py-2 text-xs">
                    <span className="min-w-0 truncate font-bold">{x.name}</span>
                    <span className="shrink-0 text-slate-400">{x.days} días · <span className="font-bold text-red-300">{formatMoney(x.debt_usd)}</span></span>
                  </div>
                ))}
                <button type="button" onClick={() => openClients('debt')} className="cursor-pointer text-xs font-bold text-blue-400 hover:underline">
                  Ver todos los atrasados
                </button>
              </div>
            )}
          </section>
        </div>

        {/* MOVIMIENTOS DEL MRR */}
        <section className="bg-white dark:bg-slate-900/60 border border-slate-200 dark:border-slate-800 rounded-2xl p-5 space-y-3">
          <div>
            <h2 className="text-sm font-bold">📊 Movimientos del ingreso mensual</h2>
            <p className="text-[11px] text-slate-500">Cuánto MRR entra y sale cada mes. Últimos 6 meses.</p>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full min-w-[560px] text-xs">
              <thead>
                <tr className="text-left text-slate-400">
                  <th className="py-1.5 pr-3 font-semibold">Mes</th>
                  <th className="py-1.5 pr-3 font-semibold text-right">Nuevos</th>
                  <th className="py-1.5 pr-3 font-semibold text-right">Reactivados</th>
                  <th className="py-1.5 pr-3 font-semibold text-right">Subieron (plan o rutas)</th>
                  <th className="py-1.5 pr-3 font-semibold text-right">Bajaron (plan o rutas)</th>
                  <th className="py-1.5 pr-3 font-semibold text-right">Bajas</th>
                  <th className="py-1.5 font-semibold text-right">Neto</th>
                </tr>
              </thead>
              <tbody>
                {moves.map((x) => (
                  <tr key={x.month} className="border-t border-slate-200 dark:border-slate-800">
                    <td className="py-1.5 pr-3 font-semibold">{monthLabel(x.month)}</td>
                    <td className="py-1.5 pr-3 text-right text-emerald-400">{formatMoney(x.new_usd)}{x.new_count > 0 && ` (${x.new_count})`}</td>
                    <td className="py-1.5 pr-3 text-right text-emerald-400">{formatMoney(x.reactivation_usd)}</td>
                    <td className="py-1.5 pr-3 text-right text-emerald-400">{formatMoney(x.expansion_usd)}</td>
                    <td className="py-1.5 pr-3 text-right text-red-300">{formatMoney(x.contraction_usd)}</td>
                    <td className="py-1.5 pr-3 text-right text-red-300">{formatMoney(x.churn_usd)}{x.churn_count > 0 && ` (${x.churn_count})`}</td>
                    <td className={`py-1.5 text-right font-bold ${net(x) < 0 ? 'text-red-300' : 'text-blue-900 dark:text-white'}`}>{formatMoney(net(x))}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </section>

        {/* CRECIMIENTO */}
        <div className="grid grid-cols-1 desk:grid-cols-2 gap-4">
          <section className="bg-white dark:bg-slate-900/60 border border-slate-200 dark:border-slate-800 rounded-2xl p-5">
            <h2 className="text-sm font-bold">📈 Empresas nuevas por mes</h2>
            <p className="text-[11px] text-slate-500">Últimos 12 meses</p>
            <BarChart
              data={growth.map((g) => ({ label: monthLabel(g.month), value: g.new_orgs }))}
              color="bg-blue-500"
              format={(n) => String(n)}
            />
          </section>
          <section className="bg-white dark:bg-slate-900/60 border border-slate-200 dark:border-slate-800 rounded-2xl p-5">
            <h2 className="text-sm font-bold">💰 Ingresos cobrados por mes</h2>
            <p className="text-[11px] text-slate-500">Pagos de suscripción confirmados</p>
            <BarChart
              data={growth.map((g) => ({ label: monthLabel(g.month), value: Number(g.revenue_usd) }))}
              color="bg-emerald-500"
              format={(n) => formatMoney(n)}
            />
          </section>
        </div>


        {/* PRUEBAS POR VENCER */}
        <section className="bg-white dark:bg-slate-900/60 border border-sky-900/50 rounded-2xl p-5 space-y-3">
          <div>
            <h2 className="text-sm font-bold">⏰ Pruebas por vencer</h2>
            <p className="text-[11px] text-slate-500">Contáctelos antes de que finalice el período de prueba para su conversión a clientes.</p>
          </div>
          {(m?.trials_expiring ?? []).length === 0 ? (
            <p className="text-xs text-slate-500">No hay empresas en prueba por ahora.</p>
          ) : (
            <div className="space-y-2">
              {m!.trials_expiring.map((x) => (
                <div key={x.org_id} className="flex flex-wrap items-center justify-between gap-2 bg-slate-950/70 border border-slate-200 dark:border-slate-800 rounded-xl px-4 py-3 text-xs">
                  <div>
                    <p className="font-bold text-sm">{x.name}</p>
                    <p className="text-slate-400">{x.email} · Plan {x.plan}</p>
                  </div>
                  <div className="flex items-center gap-3">
                    <span className={`px-2.5 py-1 rounded-full font-bold border ${
                      x.days_left <= 3 ? 'bg-red-500/10 text-red-300 border-red-500/30' : 'bg-sky-500/10 text-sky-300 border-sky-500/30'
                    }`}>
                      {x.days_left === 0 ? 'Vence hoy' : `${x.days_left} día${x.days_left === 1 ? '' : 's'}`}
                    </span>
                    <button
                      type="button"
                      onClick={() => setMail({
                        to: x.email, name: x.name,
                        subject: 'Su período de prueba de Veltrix',
                        text: `Estimado equipo de ${x.name}:\n\nLe escribimos porque a su período de prueba de Veltrix le ${x.days_left === 1 ? 'queda 1 día' : `quedan ${x.days_left} días`}. ¿Cómo ha sido su experiencia? Si tiene consultas o requiere asistencia para configurar su negocio, responda a este correo y le atenderemos.\n\nAtentamente,\nEquipo Veltrix`,
                      })}
                      className="bg-blue-600/20 hover:bg-blue-600/30 text-blue-300 border border-blue-500/30 font-bold px-3 py-1.5 rounded-lg cursor-pointer"
                    >
                      ✉️ Escribir
                    </button>
                  </div>
                </div>
              ))}
            </div>
          )}
        </section>
        </>
        )}
        {tab === 'plans' && (
        <>
        {/* VELTRIX IA */}
        <section className="bg-white dark:bg-slate-900/60 border border-violet-900/50 rounded-2xl p-5 space-y-3">
          <div>
            <h2 className="text-sm font-bold">✨ Veltrix IA (complemento pagado)</h2>
            <p className="text-[11px] text-slate-500">Cupo mensual de preguntas por empresa. 0 = apagada. El consumo se reinicia cada mes.</p>
          </div>
          <div className="space-y-2">
            {ai.map((o) => (
              <div key={o.org_id} className="flex flex-wrap items-center gap-3 bg-slate-950/70 border border-slate-200 dark:border-slate-800 rounded-xl px-4 py-3 text-xs">
                <div className="min-w-0 flex-1">
                  <p className="font-bold text-sm truncate">{o.name}</p>
                  <p className="text-slate-400">Usadas {o.used} de {o.quota} · tokens {o.tokens_in.toLocaleString()} entrada / {o.tokens_out.toLocaleString()} salida</p>
                </div>
                <input inputMode="numeric" value={aiEdit[o.org_id] ?? String(o.quota)} onChange={(e) => setAiEdit({ ...aiEdit, [o.org_id]: e.target.value.replace(/\D/g, '') })}
                  className="w-20 rounded-lg border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-2 py-1.5 text-sm" />
                <button type="button" onClick={() => saveQuota(o.org_id)} className="bg-violet-600/20 hover:bg-violet-600/30 text-violet-200 border border-violet-500/30 font-bold px-3 py-1.5 rounded-lg cursor-pointer">Guardar cuota</button>
              </div>
            ))}
          </div>
        </section>

        {/* PLANES Y PRECIOS */}
        <section className="bg-white dark:bg-slate-900/70 border border-slate-200 dark:border-slate-800 rounded-2xl p-4 sm:p-5 space-y-3">
          <div>
            <h2 className="text-sm font-bold">💲 Planes y precios</h2>
            <p className="text-[11px] text-slate-500">Modifique precios y límites en cualquier momento. Se aplican de inmediato en la portada, en &quot;Mi plan&quot; y en los límites de cada empresa. Si modifica un precio, actualícelo también en Paddle (Catálogo → Precios).</p>
          </div>
          {planMsg && <p className="text-xs font-semibold text-blue-900 dark:text-slate-200">{planMsg}</p>}
          <div className="grid gap-3 desk:grid-cols-3">
            {plans.map((p) => (
              <div key={p.code} className="bg-slate-950/70 border border-slate-200 dark:border-slate-800 rounded-xl p-4 space-y-2 text-xs">
                <div className="flex items-center justify-between gap-2">
                  <input value={planVal(p, 'name')} onChange={(e) => setPlanEdit({ ...planEdit, [p.code]: { ...planEdit[p.code], name: e.target.value } })}
                    className="min-w-0 flex-1 rounded-lg border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-2 py-1.5 text-sm font-bold" />
                  <span className="shrink-0 text-slate-400">{p.orgs} empresas</span>
                </div>
                <div className="grid grid-cols-2 gap-2">
                  {PLAN_FIELDS.map(([k, label]) => (
                    <label key={k} className="block">
                      <span className="block text-[11px] text-slate-400 mb-0.5">{label}</span>
                      <input inputMode="decimal" value={planVal(p, k)}
                        onChange={(e) => setPlanEdit({ ...planEdit, [p.code]: { ...planEdit[p.code], [k]: e.target.value } })}
                        className="w-full rounded-lg border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-2 py-1.5 text-sm" />
                    </label>
                  ))}
                </div>
                {planEdit[p.code] && (
                  <div className="flex gap-2 pt-1">
                    <button type="button" onClick={() => setPlanEdit((e) => { const c = { ...e }; delete c[p.code]; return c; })} className="flex-1 border border-slate-300 dark:border-slate-700 font-bold px-3 py-1.5 rounded-lg cursor-pointer">Cancelar</button>
                    <button type="button" onClick={() => savePlan(p)} className="flex-1 bg-blue-600 hover:bg-blue-500 text-white font-bold px-3 py-1.5 rounded-lg cursor-pointer">Guardar</button>
                  </div>
                )}
              </div>
            ))}
          </div>
          {street && (
            <div className="space-y-2 pt-2">
              <h3 className="text-xs font-bold text-slate-700 dark:text-slate-300">🛵 Plan exclusivo de cobranza en calle y microfinanzas (precio mensual: Bolivia en bolivianos fijos, resto del mundo en dólares más impuestos; se muestra al cliente al final del registro)</h3>
              <div className="bg-slate-950/70 border border-slate-200 dark:border-slate-800 rounded-xl p-4 space-y-3 text-xs">
                <div className="grid gap-2 sm:grid-cols-2 desk:grid-cols-3">
                  {([['base_bs', 'Bolivia: base (1 administrador + 1 cobrador), Bs'], ['collector_bs', 'Bolivia: cada cobrador adicional, Bs'], ['base_usd', 'Resto del mundo: base, USD'], ['collector_usd', 'Resto del mundo: cada cobrador adicional, USD'], ['collectors_per_supervisor', 'Un supervisor cada N cobradores'], ['manager_after_collectors', 'Gerente después del cobrador N']] as [keyof StreetCfg, string][]).map(([k, label]) => (
                    <label key={k} className="block">
                      <span className="block text-[11px] text-slate-400 mb-0.5">{label}</span>
                      <input inputMode="decimal" value={stVal(k)} onChange={(e) => setStEdit({ ...stEdit, [k]: e.target.value })}
                        className="w-full rounded-lg border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-2 py-1.5 text-sm" />
                    </label>
                  ))}
                </div>
                <label className="flex items-center gap-2">
                  <input type="checkbox" checked={stEdit.manager_free !== undefined ? stEdit.manager_free === 'true' : street.manager_free}
                    onChange={(e) => setStEdit({ ...stEdit, manager_free: String(e.target.checked) })} />
                  <span>Gerente sin costo</span>
                </label>
                {Object.keys(stEdit).length > 0 && (
                  <div className="flex gap-2">
                    <button type="button" onClick={() => setStEdit({})} className="flex-1 border border-slate-300 dark:border-slate-700 font-bold px-3 py-1.5 rounded-lg cursor-pointer">Cancelar</button>
                    <button type="button" onClick={saveStreet} className="flex-1 bg-blue-600 hover:bg-blue-500 text-white font-bold px-3 py-1.5 rounded-lg cursor-pointer">Guardar</button>
                  </div>
                )}
              </div>
            </div>
          )}
          {addons.length > 0 && (
            <div className="space-y-2 pt-2">
              <h3 className="text-xs font-bold text-slate-700 dark:text-slate-300">➕ Complementos que el administrador de cada empresa puede contratar sin cambiar de plan (precio mensual por unidad)</h3>
              <div className="grid gap-3 desk:grid-cols-3">
                {addons.map((a) => (
                  <div key={a.code} className="bg-slate-950/70 border border-slate-200 dark:border-slate-800 rounded-xl p-4 space-y-2 text-xs">
                    <p className="text-sm font-bold">{ADDON_NAME[a.code] ?? a.code}{a.code === 'storage' && <span className="text-slate-400 font-normal"> · {Math.round(a.unit_mb / 1024)} GB por unidad</span>}</p>
                    <div className="grid grid-cols-3 gap-2">
                      {([['price_usd', 'Latam (USD)'], ['price_global_usd', 'Mundo (USD)'], ['max_units', 'Máximo']] as [keyof AdminAddon, string][]).map(([k, label]) => (
                        <label key={k} className="block">
                          <span className="block text-[11px] text-slate-400 mb-0.5">{label}</span>
                          <input inputMode="decimal" value={adVal(a, k)}
                            onChange={(e) => setAdEdit({ ...adEdit, [a.code]: { ...adEdit[a.code], [k]: e.target.value } })}
                            className="w-full rounded-lg border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-2 py-1.5 text-sm" />
                        </label>
                      ))}
                    </div>
                    {adEdit[a.code] && (
                      <div className="flex gap-2 pt-1">
                        <button type="button" onClick={() => setAdEdit((e) => { const c = { ...e }; delete c[a.code]; return c; })} className="flex-1 border border-slate-300 dark:border-slate-700 font-bold px-3 py-1.5 rounded-lg cursor-pointer">Cancelar</button>
                        <button type="button" onClick={() => saveAddon(a)} className="flex-1 bg-blue-600 hover:bg-blue-500 text-white font-bold px-3 py-1.5 rounded-lg cursor-pointer">Guardar</button>
                      </div>
                    )}
                  </div>
                ))}
              </div>
            </div>
          )}
        </section>

        </>
        )}

        {tab === 'billing' && (
        <>
        {/* PAGOS POR TRANSFERENCIA O QR */}
        <TransferAdmin />
        <StreetRequests />

        {/* PILOTOS Y FUNDADORES */}
        <section className="bg-white dark:bg-slate-900/70 border border-slate-200 dark:border-slate-800 rounded-2xl p-4 sm:p-5 space-y-3">
          <div>
            <h2 className="text-sm font-bold">🤝 Pilotos y precio fundador</h2>
            <p className="text-[11px] text-slate-500">Días gratis con todo el plan. Al terminar paga con descuento de fundador durante los meses que elijas (no es de por vida) y luego el precio normal. Registra aquí los pagos por QR o transferencia.</p>
          </div>
          {pMsg && <p className="text-xs font-semibold text-blue-900 dark:text-slate-200">{pMsg}</p>}
          <div className="space-y-2">
            {pilots.map((o) => (
              <div key={o.org_id} className="bg-slate-950/70 border border-slate-200 dark:border-slate-800 rounded-xl px-4 py-3 text-xs space-y-2">
                <div className="flex flex-wrap items-center gap-3">
                  <div className="min-w-0 flex-1">
                    <p className="font-bold text-sm truncate">
                      {o.name} <span className="text-slate-500 font-normal">· {o.plan}</span>
                      {o.is_pilot && <span className="ms-2 text-[11px] px-2 py-0.5 rounded-full font-bold border bg-sky-500/10 text-sky-300 border-sky-500/30">Piloto</span>}
                    </p>
                    <p className="text-slate-400">
                      {o.is_pilot && o.pilot_ends ? `Gratis hasta ${fmtDate(o.pilot_ends)} · ` : ''}
                      {o.founder_until ? `Fundador −${o.founder_discount_pct}% hasta ${fmtDate(o.founder_until)} · ` : ''}
                      {Number(o.referral_credit_pct ?? 0) > 0 ? `🎁 Descuento por invitar −${o.referral_credit_pct}% en su próximo pago (con tarjeta se aplica solo en Paddle) · ` : ''}
                      Próximo cobro {fmtDate(o.next_billing_date)}
                      {o.last_payment ? ` · Último pago ${fmtDate(o.last_payment)}` : ''}
                    </p>
                  </div>
                  <div className="text-right">
                    <p className="font-bold text-emerald-400 text-sm">{formatMoney(Number(o.price_now))}/mes</p>
                    {Number(o.price_now) !== Number(o.price_usd) && <p className="text-slate-500 line-through">{formatMoney(Number(o.price_usd))}</p>}
                  </div>
                </div>
                <div className="flex flex-wrap gap-2">
                  <button type="button" onClick={() => { setPayOrg(null); setPForm({ org: o.org_id, a: '60', b: '50', c: '12' }); }} className="bg-sky-600/20 hover:bg-sky-600/30 text-sky-200 border border-sky-500/30 font-bold px-3 py-1.5 rounded-lg cursor-pointer">🧪 Activar piloto</button>
                  <button type="button" onClick={() => { setPForm(null); setPayOrg(o.org_id); }} className="bg-emerald-600/20 hover:bg-emerald-600/30 text-emerald-200 border border-emerald-500/30 font-bold px-3 py-1.5 rounded-lg cursor-pointer">💵 Registrar pago</button>
                  {o.founder_until && <button type="button" onClick={() => clearPilot(o.org_id)} className="border border-slate-300 dark:border-slate-700 text-slate-700 dark:text-slate-300 font-bold px-3 py-1.5 rounded-lg cursor-pointer">Retirar descuento</button>}
                </div>
                {pForm?.org === o.org_id && (
                  <div className="grid grid-cols-1 sm:grid-cols-4 gap-2 items-end border-t border-slate-200 dark:border-slate-800 pt-2">
                    {[['a', 'Días gratis'], ['b', 'Descuento fundador %'], ['c', 'Meses con descuento']].map(([k, label]) => (
                      <label key={k} className="block">
                        <span className="block text-[11px] text-slate-400 mb-1">{label}</span>
                        <input value={pForm[k as 'a' | 'b' | 'c']} inputMode="decimal"
                          onChange={(e) => setPForm({ ...pForm, [k]: e.target.value })}
                          className="w-full rounded-lg border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-2 py-1.5 text-sm" />
                      </label>
                    ))}
                    <div className="flex gap-2">
                      <button type="button" onClick={() => setPForm(null)} className="flex-1 border border-slate-300 dark:border-slate-700 font-bold px-3 py-1.5 rounded-lg cursor-pointer">Cancelar</button>
                      <button type="button" onClick={savePilot} className="flex-1 bg-blue-600 hover:bg-blue-500 text-white font-bold px-3 py-1.5 rounded-lg cursor-pointer">Guardar</button>
                    </div>
                  </div>
                )}
                {payOrg === o.org_id && (
                  <RegistrarPago orgId={o.org_id} onCancel={() => setPayOrg(null)}
                    onDone={(until) => { setPayOrg(null); setPMsg(`✅ Pago registrado. Pagado hasta ${fmtDate(until)}.`); loadPilots(); refresh(); }} />
                )}
              </div>
            ))}
          </div>
        </section>
        </>
        )}

        {tab === 'clients' && (
          <ClientesPanel key={filter} initialFilter={filter} onMail={setMail}
            onChanged={() => { refresh(); loadPlans(); loadAi(); loadPilots(); }} />
        )}


        {tab === 'notices' && <AvisosPanel orgs={(m?.organizations ?? []).map((o) => ({ org_id: o.org_id, name: o.name }))} />}
        {tab === 'usage' && <RecursosPanel />}
        {tab === 'activity' && <ActividadPanel />}
        {tab === 'knowledge' && <ConocimientoPanel />}
        {tab === 'tests' && <DemoPanel />}

        {tab === 'tools' && (
          <section className="space-y-3">
            <h2 className="text-sm font-bold">🛠️ Plataforma</h2>
            <div className="flex flex-wrap items-center gap-3 rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900/70 p-4"><span className="text-xs font-semibold text-slate-400">País, moneda e idioma del panel</span><LanguageDropdown /></div>
            <RegionalStatusBar />
            <div className="flex flex-wrap items-start gap-2"><AutoPurgePanel onDone={setPurgeDone} /><SweepFiles onDone={setPurgeDone} /></div>
            {purgeDone && <p className="rounded-lg border border-emerald-500/30 bg-emerald-500/10 p-2 text-xs font-semibold text-emerald-300">{purgeDone}</p>}
          </section>
        )}

        </div>
        </div>
      </div>
      {mailMsg && !mail && (
        <div className="fixed inset-x-0 bottom-[calc(1rem+env(safe-area-inset-bottom))] z-50 mx-auto w-fit max-w-[calc(100vw-1.5rem)] break-words text-center rounded-xl border border-slate-300 dark:border-slate-700 bg-white dark:bg-slate-900 px-4 py-3 text-sm font-semibold shadow-xl">{mailMsg}</div>
      )}
      {mail && (
        <div className="fixed inset-x-0 top-0 z-50 h-dvh">
          <div className="absolute inset-0 bg-black/60" onClick={() => setMail(null)} />
          <div className="absolute inset-x-0 bottom-0 mx-auto max-h-[90dvh] max-w-xl space-y-3 overflow-y-auto rounded-t-3xl bg-white dark:bg-slate-900 p-5 pb-[calc(1.25rem+env(safe-area-inset-bottom))] sm:bottom-auto sm:top-1/2 sm:-translate-y-1/2 sm:rounded-3xl">
            <div className="flex items-center justify-between">
              <h2 className="font-bold">✉️ Correo a {mail.name}</h2>
              <button type="button" onClick={() => setMail(null)} className="h-9 w-9 rounded-lg border border-slate-300 dark:border-slate-700 cursor-pointer"><IconClose /></button>
            </div>
            <p className="text-xs text-slate-400">Se envía desde el correo institucional de Veltrix (veltrixsystem.app), no desde un correo personal.</p>
            <p className="text-sm"><span className="text-slate-400">Para:</span> {mail.to}</p>
            <input value={mail.subject} onChange={(e) => setMail({ ...mail, subject: e.target.value })} className="w-full rounded-xl border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-3 py-2.5 text-sm" />
            <textarea rows={9} value={mail.text} onChange={(e) => setMail({ ...mail, text: e.target.value })} className="w-full rounded-xl border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-3 py-2.5 text-sm" />
            {mailMsg && <p className="text-sm font-semibold text-amber-300">{mailMsg}</p>}
            <button type="button" disabled={sending} onClick={sendMail} className="w-full rounded-xl bg-blue-600 py-3 font-bold cursor-pointer disabled:opacity-50">
              {sending ? 'Enviando…' : 'Enviar desde Veltrix'}
            </button>
          </div>
        </div>
      )}
    </main>
  );
}
