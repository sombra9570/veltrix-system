'use client';
import { useCallback, useEffect, useMemo, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { useOwner } from '../owner-context';
import { usePerfilTaller } from '../../_rubros/taller/perfil';
import { woError } from '../../_rubros/taller/tipos';
import { useOrgCredit, publishCredit } from '../../_nucleo/organizacion/org-credit';
import { RoleLimitNotice, roleLimitOf } from '../plan-limit';
import { useOrgServices, publishServices, SERVICE_KEYS, type Services } from '../../_nucleo/organizacion/org-services';
import { CustomRoles } from './custom-roles';
import { roleAvailable, keyAvailable } from './availability';
import { Loading } from '../../_nucleo/interfaz/fit';
import { parseAmount, parsePercent } from '../../_nucleo/datos/format';
import { friendlyError } from '../../_nucleo/datos/errores';
import { useLoadOnOpen } from '../../_nucleo/datos/sync';
import { IconChevronDown, IconChevronUp, EN_LINEA } from '../../../icons';

type Data = {
  keys: string[];
  offered?: Record<string, string[]>;
  roles: Record<string, Record<string, boolean>>;
  users: { membership_id: string; name: string; role: string; branch: string | null; permissions: Record<string, boolean> }[];
};

// Permisos del supervisor en cobranza (los mismos que se ajustan por supervisor en su pantalla)
const COBRANZA_SUPERVISOR = ['loans.customers', 'payments.record_installment', 'payments.record_partial', 'loans.create', 'loans.interest', 'routes.invest', 'routes.liquidate', 'collector.expenses', 'collector.pay_out', 'collector.delete_installments', 'collector.delete_credits', 'collector.delete_customers', 'collector.delete_expenses', 'collectors.lock'];
const COBRANZA_SUPERVISOR_ALL = [...COBRANZA_SUPERVISOR, 'collectors.rate'];
const COBRANZA_MANAGER = [...COBRANZA_SUPERVISOR, 'customers.edit', 'perms.manage', 'routes.assign', 'reports.supervisors', 'loans.set_cap'];

// Cobrador de mercadería (rubro sin finanzas): cobra cuotas fijas sin interés; no presta dinero ni invierte en la ruta
const MERCH_COLLECTOR_OUT = ['loans.create', 'loans.interest', 'routes.invest'];
function roleKeys(role: string, modules: string[], offered?: Record<string, string[]>): string[] {
  const base = offered?.[role] ?? []; // la lista viene de role_offered_keys en la base (único lugar)
  if (role !== 'collector' || modules.length === 0 || modules.includes('finance')) return base;
  return [...base.filter((k) => !MERCH_COLLECTOR_OUT.includes(k)), 'sales.credit'];
}

// Equipos no retirados: textos de cada número del panel
const UNC_LABEL: Record<'notice_days' | 'limit_days' | 'final_days', DictKey> = { notice_days: 'unc.noticeDays', limit_days: 'unc.limitDays', final_days: 'unc.finalDays' };

function Toggle({ on, onChange, label, disabled }: { on: boolean; onChange: (v: boolean) => void; label: string; disabled?: boolean }) {
  return (
    <button type="button" role="switch" aria-checked={on} aria-label={label} disabled={disabled} onClick={() => onChange(!on)}
      className={`relative h-7 w-12 shrink-0 rounded-full transition cursor-pointer disabled:opacity-50 ${on ? 'bg-blue-600' : 'bg-slate-300 dark:bg-slate-700'}`}>
      <span className={`absolute top-0.5 h-6 w-6 rounded-full bg-white shadow transition-all ${on ? 'start-[1.375rem]' : 'start-0.5'}`} />
    </button>
  );
}

export default function PermissionsPage() {
  const { t } = useT();
  const { orgId, modules, cobranza, teamRoles, storeEnabled, manager, deliveryOn, refreshTeamRoles, overview, categories } = useOwner();
  const perfilT = usePerfilTaller();
  // El gerente solo maneja los permisos de cobradores y supervisores (nunca los suyos ni los del administrador)
  const mgrRole = (role: string) => !manager || role === 'collector' || role === 'supervisor';
  // Ventas a crédito del negocio: si están apagadas, el permiso "Vender a crédito" no se muestra
  const credit = useOrgCredit(); // al cambiarlo aquí se publica y todas las pantallas se enteran
  const services = useOrgServices();
  const keyOk = (x: string) => keyAvailable(x, modules, perfilT, categories) && (storeEnabled || !x.startsWith('store.')) && (x !== 'sales.credit' || credit === true)
    && (!x.startsWith('delivery.') || deliveryOn) && (x !== 'tables.split' || !!services?.split) && (x !== 'tables.reservations' || !!services?.reservations) && (x !== 'tables.fire' || !!services?.courses) && (!['tables.qr_alert', 'tables.qr_accept', 'tables.qr_reject'].includes(x) || !!services?.qr_menu)
    // Fotos del documento del cliente: solo donde se vende a crédito o se cobra en calle
    && (!(x === 'customers.view_docs' || x === 'customers.upload_docs') || credit === true || cobranza || modules.includes('field_collection'));
  const [d, setD] = useState<Data | null>(null);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');
  const [open, setOpen] = useState<string | null>(null);
  const [info, setInfo] = useState(false);
  const k = (key: string) => t(key as DictKey);
  // Supervisor y gerente: textos propios (no tienen ruta ni cartera propia)
  const pk = (role: string, key: string, suffix = '') => {
    const own = `perm.sup.${key}${suffix}`;
    return (role === 'supervisor' || role === 'manager') && k(own) !== own ? k(own) : k(`perm.${key}${suffix}`);
  };

  const load = useCallback(async () => {
    if (!orgId) return;
    try { setD(await rpc<Data>('permissions_admin', { p_org: orgId })); } catch (e) { setErr(friendlyError((e as Error).message, t)); }
  }, [orgId, t]);
  useLoadOnOpen(load);

  const setRole = async (role: string, key: string, value: boolean) => {
    setBusy(true); setErr('');
    try { await rpc('set_role_permission', { p_org: orgId, p_role: role, p_key: key, p_value: value }); await load(); }
    catch (e) { setErr(friendlyError((e as Error).message, t)); }
    finally { setBusy(false); }
  };
  const setUser = async (membership: string, key: string, value: boolean | null) => {
    setBusy(true); setErr('');
    try { await rpc('set_user_permission', { p_membership: membership, p_key: key, p_value: value }); await load(); }
    catch (e) { setErr(friendlyError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  const [limits, setLimits] = useState<Record<string, Record<string, number>>>({});
  useEffect(() => {
    if (orgId && !manager) rpc<{ roles: Record<string, Record<string, number>> }>('limits_admin', { p_org: orgId }).then((r) => setLimits(r?.roles ?? {})).catch(() => undefined);
  }, [orgId, manager]);
  // Servicios del restaurante (encendidos o apagados por el administrador)
  const [roleLimit, setRoleLimit] = useState<{ role: string; max: number | null; used: string[] | null } | null>(null); // el plan no deja activar Repartidor
  // Info de permisos: cada rubro con sus propias medidas y reglas (cobranza en calle, restaurante)
  const street = cobranza || modules.includes('field_collection');
  const food = modules.includes('restaurant');
  // Tienda sin restaurante: el único servicio que se enciende aquí es el Delivery
  const storeDelivery = !food && (modules.includes('retail') || modules.includes('transport'));
  const infoKeys: DictKey[] = [
    ...(street ? (['perm.info.r1', 'perm.info.r2', 'perm.info.r3', 'perm.info.r4', 'perm.info.r5'] as DictKey[]) : []),
    ...(food ? (['perm.infoRest.r1', 'perm.infoRest.r2', 'perm.infoRest.r3', 'perm.infoRest.r4', 'perm.infoRest.r5', 'perm.infoRest.r6'] as DictKey[]) : []),
  ];
  // Rol Repartidor: se activa al encender Delivery; si el plan no lo permite, se avisa por qué y se ofrece mejorar el plan
  const activateDriver = async () => {
    try { await rpc('org_add_team_role', { p_org: orgId, p_role: 'delivery' }); setRoleLimit(null); }
    catch (e) {
      const lim = roleLimitOf((e as Error).message);
      if (lim !== undefined) setRoleLimit({ role: 'delivery', ...lim }); else setErr(friendlyError((e as Error).message, t));
    }
    await refreshTeamRoles();
  };
  const setService = async (k: keyof Services, v: boolean) => {
    setBusy(true); setErr('');
    try {
      publishServices(await rpc<Services>('set_org_service', { p_org: orgId, p_key: k, p_on: v }));
      // Al encender Delivery se activa el rol Repartidor (si el plan lo permite) y aparecen sus permisos
      if (k === 'delivery' && v && teamRoles.length > 0 && !teamRoles.includes('delivery')) await activateDriver();
    }
    catch (e) { setErr(friendlyError((e as Error).message, t)); }
    finally { setBusy(false); }
  };
  const setOrgCredit = async (v: boolean) => {
    setBusy(true); setErr('');
    try { const on = await rpc<boolean>('set_org_credit', { p_org: orgId, p_on: v }); publishCredit(on); }
    catch (e) { setErr(friendlyError((e as Error).message, t)); }
    finally { setBusy(false); }
  };
  // Facturación por empresa: apagada de inicio; sin ella, cada venta y cobro lleva su recibo con número propio
  const [invoicing, setInvoicing] = useState<{ id: string; name: string; on: boolean }[] | null>(null);
  useEffect(() => {
    if (orgId && !manager) rpc<{ id: string; name: string; on: boolean }[]>('company_invoicing', { p_org: orgId }).then((r) => setInvoicing(r ?? [])).catch(() => setInvoicing(null));
  }, [orgId, manager]);
  const setCompanyInvoicing = async (company: string, v: boolean) => {
    setBusy(true); setErr('');
    try { setInvoicing(await rpc<{ id: string; name: string; on: boolean }[]>('set_company_invoicing', { p_company: company, p_on: v })); }
    catch (e) { setErr(friendlyError((e as Error).message, t)); }
    finally { setBusy(false); }
  };
  // Servicio técnico: equipos no retirados, por empresa: cada cuántos días avisar, plazo de retiro, días de gracia tras el aviso final
  // y almacenaje por día (vacío = sin aviso / sin plazo / sin gracia / sin almacenaje)
  type UncField = 'notice_days' | 'limit_days' | 'final_days' | 'storage_fee';
  type Unclaimed = { id: string; name: string; currency: string } & Record<UncField, number | null>;
  const [unclaimed, setUnclaimed] = useState<Unclaimed[] | null>(null);
  useEffect(() => {
    if (orgId && !manager && perfilT.equipos) rpc<Unclaimed[]>('company_unclaimed', { p_org: orgId }).then((r) => setUnclaimed(r ?? [])).catch(() => setUnclaimed(null));
  }, [orgId, manager, perfilT.equipos]);
  const saveUnclaimed = async (c: Unclaimed, field: UncField, v: string) => {
    const n = v.trim() === '' ? null : field === 'storage_fee' ? parseAmount(v) : Number(v);
    if (n === c[field] || Number.isNaN(n)) return;
    const next = { ...c, [field]: n };
    setBusy(true); setErr('');
    try {
      setUnclaimed(await rpc<Unclaimed[]>('set_company_unclaimed', { p_company: c.id, p_notice_days: next.notice_days, p_limit_days: next.limit_days,
        p_final_days: next.final_days, p_storage_fee: next.storage_fee }));
    }
    catch (e) { setErr(woError((e as Error).message, t)); }
    finally { setBusy(false); }
  };
  const saveLimit = async (role: string, v: string) => {
    const n = parsePercent(v);
    setBusy(true); setErr('');
    try { await rpc('set_role_limit', { p_org: orgId, p_role: role, p_key: 'discount_pct', p_value: n }); setLimits({ ...limits, [role]: { ...(limits[role] ?? {}), discount_pct: n } }); }
    catch (e) { setErr(friendlyError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  const users = useMemo(() => (d?.users ?? []).filter((u) => d?.offered?.[u.role] && (!manager || u.role === 'collector' || u.role === 'supervisor')), [d, manager]);

  return (
    <div className="space-y-5">
      <div className="min-w-0">
        <h1 className="text-xl font-extrabold sm:text-2xl">🔐 {t('nav.permissions')}</h1>
        <p className={`text-sm ${ui.muted}`}>{t('perm.subtitle')}</p>
        {infoKeys.length > 0 && <button type="button" onClick={() => setInfo((v) => !v)} aria-expanded={info} className={`${ui.btnGhost} mt-3 !py-2 text-sm`}>ℹ️ {t('perm.info.btn')}</button>}
      </div>
      {info && infoKeys.length > 0 && (
        <Card className="!p-0 overflow-hidden">
          <h2 className="border-b border-slate-200 p-4 font-bold dark:border-slate-800">{t('perm.info.title')}</h2>
          <ul className="divide-y divide-slate-200 text-sm dark:divide-slate-800">
            {infoKeys.map((k) => <li key={k} className="p-4">{t(k)}</li>)}
          </ul>
        </Card>
      )}
      {err && <p className="rounded-xl border border-red-300 bg-red-50 p-3 text-sm font-semibold text-red-700 dark:border-red-500/30 dark:bg-red-500/10 dark:text-red-400">{err}</p>}

      {!d ? <Loading list /> : (
        <>
          {/* Ventas a crédito del negocio */}
          {!cobranza && !manager && credit !== null && <Card>
            <div className="flex items-start justify-between gap-3">
              <div className="min-w-0">
                <h2 className="font-bold">💳 {t('credit.title')}</h2>
                <p className={`text-xs ${ui.muted}`}>{t('credit.hint')}</p>
              </div>
              <Toggle on={credit} disabled={busy} label={t('credit.title')} onChange={setOrgCredit} />
            </div>
          </Card>}

          {/* Facturación: cada empresa decide si la activa */}
          {!manager && invoicing && invoicing.length > 0 && <Card className="space-y-3">
            <div>
              <h2 className="font-bold">🧾 {t('svc.invoicing')}</h2>
              <p className={`text-xs ${ui.muted}`}>{t('svc.invoicingHint')}</p>
            </div>
            <ul className="divide-y divide-slate-200 dark:divide-slate-800">
              {invoicing.map((c) => (
                <li key={c.id} className="flex items-center justify-between gap-3 py-2.5">
                  <span className="min-w-0 truncate text-sm font-semibold">{c.name}</span>
                  <Toggle on={c.on} disabled={busy} label={`${t('svc.invoicing')} · ${c.name}`} onChange={(v) => setCompanyInvoicing(c.id, v)} />
                </li>
              ))}
            </ul>
          </Card>}

          {/* Servicio técnico: equipos no retirados (aviso y plazo de retiro de cada empresa) */}
          {!manager && unclaimed && unclaimed.length > 0 && <Card className="space-y-3">
            <div>
              <h2 className="font-bold">📦 {t('unc.title')}</h2>
              <p className={`text-xs ${ui.muted}`}>{t('unc.hint')}</p>
            </div>
            <ul className="divide-y divide-slate-200 dark:divide-slate-800">
              {unclaimed.map((c) => (
                <li key={c.id} className="space-y-2 py-2.5">
                  {unclaimed.length > 1 && <p className="truncate text-sm font-semibold">{c.name}</p>}
                  <div className="grid grid-cols-2 gap-2">
                    {(['notice_days', 'limit_days', 'final_days', 'storage_fee'] as const).map((f) => (
                      <label key={f} className="flex items-center justify-between gap-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
                        <span className="text-xs font-semibold">{f === 'storage_fee' ? t('unc.storageFee', { currency: c.currency }) : t(UNC_LABEL[f])}</span>
                        <input key={`${c.id}-${f}-${c[f] ?? ''}`} inputMode={f === 'storage_fee' ? 'decimal' : 'numeric'} maxLength={f === 'storage_fee' ? 8 : 3}
                          defaultValue={c[f] ?? ''} disabled={busy}
                          onChange={(e) => { if (f !== 'storage_fee') e.target.value = e.target.value.replace(/\D/g, ''); }}
                          onBlur={(e) => saveUnclaimed(c, f, e.target.value)}
                          className={`${ui.input} !w-20 text-right`} aria-label={f === 'storage_fee' ? t('unc.storageFee', { currency: c.currency }) : t(UNC_LABEL[f])} />
                      </label>
                    ))}
                  </div>
                </li>
              ))}
            </ul>
          </Card>}

          {/* Servicios del restaurante; en la tienda, solo el Delivery (cada tienda decide si lo ofrece) */}
          {!cobranza && !manager && (food || storeDelivery) && services && <Card className="space-y-3">
            <div>
              <h2 className="font-bold">{storeDelivery ? `🛵 ${t('dl.setupTitle')}` : `🍽️ ${t('svc.title')}`}</h2>
              <p className={`text-xs ${ui.muted}`}>{t('svc.hint')}</p>
            </div>
            <ul className="divide-y divide-slate-200 dark:divide-slate-800">
              {SERVICE_KEYS.filter((k) => (storeDelivery ? k === 'delivery' : categories.includes('lodging') ? k !== 'delivery' : k !== 'room_service')).map((k) => (
                <li key={k} className="flex items-center justify-between gap-3 py-2.5">
                  <span className="min-w-0 text-sm font-semibold">{t(`svc.${k}` as DictKey)}</span>
                  <Toggle on={services[k]} disabled={busy} label={t(`svc.${k}` as DictKey)} onChange={(v) => setService(k, v)} />
                </li>
              ))}
            </ul>
            {services.delivery && teamRoles.length > 0 && !teamRoles.includes('delivery') && !roleLimit && (
              <button type="button" disabled={busy} onClick={async () => { setBusy(true); try { await activateDriver(); } finally { setBusy(false); } }}
                className={`${ui.btnGhost} w-full !py-2 text-sm`}>🛵 {t('svc.activateDriver')}</button>
            )}
            {roleLimit && <RoleLimitNotice role={roleLimit.role} max={roleLimit.max} active={roleLimit.used ?? teamRoles} plan={overview?.org.plan_name ?? ''} onClose={() => setRoleLimit(null)} />}
          </Card>}

          {/* Topes */}
          {!cobranza && <Card>
            <h2 className="font-bold">🏷️ {t('lim.title')}</h2>
            <p className={`mb-3 text-xs ${ui.muted}`}>{t('lim.hint')}</p>
            <div className="grid gap-3 sm:grid-cols-3">
              {['cashier', 'vendor', 'waiter'].filter((role) => teamRoles.length === 0 || teamRoles.includes(role)).map((role) => (
                <label key={role} className="flex items-center justify-between gap-3 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
                  <span className="text-sm font-semibold">{k(`role.${role}`)}</span>
                  <span className="flex items-center gap-1">
                    <input key={`${role}-${limits[role]?.discount_pct ?? 0}`} inputMode="decimal" defaultValue={String(limits[role]?.discount_pct ?? 0)} disabled={busy}
                      onBlur={(e) => { if (Number(e.target.value) !== (limits[role]?.discount_pct ?? 0)) saveLimit(role, e.target.value); }}
                      className={`${ui.input} !w-20 text-right`} aria-label={`${k(`role.${role}`)} %`} />
                    <span className="font-semibold">%</span>
                  </span>
                </label>
              ))}
            </div>
          </Card>}

          {!cobranza && !manager && <CustomRoles keys={d.keys} />}

          {/* Por rol */}
          <div className="grid gap-4 desk:grid-cols-3">
            {Object.entries(d?.offered ?? {}).filter(([role]) => mgrRole(role) && roleAvailable(role, modules) && (role !== 'delivery' || deliveryOn) && (teamRoles.length === 0 || teamRoles.includes(role) || role === 'manager' || (d?.users ?? []).some((u) => u.role === role)) && (!cobranza || role === 'supervisor' || role === 'collector' || (role === 'manager' && (d?.users ?? []).some((u) => u.role === 'manager')))).map(([role]) => { const keys = roleKeys(role, modules, d?.offered).filter((x) => keyOk(x) && !(cobranza && (role === 'supervisor' || role === 'manager') && !(role === 'manager' ? COBRANZA_MANAGER : COBRANZA_SUPERVISOR_ALL).includes(x))); return (
              <Card key={role}>
                <h2 className="font-bold">{k(`role.${role}`)}</h2>
                <p className={`mb-3 text-xs ${ui.muted}`}>{t('perm.roleHint')}</p>
                <ul className="space-y-3">
                  {keys.map((key) => (
                    <li key={key} className="flex items-start justify-between gap-3">
                      <div className="min-w-0">
                        <p className="text-sm font-semibold">{pk(role, key)}</p>
                        {pk(role, key, '.d') !== `perm.${key}.d` && <p className={`text-xs ${ui.muted}`}>{pk(role, key, '.d')}</p>}
                      </div>
                      <Toggle on={!!d.roles[role]?.[key]} disabled={busy} label={pk(role, key)} onChange={(v) => setRole(role, key, v)} />
                    </li>
                  ))}
                </ul>
              </Card>
            ); })}
          </div>

          {/* Por usuario (en cobranza se hace desde los ajustes de cada ruta) */}
          {!cobranza && <Card className="!p-0 overflow-hidden">
            <div className="border-b border-slate-200 p-4 dark:border-slate-800">
              <h2 className="font-bold">{t('perm.byUser')}</h2>
              <p className={`text-xs ${ui.muted}`}>{t('perm.byUserHint')}</p>
            </div>
            {users.length === 0 ? <p className={`p-5 text-sm ${ui.muted}`}>{t('perm.noUsers')}</p> : (
              <ul className="divide-y divide-slate-200 dark:divide-slate-800">
                {users.map((u) => {
                  const overrides = Object.keys(u.permissions ?? {}).filter((x) => roleKeys(u.role, modules, d?.offered).includes(x)).length;
                  return (
                    <li key={u.membership_id}>
                      <button type="button" onClick={() => setOpen(open === u.membership_id ? null : u.membership_id)}
                        className="flex w-full items-center gap-3 p-4 text-start hover:bg-slate-50 cursor-pointer dark:hover:bg-slate-800/50">
                        <div className="min-w-0 flex-1">
                          <p className="truncate font-semibold">{u.name}</p>
                          <p className={`truncate text-xs ${ui.muted}`}>{k(`role.${u.role}`)}{u.branch ? ` · ${u.branch}` : ''}</p>
                        </div>
                        {overrides > 0 && <span className="shrink-0 rounded-md bg-amber-100 px-2 py-0.5 text-[11px] font-bold text-amber-700 dark:bg-amber-500/15 dark:text-amber-300">{t('perm.customN', { n: overrides })}</span>}
                        <span className={ui.muted}>{open === u.membership_id ? <IconChevronUp className={EN_LINEA} /> : <IconChevronDown className={EN_LINEA} />}</span>
                      </button>
                      {open === u.membership_id && (
                        <ul className="space-y-3 px-4 pb-4">
                          {roleKeys(u.role, modules, d?.offered).filter((x) => keyOk(x)).map((key) => {
                            const own = u.permissions?.[key];
                            const inherited = !!d.roles[u.role]?.[key];
                            const val = own === undefined ? 'inherit' : own ? 'yes' : 'no';
                            return (
                              <li key={key} className="flex flex-col gap-2 sm:flex-row sm:items-center sm:justify-between">
                                <div className="min-w-0">
                                  <p className="text-sm font-semibold">{pk(u.role, key)}</p>
                                  <p className={`text-xs ${ui.muted}`}>{t('perm.roleSays', { v: inherited ? t('perm.yes') : t('perm.no') })}</p>
                                </div>
                                <div className="grid shrink-0 grid-cols-3 gap-1 rounded-xl border border-slate-300 p-1 dark:border-slate-700">
                                  {([['inherit', t('perm.inherit')], ['yes', t('perm.yes')], ['no', t('perm.no')]] as const).map(([opt, label]) => (
                                    <button key={opt} type="button" disabled={busy}
                                      onClick={() => setUser(u.membership_id, key, opt === 'inherit' ? null : opt === 'yes')}
                                      className={`rounded-lg px-3 py-1 text-xs font-semibold cursor-pointer ${val === opt ? 'bg-blue-600 text-white' : ''}`}>
                                      {label}
                                    </button>
                                  ))}
                                </div>
                              </li>
                            );
                          })}
                        </ul>
                      )}
                    </li>
                  );
                })}
              </ul>
            )}
          </Card>}
        </>
      )}
    </div>
  );
}
