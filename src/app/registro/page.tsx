'use client';
import { useEffect, useMemo, useState } from 'react';
import { rpc, supabase } from '../../lib/supabase';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useVeltrixAuth, homeForRole } from '../auth-system';
import { useLanguage, COUNTRIES, CountryCode } from '../language-selector';
import { useT, countryName, SoloEspanol } from '../i18n';
import { usePlanMoney } from '../plan-money';
import {
  TEAM_SIZES, BRANCH_SIZES, suggestedRoles, recommendPlan, type TeamRole, type PublicPlan, catKey, modKey,
} from '../business-catalog';
import { SiteHeader, SiteFooter, ui, useCountryChange, PasswordInput } from '../site-header';
import type { DictKey } from '../i18n/es';
import { Sheet } from '../dashboard/_nucleo/interfaz/sheet';
import { LegalDoc } from '../legal/legal-page';
import { useQ, type QKey } from './quiz-text';
import { useDelNavegador, leerAlmacen } from '../../lib/hooks';
import { IconCheck, EN_LINEA } from '../icons';
import {
  GROUPS, ACTIVITIES, categoriesFor, groupsOf, canJoin, modulesFor, hasRestaurant, hasSales, kindFor, UNSURE_LIMIT,
  type Sells, type Tri, type Group, type Specifics,
  STREET, isStreet,
} from './quiz-logic';

const TERMS_VERSION = '2026-11';
const STEP_KEYS: QKey[] = ['step.sells', 'step.team', 'step.rubro', 'step.details', 'step.summary', 'step.account'];
const LAST = STEP_KEYS.length - 1;

/** Botón de opción: grande, claro, con marca de elegido. */
function Choice({ on, onClick, children, soft = false, tight = false }: { on: boolean; onClick: () => void; children: React.ReactNode; soft?: boolean; tight?: boolean }) {
  return (
    <button type="button" aria-pressed={on} onClick={onClick}
      className={`rounded-xl border px-3 py-3 text-left text-sm font-semibold cursor-pointer transition short:py-2 ${tight ? 'leading-tight short:px-2 short:py-1.5 short:text-xs tiny:py-1 ' : ''}${
        on ? 'border-blue-600 bg-blue-600 text-white' : soft ? 'border-dashed border-slate-300 text-slate-600 dark:border-slate-600 dark:text-slate-300' : 'border-slate-300 hover:border-slate-400 dark:border-slate-700'}`}>
      {on ? <><IconCheck className={EN_LINEA} /> </> : ''}{children}
    </button>
  );
}

function TriRow({ q, value, onChange, unsureLabel }: { q: string; value: Tri | null; onChange: (v: Tri) => void; unsureLabel: string }) {
  const qq = useQ();
  return (
    <div className="mt-5 first:mt-0 short:mt-2.5 tiny:mt-2">
      <h3 className="text-base font-bold short:text-sm short:leading-snug">{q}</h3>
      <div className="mt-2 grid grid-cols-3 gap-2 short:mt-1.5">
        <Choice tight on={value === 'yes'} onClick={() => onChange('yes')}>{qq('yes')}</Choice>
        <Choice tight on={value === 'no'} onClick={() => onChange('no')}>{qq('no')}</Choice>
        <Choice tight on={value === 'unsure'} soft onClick={() => onChange('unsure')}>{unsureLabel}</Choice>
      </div>
    </div>
  );
}

/** Formulario para quien no sabe qué necesita (o prefiere ayuda): lo atiende servicio al cliente. */
function HelpForm({ auto, answers, onBack }: { auto: boolean; answers: Record<string, unknown>; onBack: () => void }) {
  const qq = useQ();
  const [name, setName] = useState('');
  const [phone, setPhone] = useState('');
  const [email, setEmail] = useState('');
  const [place, setPlace] = useState('');
  const [note, setNote] = useState('');
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');
  const [done, setDone] = useState(false);

  const send = async () => {
    setErr('');
    if (name.trim().length < 3) return setErr(qq('help.e.name'));
    if (!/^[0-9+() .-]{6,25}$/.test(phone.trim())) return setErr(qq('help.e.phone'));
    if (!/^\S+@\S+\.\S+$/.test(email.trim())) return setErr(qq('help.e.email'));
    if (place.trim().length < 2) return setErr(qq('help.e.place'));
    setBusy(true);
    try {
      await rpc('public_submit_lead', { p_name: name.trim(), p_phone: phone.trim(), p_email: email.trim(), p_place: place.trim(), p_note: note.trim() || null, p_answers: answers });
      setDone(true);
    } catch (e) {
      const m = String((e as Error)?.message ?? e);
      setErr(m.includes('LEAD_LIMIT') ? qq('help.e.limit') : m.includes('LEAD_NAME') ? qq('help.e.name') : m.includes('LEAD_PHONE') ? qq('help.e.phone')
        : m.includes('LEAD_EMAIL') ? qq('help.e.email') : m.includes('LEAD_PLACE') ? qq('help.e.place') : qq('help.e.generic'));
    } finally { setBusy(false); }
  };

  if (done) {
    return (
      <div className="py-6 text-center">
        <p className="text-4xl">✅</p>
        <h2 className="mt-3 text-xl font-extrabold">{qq('help.ok.title')}</h2>
        <p className={`mx-auto mt-2 max-w-md text-sm ${ui.muted}`}>{qq('help.ok.body')}</p>
        <Link href="/" className={`${ui.btnPrimary} mt-5`}>{qq('help.ok.home')}</Link>
      </div>
    );
  }
  return (
    <>
      <h2 className="text-xl font-extrabold">🤝 {qq('help.title')}</h2>
      <p className={`mt-2 text-sm ${ui.muted}`}>{auto ? qq('help.body') : qq('help.bodyManual')}</p>
      <div className="mt-5 grid gap-4 sm:grid-cols-2">
        <div className="sm:col-span-2"><label className={ui.label}>{qq('help.name')}</label>
          <input className={ui.input} value={name} onChange={(e) => setName(e.target.value)} autoComplete="name" maxLength={120} /></div>
        <div><label className={ui.label}>{qq('help.phone')}</label>
          <input className={ui.input} type="tel" inputMode="tel" value={phone} onChange={(e) => setPhone(e.target.value)} autoComplete="tel" maxLength={25} placeholder="+591 7xxxxxxx" /></div>
        <div><label className={ui.label}>{qq('help.email')}</label>
          <input className={ui.input} type="email" value={email} onChange={(e) => setEmail(e.target.value)} autoComplete="email" maxLength={160} /></div>
        <div className="sm:col-span-2"><label className={ui.label}>{qq('help.place')}</label>
          <input className={ui.input} value={place} onChange={(e) => setPlace(e.target.value)} autoComplete="address-level2" maxLength={160} /></div>
        <div className="sm:col-span-2"><label className={ui.label}>{qq('help.note')}</label>
          <textarea className={ui.input} rows={3} value={note} onChange={(e) => setNote(e.target.value)} maxLength={1000} /></div>
      </div>
      {err && <div className="mt-4 rounded-xl border border-red-300 bg-red-50 p-3 text-xs font-semibold text-red-700 dark:border-red-500/30 dark:bg-red-500/10 dark:text-red-400">⚠️ {err}</div>}
      <div className="mt-6 flex items-center justify-between gap-3">
        <button type="button" onClick={onBack} className={ui.btnGhost}>{qq('help.back')}</button>
        <button type="button" onClick={send} disabled={busy} className={ui.btnPrimary}>{busy ? qq('help.sending') : qq('help.send')}</button>
      </div>
    </>
  );
}

// La web pública va siempre en español
export default function Page() {
  return <SoloEspanol><RegistroPage /></SoloEspanol>;
}

function RegistroPage() {
  const router = useRouter();
  const { loaded, session, registerCompany } = useVeltrixAuth();
  const [accepted, setAccepted] = useState(false);
  // Términos y privacidad se leen encima del formulario: al volver, todo lo llenado sigue ahí
  const [legal, setLegal] = useState<'terms' | 'privacy' | null>(null);
  const { country } = useLanguage();
  const { fmt: planMoney, isBo, street: streetMoney } = usePlanMoney();
  const { t, lang } = useT();
  const qq = useQ();
  const changeCountry = useCountryChange();

  const [step, setStep] = useState(0);
  // Cada paso se muestra en pantallas de una pregunta: todo cabe en el celular sin deslizar
  const [part, setPart] = useState(0);
  const [helpMode, setHelpMode] = useState<null | 'auto' | 'manual'>(null);

  // 1) Qué vende, cuántos negocios y sucursales
  const [sells, setSells] = useState<Sells | null>(null);
  const [bizCount, setBizCount] = useState<'1' | '2' | '3' | 'unsure' | null>(null);
  const [bizBranches, setBizBranches] = useState<(string | null)[]>([null]); // sucursales de cada negocio: b1..b4 | unsure
  // 2) Rubro de cada negocio
  const [bizCats, setBizCats] = useState<string[][]>([[]]);
  const [rubroUnsure, setRubroUnsure] = useState<boolean[]>([false]);
  const [guide, setGuide] = useState<(Group | 'ask' | null)[]>([null]);
  // 3) Equipo
  const [teamSize, setTeamSize] = useState<string | null>(null);   // s0..s6 | unsure
  const [bizRoles, setBizRoles] = useState<TeamRole[][]>([[]]); // cargos de cada negocio (según su rubro)
  // 4) Detalles
  const [tables, setTables] = useState<Tri | null>(null);
  const [delivery, setDelivery] = useState<Tri | null>(null);
  const [credit, setCredit] = useState<Tri | null>(null);
  const [invoice, setInvoice] = useState<string | null>(null);
  const [wantAi, setWantAi] = useState<boolean | null>(null);

  const [plans, setPlans] = useState<PublicPlan[]>([]);
  const [streetPlan, setStreetPlan] = useState<{ base_bs: number; collector_bs: number; base_usd: number; collector_usd: number; collectors_per_supervisor: number; manager_after_collectors: number; manager_free: boolean } | null>(null);
  useEffect(() => { rpc<typeof streetPlan>('public_street_plan').then((p) => setStreetPlan(p ?? null)).catch(() => {}); }, []);
  useEffect(() => { rpc<PublicPlan[]>('public_plans').then((p) => setPlans(p ?? [])).catch(() => {}); }, []);
  const [compName, setCompName] = useState('');
  const [taxId, setTaxId] = useState('');
  const [ownerName, setOwnerName] = useState('');
  const [phone, setPhone] = useState('');
  const [email, setEmail] = useState('');
  const [pass1, setPass1] = useState('');
  const [pass2, setPass2] = useState('');
  const [error, setErrorText] = useState('');
  // Qué tipo de aviso es: los del registro final llevan su salida (Iniciar sesión) o son informativos
  const [errorKind, setErrorKind] = useState<'correo_existe' | 'confirmar_correo' | 'error' | null>(null);
  const setError = (m: string) => { setErrorText(m); setErrorKind(null); };
  const [busy, setBusy] = useState(false);
  // Invitación de otro negocio (?ref=CODIGO): 7 días gratis, igual que todos
  // Con código en el enlace se valida ese; sin código, vale la invitación guardada de una visita anterior
  const refCode = useDelNavegador(() => {
    const code = new URLSearchParams(window.location.search).get('ref')?.trim().toUpperCase() ?? '';
    return /^[A-Z0-9]{6}$/.test(code) ? code : null;
  }, null);
  const refSaved = useDelNavegador(() => leerAlmacen('vx_ref') !== null, false);
  const [refValid, setReferred] = useState(false);
  const referred = refCode ? refValid : refSaved;
  useEffect(() => {
    if (!refCode) return;
    rpc<boolean>('referral_valid', { p_code: refCode }).then((ok) => {
      if (ok) { try { localStorage.setItem('vx_ref', refCode); } catch { /* sin almacenamiento */ } setReferred(true); }
    }).catch(() => {});
  }, [refCode]);

  const streetOnly = bizCats.some((c) => c.some(isStreet)); // cobranza en calle: un solo negocio, sin sucursales ni otros planes
  const nBiz = bizCount === '2' ? 2 : bizCount === '3' ? 3 : 1;
  const catsOf = (i: number) => bizCats[i] ?? [];
  const allCats = useMemo(() => [...new Set(Array.from({ length: nBiz }, (_, i) => bizCats[i] ?? []).flat())], [bizCats, nBiz]);
  const sp: Specifics = { tables, delivery, credit };
  const solo = teamSize === 's0';
  const teamMax = teamSize === 'unsure' ? 1 : TEAM_SIZES.find((x) => x.id === teamSize)?.max ?? 0;
  const branchOf = (i: number) => BRANCH_SIZES.find((x) => x.id === bizBranches[i])?.max ?? 1;
  const branchMax = Array.from({ length: nBiz }, (_, i) => branchOf(i)).reduce((a, b) => a + b, 0); // total de sucursales de todos los negocios
  const branchAll = Array.from({ length: nBiz }, (_, i) => bizBranches[i] ?? null);
  const branchSize: string | null = !branchAll.every(Boolean) ? null : branchAll.includes('unsure') ? 'unsure' : (BRANCH_SIZES.find((x) => x.max >= branchMax)?.id ?? 'b4');
  const modules = modulesFor(allCats, sp);
  // Solo los cargos que la matriz permite para el rubro de ese negocio; Repartidor solo si respondió que hace delivery
  // (después, desde Equipo, puede sumar otro cargo que el rubro permita)
  const roleFits = (r: TeamRole) => r !== 'delivery' || delivery === 'yes';
  const allowedFor = (i: number) => suggestedRoles(catsOf(i)).filter(roleFits);
  const allowedRoles = suggestedRoles(allCats).filter(roleFits);
  const shownBy = (i: number) => (bizRoles[i] ?? []).filter((x) => allowedFor(i).includes(x)); // el cliente decide; no vienen marcados de entrada
  const shownRoles = [...new Set(Array.from({ length: nBiz }, (_, i) => shownBy(i)).flat())];
  const toggleRole = (i: number, r: TeamRole) => setBizRoles((p) => { const n = [...p]; while (n.length <= i) n.push([]); const cur = shownBy(i); n[i] = cur.includes(r) ? cur.filter((x) => x !== r) : [...cur, r]; return n; });
  // Marca los cargos que implica una respuesta, solo en los negocios cuyo rubro los permite
  const addRoles = (add: TeamRole[], fits: (cats: string[]) => boolean) => setBizRoles((p) => Array.from({ length: nBiz }, (_, i) => {
    const cur = p[i] ?? [];
    return fits(catsOf(i)) ? [...new Set([...cur, ...add.filter((r) => allowedFor(i).includes(r))])] : cur;
  }));
  const dropRoles = (rem: TeamRole[]) => setBizRoles((p) => p.map((c) => c.filter((x) => !rem.includes(x))));
  const plan = recommendPlan(plans, teamMax, branchMax);

  const showTables = hasRestaurant(allCats);
  // Hotel: en lugar de pedidos a domicilio se ofrece servicio a la habitación (mismo canal de pedidos, sin reparto)
  const isLodging = allCats.includes('lodging');
  const showDelivery = showTables || hasSales(allCats);
  const showCredit = hasSales(allCats) || showTables; // restaurante y comida rápida también responden si venden a crédito

  // Cuántas veces dijo "no estoy seguro" (solo cuenta preguntas que de verdad se le hicieron)
  const unsureList = useMemo(() => {
    const u: string[] = [];
    if (sells === 'unsure') u.push('sells');
    if (bizCount === 'unsure') u.push('businesses');
    if (branchSize === 'unsure') u.push('branches');
    for (let i = 0; i < nBiz; i++) if (rubroUnsure[i]) u.push(`rubro_${i + 1}`);
    if (teamSize === 'unsure') u.push('team');
    if (showTables && tables === 'unsure') u.push('tables');
    if (showDelivery && delivery === 'unsure') u.push('delivery');
    if (showCredit && credit === 'unsure') u.push('credit');
    return u;
  }, [sells, bizCount, branchSize, rubroUnsure, nBiz, teamSize, tables, delivery, credit, showTables, showDelivery, showCredit]);

  const quizAnswers = (): Record<string, unknown> => ({
    sells, businesses: bizCount, branches: branchSize, branches_by_biz: branchAll, rubros: Array.from({ length: nBiz }, (_, i) => bizCats[i] ?? []), team: teamSize,
    tables, delivery, credit, invoice, ai: wantAi, unsure: unsureList, step, lang,
  });

  // --- Rubros: elegir sin mezclar grupos; el sistema bloquea lo que no combina
  const setBiz = (i: number, fn: (c: string[]) => string[]) => setBizCats((p) => { const n = [...p]; while (n.length <= i) n.push([]); n[i] = fn(n[i]); return n; });
  const toggleCat = (i: number, id: string) => {
    setError('');
    if (id === STREET && !(bizCats[i] ?? []).some(isStreet)) { setBizCount('1'); setBizBranches(['b1']); setBizCats([[STREET]]); }
    else setBiz(i, (c) => (c.includes(id) ? c.filter((x) => x !== id) : canJoin(c, id) ? [...c, id] : c));
    setRubroUnsure((p) => { const n = [...p]; n[i] = false; return n; });
  };
  const setUnsureRubro = (i: number) => {
    setBiz(i, () => []);
    setRubroUnsure((p) => { const n = [...p]; while (n.length <= i) n.push(false); n[i] = !n[i]; return n; });
    setGuide((p) => { const n = [...p]; while (n.length <= i) n.push(null); n[i] = null; return n; });
  };
  const setGuideFor = (i: number, g: Group | 'ask' | null) => setGuide((p) => { const n = [...p]; while (n.length <= i) n.push(null); n[i] = g; return n; });

  type Part = { key: 'sells' | 'biz' | 'team' | 'rubro' | 'branches' | 'specifics' | 'roles' | 'extras' | 'summary' | 'company' | 'owner'; i: number };
  const partsOf = (s0: number): Part[] => {
    if (s0 === 0) return streetOnly ? [{ key: 'sells', i: 0 }] : [{ key: 'sells', i: 0 }, { key: 'biz', i: 0 }];
    if (s0 === 1) return [{ key: 'team', i: 0 }];
    if (s0 === 2) return Array.from({ length: nBiz }, (_, i): Part[] => (streetOnly ? [{ key: 'rubro', i }] : [{ key: 'rubro', i }, { key: 'branches', i }])).flat();
    if (s0 === 3) {
      const ps: Part[] = [];
      if (showTables || showDelivery || showCredit) ps.push({ key: 'specifics', i: 0 });
      if (!solo && allowedRoles.length > 0) ps.push({ key: 'roles', i: 0 });
      ps.push({ key: 'extras', i: 0 });
      return ps;
    }
    if (s0 === 4) return [{ key: 'summary', i: 0 }];
    return [{ key: 'company', i: 0 }, { key: 'owner', i: 0 }];
  };
  const parts = partsOf(step);
  const pi = Math.min(part, parts.length - 1);
  const cur = parts[pi];
  const partError = (pp: Part): string => {
    switch (pp.key) {
      case 'sells': return sells ? '' : qq('val.sells');
      case 'biz': return bizCount ? '' : qq('val.biz');
      case 'team': return teamSize ? '' : qq('val.team');
      case 'rubro': return catsOf(pp.i).length || rubroUnsure[pp.i] ? '' : qq('rubro.missing');
      case 'branches': return bizBranches[pp.i] ? '' : qq('val.br');
      case 'specifics': return (showTables && !tables) || (showDelivery && !delivery) || (showCredit && !credit) ? qq('det.missing') : '';
      case 'extras': return !invoice || wantAi === null ? qq('det.missing') : '';
      case 'company': return !compName.trim() ? t('val.companyName') : !taxId.trim() ? t('val.taxId', { taxId: country.taxIdName }) : '';
      default: return '';
    }
  };

  const stepError = (): string => {
    if (step === 0) {
      if (!sells) return qq('val.sells');
      if (!streetOnly && !bizCount) return qq('val.biz');
    }
    if (step === 1 && !teamSize) return qq('val.team');
    if (step === 2) {
      for (let i = 0; i < nBiz; i++) if (catsOf(i).length === 0 && !rubroUnsure[i]) return qq('rubro.missing');
      if (!streetOnly && !branchAll.every(Boolean)) return qq('val.br');
    }
    if (step === 3) {
      if ((showTables && !tables) || (showDelivery && !delivery) || (showCredit && !credit) || !invoice || wantAi === null) return qq('det.missing');
    }
    if (step === LAST) {
      if (!compName.trim()) return t('val.companyName');
      if (!taxId.trim()) return t('val.taxId', { taxId: country.taxIdName });
      if (!ownerName.trim()) return t('val.ownerName');
      if (!/^\S+@\S+\.\S+$/.test(email.trim())) return t('val.email');
      if (pass1.length < 8) return t('val.passMin');
      if (pass1 !== pass2) return t('val.passMatch');
      if (!accepted) return t('legal.acceptRequired');
    }
    return '';
  };

  // Primera pregunta sin responder de los pasos 0–3 (se puede avanzar sin responder para ver todo antes)
  const firstMissing = (): { s: number; p: number; m: string } | null => {
    for (let s0 = 0; s0 <= 3; s0++) {
      const ps = partsOf(s0);
      for (let j = 0; j < ps.length; j++) { const m = partError(ps[j]); if (m) return { s: s0, p: j, m }; }
    }
    return null;
  };

  const next = async () => {
    const asking = step <= 3; // preguntas: se avanza aunque falte responder; todo se revisa antes del resumen
    // Pantalla intermedia del paso: se pasa a la siguiente
    if (pi < parts.length - 1) {
      const m = asking ? '' : partError(cur);
      setError(m);
      if (!m) setPart(pi + 1);
      return;
    }
    if (step === 3) {
      const miss = firstMissing();
      if (miss) { setStep(miss.s); setPart(miss.p); setError(miss.m); return; }
    }
    const msg = asking ? '' : stepError();
    setError(msg);
    if (msg) return;
    if (step < LAST) {
      // Muchas dudas, o ningún rubro claro: lo atendemos en persona en vez de armarle algo que no necesita
      const allUnsureRubro = Array.from({ length: nBiz }, (_, i) => !!rubroUnsure[i]).every(Boolean);
      if (step <= 3 && (unsureList.length >= UNSURE_LIMIT || (step >= 2 && allCats.length === 0 && allUnsureRubro))) { setHelpMode('auto'); return; }
      setPart(0);
      return setStep(step + 1);
    }

    setBusy(true);
    const res = await registerCompany({
      name: compName.trim(),
      taxId: taxId.trim(),
      type: kindFor(sells, allCats),
      categories: allCats,
      planCode: plan && ['basic', 'starter', 'pro'].includes(plan.code) ? plan.code : 'pro', // el piloto corre en planes chicos
      plan: 0,
      modules,
      ownerName: ownerName.trim(),
      ownerEmail: email.trim(),
      ownerPassword: pass1,
    });
    const ok = res.ok;
    // Sin ventanas emergentes: el motivo se muestra en la misma pantalla, en español
    if (!res.ok) {
      setErrorText(qq(res.motivo === 'correo_existe' ? 'e.emailExists' : res.motivo === 'confirmar_correo' ? 'e.confirmEmail' : 'e.generic'));
      setErrorKind(res.motivo);
    }
    if (ok) {
      // Lo que nos contó queda guardado: con eso se arma y se recomienda a su medida
      try {
        await rpc('save_onboarding', { p_data: {
          sells, businesses: bizCount, businesses_n: nBiz, rubros: Array.from({ length: nBiz }, (_, i) => bizCats[i] ?? []),
          team: teamSize, team_max: teamMax, branches: branchSize, branches_by_biz: branchAll, branches_max: branchMax, roles: solo ? [] : shownRoles,
          tables, delivery, credit, invoice, ai: wantAi, plan: plan?.code ?? null, categories: allCats, unsure: unsureList,
        } });
      } catch { /* el diagnóstico es un extra: no frena el registro */ }
      try { await rpc('accept_terms', { p_version: TERMS_VERSION }); } catch { /* queda sin fecha; se pide de nuevo al entrar */ }
      // Teléfono / WhatsApp (opcional): queda en el perfil del administrador
      if (phone.trim()) {
        try { await rpc('set_my_settings', { p_name: ownerName.trim(), p_phone: phone.trim(), p_qr_path: null, p_qr_note: null }); } catch { /* se completa después en Ajustes */ }
      }
      // Pedidos a domicilio (o servicio a la habitación en hotel): solo si respondió que sí; si dijo que no, queda apagado y no aparece
      if (showDelivery && delivery === 'yes') {
        try {
          const { data } = await supabase.from('branches').select('id, org_id').is('deleted_at', null).order('created_at').limit(1);
          const b = data?.[0];
          if (b && isLodging) await rpc('set_org_service', { p_org: b.org_id, p_key: 'room_service', p_on: true });
          else if (b) await rpc('delivery_admin', { p_branch: b.id, p_enabled: true, p_zone: null });
        } catch { /* se puede encender después (Permisos → Servicios o Mesas → Configurar) */ }
      }
    }
    setBusy(false);
    if (ok) router.push('/dashboard/owner');
  };

  const back = () => {
    setError('');
    if (pi > 0) { setPart(pi - 1); return; }
    const ps = Math.max(0, step - 1);
    setStep(ps);
    setPart(Math.max(0, partsOf(ps).length - 1));
  };

  // Alguien con sesión abierta no debe registrar otra empresa sin salir primero
  if (loaded && session) {
    return (
      <main className="flex min-h-dvh flex-col">
        <SiteHeader showAuthButtons={false} />
        <div className="flex flex-1 items-center justify-center px-4">
          <div className={`max-w-md rounded-2xl p-7 text-center ${ui.card}`}>
            <p className="font-bold">{t('reg.sessionOpen')}</p>
            <p className={`mt-1 text-sm ${ui.muted}`}>{t('reg.sessionOpenHint')}</p>
            <Link href={homeForRole(session.role)} className={`${ui.btnPrimary} mt-4`}>{t('common.goToPanel')}</Link>
          </div>
        </div>
      </main>
    );
  }

  const sellsOpts: { id: Sells; icon: string }[] = [{ id: 'products', icon: '📦' }, { id: 'services', icon: '🛠️' }, { id: 'both', icon: '🔀' }];
  const visibleCats = categoriesFor(sells);

  // Iconos de los grupos de rubros (primera elección de la pantalla de rubro)
  const GROUP_ICON: Record<Group, string> = { gastronomy: '🍽️', commerce: '🛒', distribution: '🚚', workshop: '🔧', care: '💆', lending: '💰', lodging: '🏨', transport: '🚌' };

  return (
    <main className="flex min-h-dvh flex-col">
      <SiteHeader showAuthButtons={false} />

      <div className="mx-auto flex w-full max-w-3xl flex-1 flex-col px-4 py-3 short:py-2 tiny:py-1.5 sm:py-10">
        <div className="text-center">
          <h1 className="text-xl font-extrabold text-blue-900 short:hidden sm:text-3xl dark:text-white">{t('reg.title')}</h1>
          <p className={`mx-auto mt-1 max-w-xl text-sm short:hidden sm:mt-2 ${ui.muted}`}>{qq('subtitle')}</p>
          {referred && (
            <p className="mx-auto mt-2 max-w-md rounded-xl border border-blue-300 bg-blue-50 px-3 py-2 text-sm font-semibold text-blue-700 dark:border-blue-500/30 dark:bg-blue-500/10 dark:text-blue-300">
              🎁 {t('ref.invitedBanner')}
            </p>
          )}
        </div>

        {!helpMode && (
          <>
            <ol className="mt-3 grid grid-cols-6 gap-1.5 short:mt-2 sm:mt-8">
              {STEP_KEYS.map((s, i) => (
                <li key={s}>
                  <div className={`h-1.5 rounded-full ${i <= step ? 'bg-blue-600' : 'bg-slate-200 dark:bg-slate-800'}`} />
                  <p className={`mt-1.5 hidden text-[11px] font-semibold sm:block ${i === step ? 'text-blue-600 dark:text-blue-400' : ui.muted}`}>{i + 1}. {qq(s)}</p>
                </li>
              ))}
            </ol>
            <p className="mt-1.5 text-xs font-semibold text-blue-600 short:mt-1 sm:hidden dark:text-blue-400">{qq('step.of', { n: step + 1, total: STEP_KEYS.length })} · {qq(STEP_KEYS[step])}</p>
            {step === 0 && <p className={`mt-2 text-center text-xs tiny:hidden ${ui.muted}`}>{qq('price.why')}</p>}
          </>
        )}

        <section className={`mt-3 flex flex-1 flex-col rounded-2xl p-4 short:mt-2 short:p-3 sm:mt-6 sm:flex-none sm:p-6 ${ui.card}`}>
          {helpMode && <HelpForm auto={helpMode === 'auto'} answers={quizAnswers()} onBack={() => setHelpMode(null)} />}

          <div className="flex-1">
          {!helpMode && cur.key === 'sells' && (
            <>
              <h2 className="text-lg font-bold short:text-base">{qq('sells.q')}</h2>
              <p className={`text-sm short:text-xs short:leading-snug tiny:hidden ${ui.muted}`}>{qq('sells.hint')}</p>
              <div className="mt-3 grid gap-2 sm:mt-4 sm:grid-cols-3 sm:gap-3">
                {sellsOpts.map((o) => (
                  <button key={o.id} type="button" aria-pressed={sells === o.id} onClick={() => { setSells(o.id); setError(''); }}
                    className={`flex items-center gap-3 rounded-2xl border p-3 text-left transition cursor-pointer short:p-2 sm:block sm:p-4 ${sells === o.id ? 'border-blue-500 bg-blue-50 ring-2 ring-blue-500/30 dark:bg-blue-950/40' : 'border-slate-200 hover:border-slate-400 dark:border-slate-700 dark:hover:border-slate-500'}`}>
                    <span className="block shrink-0 text-2xl">{o.icon}</span>
                    <span className="block min-w-0">
                      <span className="block font-bold sm:mt-2">{qq(`sells.${o.id}` as QKey)}</span>
                      <span className={`mt-0.5 block text-xs tiny:hidden sm:mt-1 ${ui.muted}`}>{qq(`sells.${o.id}.d` as QKey)}</span>
                    </span>
                  </button>
                ))}
              </div>
              <div className="mt-2 sm:mt-3"><Choice on={sells === 'unsure'} soft onClick={() => { setSells('unsure'); setError(''); }}>{qq('unsure')}</Choice></div>
            </>
          )}

          {!helpMode && cur.key === 'biz' && (
            <>
              <h2 className="text-lg font-bold short:text-base">{qq('biz.q')}</h2>
              <p className={`text-sm short:text-xs short:leading-snug tiny:hidden ${ui.muted}`}>{qq('biz.hint')}</p>
              <div className="mt-3 grid grid-cols-3 gap-2">
                {(['1', '2', '3'] as const).map((v) => <Choice key={v} on={bizCount === v} onClick={() => { setBizCount(v); setError(''); }}>{qq(`biz.${v}` as QKey)}</Choice>)}
              </div>
              <div className="mt-2"><Choice on={bizCount === 'unsure'} soft onClick={() => { setBizCount('unsure'); setError(''); }}>{qq('unsure')}</Choice></div>
            </>
          )}

          {!helpMode && cur.key === 'rubro' && (() => {
            const i = cur.i;
            const sel = catsOf(i);
            const taken = new Set(Array.from({ length: nBiz }, (_, j) => (j === i ? [] : catsOf(j))).flat());
            const g = guide[i] ?? null;
            const free = visibleCats.filter((c) => !taken.has(c.id));
            const pool = free.filter((c) => (g && g !== 'ask' ? groupsOf(c.id).includes(g) : true));
            const groupsAvail = GROUPS.filter((gg) => free.some((c) => groupsOf(c.id).includes(gg)));
            return (
              <>
                <h2 className="text-lg font-bold short:text-base">{nBiz === 1 ? qq('rubro.q1') : qq('rubro.qn', { n: i + 1 })}</h2>
                <p className={`text-sm short:text-xs short:leading-snug tiny:hidden ${ui.muted}`}>{nBiz === 1 ? qq('rubro.hint1') : qq('rubro.hintn')}</p>

                {g === 'ask' ? (
                  <div className="mt-3">
                    <p className="font-semibold">{qq('rubro.guideQ')}</p>
                    <p className={`text-sm short:text-xs short:leading-snug tiny:hidden ${ui.muted}`}>{qq('rubro.guideHint')}</p>
                    <div className="mt-2 grid grid-cols-2 gap-2">
                      {ACTIVITIES.map((a) => <Choice key={a.id} on={false} onClick={() => setGuideFor(i, a.group)}>{qq(`a.${a.id}` as QKey)}</Choice>)}
                    </div>
                    <button type="button" onClick={() => setGuideFor(i, null)} className="mt-2 text-sm font-semibold text-blue-600 underline cursor-pointer dark:text-blue-400">{qq('rubro.guideBack')}</button>
                  </div>
                ) : g === null ? (
                  /* Primero el grupo: así cada pantalla muestra pocas opciones y no hay que deslizar */
                  <>
                    <div className="mt-3 grid grid-cols-2 gap-2">
                      {groupsAvail.map((gg) => {
                        const n = sel.filter((id) => groupsOf(id).includes(gg)).length;
                        return (
                          <button key={gg} type="button" onClick={() => setGuideFor(i, gg)}
                            className={`flex min-h-12 items-center gap-2 rounded-xl border px-3 py-1.5 short:min-h-11 tiny:min-h-10 tiny:px-2 tiny:text-xs text-left text-sm font-semibold cursor-pointer transition ${n ? 'border-blue-600 bg-blue-50 text-blue-700 dark:bg-blue-500/10 dark:text-blue-300' : 'border-slate-300 hover:border-slate-400 dark:border-slate-700'}`}>
                            <span className="text-xl short:text-lg tiny:hidden">{GROUP_ICON[gg]}</span>
                            <span className="min-w-0 leading-tight">{qq(`g.${gg}` as QKey)}{n ? <> · <IconCheck className={EN_LINEA} /> {n}</> : ''}</span>
                          </button>
                        );
                      })}
                    </div>
                    {sel.length > 0 && (
                      <div className="mt-3 rounded-xl border border-emerald-300 bg-emerald-50 p-3 text-xs short:mt-2 short:p-2 dark:border-emerald-500/30 dark:bg-emerald-500/10">
                        <p className="font-bold text-emerald-700 dark:text-emerald-300">{qq('rubro.picked')}</p>
                        <p className="mt-1 text-emerald-800 dark:text-emerald-200">{sel.map((id) => t(catKey(id))).join(' · ')}</p>
                      </div>
                    )}
                    {sel.length === 0 && (
                      <div className="mt-3 grid grid-cols-2 gap-2 short:mt-2">
                        <Choice on={false} soft onClick={() => setGuideFor(i, 'ask')}>🧭 {qq('rubro.dontKnow')}</Choice>
                        <Choice on={!!rubroUnsure[i]} soft onClick={() => setUnsureRubro(i)}>{qq('unsure')}</Choice>
                      </div>
                    )}
                  </>
                ) : (
                  <>
                    <p className="mt-3 text-xs font-bold uppercase tracking-wide text-slate-500 dark:text-slate-400">{GROUP_ICON[g]} {qq(`g.${g}` as QKey)}</p>
                    <div className="mt-2 flex flex-wrap gap-2">
                      {pool.map((c) => {
                        const on = sel.includes(c.id);
                        const ok = canJoin(sel, c.id) || (c.id === STREET && !sel.some(isStreet));
                        return (
                          <button key={c.id} type="button" disabled={!ok} aria-pressed={on} title={ok ? undefined : qq('rubro.lock')} onClick={() => toggleCat(i, c.id)}
                            className={`rounded-full border px-3.5 py-2 text-sm font-semibold transition short:py-1.5 tiny:px-3 tiny:text-xs ${on ? 'border-blue-500 bg-blue-600 text-white cursor-pointer' : ok ? 'border-slate-300 text-slate-700 hover:border-slate-400 cursor-pointer dark:border-slate-700 dark:text-slate-300' : 'border-slate-200 text-slate-400 opacity-45 cursor-not-allowed dark:border-slate-800 dark:text-slate-600'}`}>
                            {on ? <><IconCheck className={EN_LINEA} /> </> : ''}{c.icon} {t(catKey(c.id))}
                          </button>
                        );
                      })}
                    </div>
                    {pool.some((c) => c.id === STREET) && <p className={`mt-2 text-xs ${ui.muted}`}>ℹ️ {qq('rubro.streetOnly')}</p>}
                    {sel.length > 0 && !sel.some(isStreet) && pool.some((c) => !canJoin(sel, c.id) && !sel.includes(c.id)) && (
                      <p className={`mt-2 text-xs ${ui.muted}`}>🔒 {qq('rubro.lock')}</p>
                    )}
                    {sel.length > 0 && (
                      <div className="mt-3 rounded-xl border border-emerald-300 bg-emerald-50 p-3 text-xs short:mt-2 short:p-2 dark:border-emerald-500/30 dark:bg-emerald-500/10">
                        <p className="font-bold text-emerald-700 dark:text-emerald-300">{qq('rubro.picked')}</p>
                        <p className="mt-1 text-emerald-800 dark:text-emerald-200">{modulesFor(sel, sp).map((m) => t(modKey(m))).join(' · ')}</p>
                      </div>
                    )}
                    <button type="button" onClick={() => setGuideFor(i, null)} className="mt-3 text-sm font-semibold text-blue-600 underline cursor-pointer short:mt-2 short:text-xs dark:text-blue-400">← {qq('rubro.guideBack')}</button>
                  </>
                )}
              </>
            );
          })()}

          {!helpMode && cur.key === 'branches' && (
            <>
              <h2 className="text-lg font-bold short:text-base">{nBiz === 1 ? qq('br.q') : qq('br.qn', { n: cur.i + 1 })}</h2>
              <p className={`text-sm short:text-xs short:leading-snug tiny:hidden ${ui.muted}`}>{nBiz === 1 ? qq('br.hint') : qq('br.hintn')}</p>
              {nBiz > 1 && <p className="mt-1 text-xs font-bold uppercase tracking-wide text-slate-500 dark:text-slate-400">{catsOf(cur.i).map((c) => t(catKey(c))).join(' · ')}</p>}
              <div className="mt-3 grid grid-cols-2 gap-2 sm:grid-cols-4">
                {BRANCH_SIZES.map((z) => <Choice key={z.id} on={bizBranches[cur.i] === z.id} onClick={() => { setBizBranches((p) => { const n = [...p]; while (n.length <= cur.i) n.push(null); n[cur.i] = z.id; return n; }); setError(''); }}>{t(`need.br.${z.id}` as DictKey)}</Choice>)}
              </div>
              <div className="mt-2"><Choice on={bizBranches[cur.i] === 'unsure'} soft onClick={() => { setBizBranches((p) => { const n = [...p]; while (n.length <= cur.i) n.push(null); n[cur.i] = 'unsure'; return n; }); setError(''); }}>{qq('unsure')}</Choice></div>
            </>
          )}

          {!helpMode && cur.key === 'team' && (
            <>
              <h2 className="text-lg font-bold short:text-base">{qq('team.q')}</h2>
              <p className={`text-sm short:text-xs short:leading-snug tiny:hidden ${ui.muted}`}>{qq('team.hint')}</p>
              <div className="mt-3 grid grid-cols-2 gap-2 sm:grid-cols-4">
                {TEAM_SIZES.map((z) => <Choice key={z.id} on={teamSize === z.id} onClick={() => { setTeamSize(z.id); setError(''); }}>{qq(`team.${z.id}` as QKey)}</Choice>)}
              </div>
              <div className="mt-2"><Choice on={teamSize === 'unsure'} soft onClick={() => { setTeamSize('unsure'); setError(''); }}>{qq('unsure')}</Choice></div>

              {teamSize === 's0' && <p className="mt-4 rounded-xl border border-emerald-300 bg-emerald-50 p-3 text-sm text-emerald-800 dark:border-emerald-500/30 dark:bg-emerald-500/10 dark:text-emerald-200">🙋 {qq('team.solo')}</p>}
              {(teamSize === 's1' || teamSize === 's2') && <p className="mt-4 rounded-xl border border-blue-300 bg-blue-50 p-3 text-sm text-blue-800 dark:border-blue-500/30 dark:bg-blue-500/10 dark:text-blue-200">💡 {qq('team.small')}</p>}
            </>
          )}

          {!helpMode && cur.key === 'specifics' && (
            <>
              <h2 className="text-lg font-bold short:text-base tiny:hidden">{qq('det.title')}</h2>
              <div className="mt-3 tiny:mt-0">
                {showTables && <TriRow q={qq(isLodging ? 'det.hotelTables' : 'det.tables')} value={tables} onChange={(v) => { setTables(v); setError(''); if (v === 'yes') addRoles(['waiter', 'kitchen'], hasRestaurant); if (v === 'no') dropRoles(['waiter']); }} unsureLabel={qq('unsure')} />}
                {showDelivery && <TriRow q={qq(isLodging ? 'det.roomService' : 'det.delivery')} value={delivery} onChange={(v) => { setDelivery(v); setError(''); if (v === 'yes') addRoles(['delivery'], (c) => hasRestaurant(c) || hasSales(c)); if (v === 'no') dropRoles(['delivery']); }} unsureLabel={qq('unsure')} />}
                {showCredit && <TriRow q={qq('det.credit')} value={credit} onChange={(v) => { setCredit(v); setError(''); if (v === 'yes') addRoles(['collector'], hasSales); if (v === 'no') dropRoles(['collector']); }} unsureLabel={qq('unsure')} />}
              </div>
            </>
          )}

          {!helpMode && cur.key === 'roles' && (
            <>
              <h2 className="text-lg font-bold short:text-base">{qq('team.rolesQ')}</h2>
              <p className={`text-sm short:text-xs short:leading-snug tiny:hidden ${ui.muted}`}>{qq('team.rolesHint')}</p>
              {Array.from({ length: nBiz }, (_, i) => {
                const list = allowedFor(i);
                if (!list.length) return null;
                return (
                  <div key={i} className="mt-3">
                    {nBiz > 1 && <p className="text-xs font-bold uppercase tracking-wide text-slate-500 dark:text-slate-400">{qq('biz.name', { n: i + 1 })} · {catsOf(i).map((c) => t(catKey(c))).join(' · ')}</p>}
                    <div className="mt-2 flex flex-wrap gap-2">
                      {list.map((r) => {
                        const on = shownBy(i).includes(r);
                        return (
                          <button key={r} type="button" aria-pressed={on} onClick={() => toggleRole(i, r)}
                            className={`rounded-full border px-3 py-1.5 text-sm font-semibold cursor-pointer ${on ? 'border-blue-600 bg-blue-600 text-white' : 'border-slate-300 dark:border-slate-700'}`}>
                            {on ? <><IconCheck className={EN_LINEA} /> </> : ''}{t(`role.${r}` as DictKey)}
                          </button>
                        );
                      })}
                    </div>
                  </div>
                );
              })}
            </>
          )}

          {!helpMode && cur.key === 'extras' && (
            <>
              <h3 className="text-base font-bold">{qq('det.invoice')}</h3>
              <div className="mt-2 grid grid-cols-3 gap-2">
                <Choice on={invoice === 'yes'} onClick={() => { setInvoice('yes'); setError(''); }}>{qq('yes')}</Choice>
                <Choice on={invoice === 'no'} onClick={() => { setInvoice('no'); setError(''); }}>{qq('no')}</Choice>
                <Choice on={invoice === 'later'} soft onClick={() => { setInvoice('later'); setError(''); }}>{qq('later')}</Choice>
              </div>

              <h3 className="mt-5 text-base font-bold short:mt-3">{qq('det.ai')}</h3>
              <div className="mt-2 grid grid-cols-2 gap-2">
                <Choice on={wantAi === true} onClick={() => { setWantAi(true); setError(''); }}>{qq('aiyes')}</Choice>
                <Choice on={wantAi === false} onClick={() => { setWantAi(false); setError(''); }}>{qq('aino')}</Choice>
              </div>
              <p className={`mt-5 rounded-xl border border-slate-200 p-3 text-sm short:mt-3 short:p-2 short:text-xs dark:border-slate-800 ${ui.muted}`}>💬 {solo ? t('need.chatSolo') : t('need.chatTeam')}</p>
            </>
          )}
          {!helpMode && cur.key === 'summary' && (
            <>
              <h2 className="text-lg font-bold short:text-base">{qq('sum.title')}</h2>
              <div className="mt-3 space-y-3 text-sm">
                {Array.from({ length: nBiz }, (_, i) => (
                  <div key={i} className="rounded-xl border border-slate-200 p-3 dark:border-slate-800">
                    {nBiz > 1 && <p className="text-xs font-bold uppercase text-slate-500">{qq('sum.business', { n: i + 1 })}</p>}
                    <p className="font-semibold">{catsOf(i).length ? catsOf(i).map((id) => t(catKey(id))).join(' · ') : qq('sum.d.rubro')}</p>
                  </div>
                ))}
                <p><span className="font-semibold">🧩 {qq('sum.modules')}: </span>{modules.map((m) => t(modKey(m))).join(', ')}</p>
                <p><span className="font-semibold">👥 {qq('sum.roles')}: </span>{solo || shownRoles.length === 0 ? qq('sum.solo') : shownRoles.map((r) => t(`role.${r}` as DictKey)).join(', ')}</p>
                <p><span className="font-semibold">✨ {qq('sum.extras')}: </span>
                  {[invoice === 'yes' ? t('need.solInvoice') : null, wantAi ? t('need.solAi') : null, !solo ? t('need.solChat') : null].filter(Boolean).join(', ') || qq('sum.none')}
                </p>
              </div>
              {unsureList.length > 0 && (
                <div className="mt-4 rounded-xl border border-amber-300 bg-amber-50 p-3 text-sm dark:border-amber-500/30 dark:bg-amber-500/10">
                  <p className="font-bold text-amber-800 dark:text-amber-200">🧭 {qq('sum.defaults')}</p>
                  <ul className="mt-1 list-disc pl-5 text-amber-900 dark:text-amber-100">
                    {unsureList.map((u) => <li key={u}>{qq((u.startsWith('rubro') ? 'sum.d.rubro' : u === 'businesses' ? 'sum.d.biz' : u === 'branches' ? 'sum.d.br' : `sum.d.${u}`) as QKey)}</li>)}
                  </ul>
                </div>
              )}
              {streetOnly && streetPlan && (
                <div className="mt-5 rounded-2xl border border-blue-300 bg-blue-50 p-4 dark:border-blue-500/30 dark:bg-blue-500/10">
                  <p className="text-xs font-bold uppercase text-blue-700 dark:text-blue-300">{t('street.plan.title')}</p>
                  <ul className="mt-2 space-y-1 text-sm font-semibold">
                    <li>💵 {t('street.plan.base', { price: streetMoney(Number(streetPlan.base_bs), Number(streetPlan.base_usd)) })}</li>
                    <li>➕ {t('street.plan.coll', { price: streetMoney(Number(streetPlan.collector_bs), Number(streetPlan.collector_usd)) })}</li>
                    <li>🧭 {t('street.plan.sup', { n: streetPlan.collectors_per_supervisor })}</li>
                    {streetPlan.manager_free && <li>🏢 {t('street.plan.mgr', { n: streetPlan.manager_after_collectors + 1 })}</li>}
                    {isBo && <li>📲 {t('street.plan.pay')}</li>}
                  </ul>
                  {!isBo && <p className={`mt-1 text-xs ${ui.muted}`}>{t('street.plan.tax')}</p>}
                  <p className={`mt-2 text-xs ${ui.muted}`}>{t('need.free')}</p>
                </div>
              )}
              {plan && !streetOnly && (
                <div className="mt-5 rounded-2xl border border-blue-300 bg-blue-50 p-4 dark:border-blue-500/30 dark:bg-blue-500/10">
                  <p className="text-xs font-bold uppercase text-blue-700 dark:text-blue-300">{t('need.solPlan')}</p>
                  <p className="mt-1 text-xl font-extrabold">{plan.name} · {isBo ? t('need.planPriceLocal', { price: planMoney(Number(plan.price_usd)) }) : t('need.planPrice', { price: Number(plan.price_usd) })}</p>
                  <p className={`mt-1 text-sm ${ui.muted}`}>{t('need.planWhy', { users: plan.max_users, branches: plan.max_branches, storage: `${Math.round(plan.max_storage_mb / 1024)} GB` })}</p>
                  {(() => {
                    const eu = Math.max(0, teamMax + 1 - plan.max_users);
                    const eb = Math.max(0, branchMax - plan.max_branches);
                    if (!eu && !eb) return null;
                    return <p className="mt-1 text-sm font-semibold">➕ {[
                      eu ? (isBo ? t('need.plusUsersLocal', { n: eu, price: planMoney(Number(plan.extra_user?.price_usd ?? 0)) }) : t('need.plusUsers', { n: eu, price: Number(plan.extra_user?.price_usd ?? 0) })) : null,
                      eb ? (isBo ? t('need.plusBranchesLocal', { n: eb, price: planMoney(Number(plan.extra_branch?.price_usd ?? 0)) }) : t('need.plusBranches', { n: eb, price: Number(plan.extra_branch?.price_usd ?? 0) })) : null,
                    ].filter(Boolean).join(' · ')}</p>;
                  })()}
                  {isBo && <p className={`mt-1 text-xs ${ui.muted}`}>{t('home.taxIncluded')}</p>}
                  <p className={`mt-2 text-xs ${ui.muted}`}>{t('need.free')}</p>
                </div>
              )}
            </>
          )}

          {!helpMode && cur.key === 'company' && (
            <>
              <h2 className="text-lg font-bold short:text-base">{t('reg.companyData')}</h2>
              <div className="mt-3 grid grid-cols-2 gap-3 short:gap-2">
                <div className="col-span-2">
                  <label className={ui.label}>{t('reg.companyName')}</label>
                  <input className={ui.input} value={compName} onChange={(e) => setCompName(e.target.value)}
                    placeholder={t('reg.companyNamePh')} />
                </div>
                <div className="col-span-2 sm:col-span-1">
                  <label className={ui.label}>{t('common.country')}</label>
                  <select className={ui.input} value={country.code}
                    onChange={(e) => changeCountry(e.target.value as CountryCode)}>
                    {[...COUNTRIES].sort((x, y) => countryName(lang, x.code, x.name).localeCompare(countryName(lang, y.code, y.name), lang)).map((c) => (
                      <option key={c.code} value={c.code}>{c.flag} {countryName(lang, c.code, c.name)} ({c.currency})</option>
                    ))}
                  </select>
                </div>
                <div className="col-span-2 sm:col-span-1">
                  <label className={ui.label}>{t('reg.taxIdRequired', { taxId: country.taxIdName })} *</label>
                  <input className={ui.input} required value={taxId} onChange={(e) => setTaxId(e.target.value)}
                    placeholder={t('reg.taxIdPh', { taxId: country.taxIdName })} />
                </div>
                <div className="col-span-2">
                  <label className={ui.label}>{qq('phone')}</label>
                  <input className={ui.input} type="tel" inputMode="tel" value={phone} onChange={(e) => setPhone(e.target.value)} autoComplete="tel" />
                </div>
              </div>
              <p className={`mt-3 text-xs short:mt-2 ${ui.muted}`}>
                {t('reg.currencyInfo', { currency: country.currency, taxName: country.taxName, taxRate: country.taxRate })}
              </p>
            </>
          )}

          {legal && (
            <Sheet onClose={() => setLegal(null)} label={t('legal.back')}>
              <LegalDoc kind={legal} />
              <button type="button" onClick={() => setLegal(null)} className={`${ui.btnPrimary} mt-6 w-full`}>← {t('legal.back')}</button>
            </Sheet>
          )}
          {!helpMode && cur.key === 'owner' && (
            <>
              <h2 className="text-lg font-bold short:text-base">{t('reg.ownerTitle')}</h2>
              <p className={`text-sm short:text-xs short:leading-snug tiny:hidden ${ui.muted}`}>{t('reg.ownerHint')}</p>
              <div className="mt-3 grid grid-cols-2 gap-3 short:gap-2">
                <div className="col-span-2">
                  <label className={ui.label}>{t('reg.ownerName')}</label>
                  <input className={ui.input} value={ownerName} onChange={(e) => setOwnerName(e.target.value)} autoComplete="name" />
                </div>
                <div className="col-span-2">
                  <label className={ui.label}>{t('common.email')}</label>
                  <input className={ui.input} type="email" value={email} onChange={(e) => setEmail(e.target.value)} autoComplete="email" />
                </div>
                <div>
                  <label className={ui.label}>{t('reg.passMin')}</label>
                  <PasswordInput value={pass1} onChange={setPass1} autoComplete="new-password" />
                </div>
                <div>
                  <label className={ui.label}>{t('reg.passRepeat')}</label>
                  <PasswordInput value={pass2} onChange={setPass2} autoComplete="new-password" />
                </div>
              </div>
            </>
          )}

          {!helpMode && error && (errorKind === 'confirmar_correo' ? (
            <div className="mt-5 rounded-xl border border-blue-300 bg-blue-50 p-3 text-xs font-semibold text-blue-700 dark:border-blue-500/30 dark:bg-blue-500/10 dark:text-blue-300">
              ✉️ {error}
            </div>
          ) : (
            <div className="mt-5 rounded-xl border border-red-300 bg-red-50 p-3 text-xs font-semibold text-red-700 dark:border-red-500/30 dark:bg-red-500/10 dark:text-red-400">
              ⚠️ {error}
              {errorKind === 'correo_existe' && (
                <Link href="/ingresar" className="mt-2 block font-bold text-blue-700 underline dark:text-blue-400">{qq('e.login')} →</Link>
              )}
            </div>
          ))}

          {!helpMode && cur.key === 'owner' && (
            <label className={`mt-4 flex cursor-pointer items-start gap-2 text-xs short:mt-2 ${ui.muted}`}>
              <input type="checkbox" checked={accepted} onChange={(e) => setAccepted(e.target.checked)} className="mt-0.5 h-4 w-4 shrink-0" />
              <span>
                {t('legal.acceptCheck')} (
                <button type="button" onClick={(e) => { e.preventDefault(); setLegal('terms'); }} className="font-semibold underline cursor-pointer">{t('legal.terms')}</button>
                {' · '}
                <button type="button" onClick={(e) => { e.preventDefault(); setLegal('privacy'); }} className="font-semibold underline cursor-pointer">{t('legal.privacy')}</button>)
              </span>
            </label>
          )}

          </div>

          {!helpMode && (
            <>
              <div className="mt-5 flex items-center justify-between gap-3 short:mt-3 tiny:mt-2">
                {step > 0 || pi > 0 ? (
                  <button type="button" onClick={back} className={ui.btnGhost}>{qq('btn.back')}</button>
                ) : (
                  <Link href="/ingresar" className={`text-xs font-semibold ${ui.muted} hover:underline`}>{t('reg.haveAccount')}</Link>
                )}
                <button type="button" onClick={next} disabled={busy} className={ui.btnPrimary}>
                  {busy ? t('reg.creating') : step === LAST && pi === parts.length - 1 ? t('reg.create') : qq('btn.next')}
                </button>
              </div>
              {step === LAST && pi === parts.length - 1 ? (
                <p className={`mt-3 text-center text-xs font-semibold short:mt-2 tiny:mt-1 ${ui.muted}`}>{qq('trust')}</p>
              ) : (
                <p className="mt-3 text-center short:mt-2 tiny:mt-1 sm:mt-5">
                  <button type="button" onClick={() => setHelpMode('manual')} className="text-sm font-semibold text-blue-600 underline cursor-pointer short:text-xs dark:text-blue-400">{qq('help.link')}</button>
                </p>
              )}
            </>
          )}
        </section>
      </div>

      {/* En el celular el registro ocupa la pantalla justa: el pie va solo en pantallas grandes */}
      <div className="max-sm:hidden"><SiteFooter /></div>
    </main>
  );
}
