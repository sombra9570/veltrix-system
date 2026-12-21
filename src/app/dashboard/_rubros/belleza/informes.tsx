'use client';
// Belleza: avisos de a quién escribirle hoy por WhatsApp (permiso "Ver avisos"): citas de mañana para confirmar, quienes
// no vinieron, quienes ya deberían volver según el servicio, clientes que no vuelven y la lista de espera con lugar libre;
// comisiones de cada profesional por servicios, productos y propinas, y su pago (permisos "Ver comisiones" y "Pagar
// comisiones"); el informe de citas, ventas, ausencias, clientes que vuelven y ocupación (permiso "Informes"); y las
// tarjetas de regalo vendidas (permiso "Vender tarjetas de regalo").
import { useCallback, useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { Loading } from '../../_nucleo/interfaz/fit';
import { parseAmount, whatsappLink } from '../../_nucleo/datos/format';
import { plusDays } from '../../_nucleo/datos/fechas';
import { firstName, slError, type Alert, type AlertKind, type Commissions, type GiftCard, type Report, type ScreenProps } from './tipos';

const ALERT_KINDS: AlertKind[] = ['waitlist', 'tomorrow', 'no_show', 'rebook', 'inactive'];

export function InformeBelleza({ branch, onOpen, onChanged, flash, fmt, soloLectura }: ScreenProps & { onOpen: (id: string) => void }) {
  const { t } = useT();
  const p = branch.perms;
  const [from, setFrom] = useState(plusDays(branch.today, -29));
  const [to, setTo] = useState(branch.today);
  const key = `${branch.id}|${from}|${to}`;
  const [rep, setRep] = useState<{ key: string; data: Report | null; err: string } | null>(null);
  const [comm, setComm] = useState<{ key: string; data: Commissions | null } | null>(null);
  const [alerts, setAlerts] = useState<Alert[] | null>(null);
  const [kind, setKind] = useState<AlertKind | ''>('');
  const [gifts, setGifts] = useState<GiftCard[] | null>(null);
  const [pay, setPay] = useState<{ staff: string; amount: string; cash: boolean } | null>(null);
  const [detail, setDetail] = useState(false);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    if (!p['salon.reports']) return;
    rpc<Report>('sl_report', { p_branch: branch.id, p_from: from, p_to: to })
      .then((data) => setRep({ key, data, err: '' }))
      .catch((e) => setRep({ key, data: null, err: slError((e as Error).message, t) }));
  }, [branch.id, from, to, key, t, p]);
  const loadComm = useCallback(() => {
    if (!p['salon.commissions']) return;
    rpc<Commissions>('sl_commissions_get', { p_branch: branch.id, p_from: from, p_to: to })
      .then((data) => setComm({ key, data })).catch(() => setComm({ key, data: null }));
  }, [branch.id, from, to, key, p]);
  useEffect(() => { loadComm(); }, [loadComm]);
  useEffect(() => {
    if (!p['salon.alerts']) return;
    rpc<Alert[]>('sl_alerts', { p_branch: branch.id }).then((a) => setAlerts(a ?? [])).catch(() => setAlerts([]));
  }, [branch.id, p]);
  useEffect(() => {
    if (!p['salon.gift_cards']) return;
    rpc<GiftCard[]>('sl_gift_cards_list', { p_branch: branch.id }).then((g) => setGifts(g ?? [])).catch(() => setGifts([]));
  }, [branch.id, p]);

  // Mensaje de WhatsApp listo para cada aviso; al abrirlo queda como atendido (la lista de espera se atiende agendando)
  const alertText = (a: Alert) => t(`sl.al.msg.${a.kind}` as DictKey, { name: firstName(a.name), company: branch.company, date: a.date ?? '', time: a.time ?? '', service: a.detail ?? '' });
  const alertInfo = (a: Alert) => [a.date ? (a.kind === 'inactive' || a.kind === 'rebook' ? t('sl.lastVisit', { date: a.date }) : `${a.date}${a.time ? ` ${a.time}` : ''}`) : '', a.detail].filter(Boolean).join(' · ');
  const alertDone = (a: Alert) => {
    if (a.kind === 'waitlist') return;
    rpc('sl_alert_done', { p_branch: branch.id, p_kind: a.kind, p_customer: a.customer_id, p_appointment: a.appointment_id ?? null })
      .then(() => setAlerts((list) => (list ?? []).filter((x) => !(x.kind === a.kind && x.customer_id === a.customer_id && x.appointment_id === a.appointment_id))))
      .catch((e) => flash(false, slError((e as Error).message, t)));
  };
  const shown = (alerts ?? []).filter((a) => !kind || a.kind === kind);

  const payNow = async () => {
    if (!pay) return;
    const n = parseAmount(pay.amount || '');
    if (Number.isNaN(n) || n <= 0) return flash(false, t('cash.invalidAmount'));
    setBusy(true);
    try {
      await rpc('sl_pay_commission', { p_branch: branch.id, p_user: pay.staff, p_from: from, p_to: to, p_amount: n, p_from_cash: pay.cash });
      flash(true, t('sl.commissionPaid')); setPay(null); loadComm(); onChanged();
    } catch (e) { flash(false, slError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  const r = rep?.key === key ? rep.data : undefined;
  const c = comm?.key === key ? comm.data : undefined;
  const tile = (label: string, value: string, hint?: string) => (
    <Card className="!p-3"><p className={`text-xs ${ui.muted}`}>{label}</p><p className="text-xl font-extrabold">{value}</p>{hint && <p className={`text-xs ${ui.muted}`}>{hint}</p>}</Card>
  );
  const pct = (a: number, b: number) => (b > 0 ? `${Math.round((a * 100) / b)} %` : '—');

  return (
    <div className="space-y-4">
      {p['salon.alerts'] && alerts !== null && (
        <Card className="space-y-2">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <h3 className="font-bold">🔔 {t('sl.alerts')}</h3>
            <select value={kind} aria-label={t('sl.alerts')} onChange={(e) => setKind(e.target.value as AlertKind | '')} className={`${ui.input} !w-auto`}>
              <option value="">{t('sl.al.all')}</option>
              {ALERT_KINDS.map((k) => <option key={k} value={k}>{t(`sl.al.${k}` as DictKey)}</option>)}
            </select>
          </div>
          {shown.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('sl.al.none')}</p> : shown.map((a) => (
            <div key={`${a.kind}|${a.customer_id}|${a.appointment_id ?? a.waitlist_id ?? ''}`} className="flex items-center justify-between gap-2 text-sm">
              <button type="button" onClick={() => onOpen(a.customer_id)} className="min-w-0 text-left">
                <span className="block truncate"><b>{a.name}</b> · {t(`sl.al.${a.kind}` as DictKey)}</span>
                <span className={`block text-xs ${ui.muted}`}>{alertInfo(a)}</span>
              </button>
              <span className="flex shrink-0 items-center gap-2">
                {a.phone && !soloLectura && <a href={`${whatsappLink(a.phone)}?text=${encodeURIComponent(alertText(a))}`} target="_blank" rel="noreferrer" onClick={() => alertDone(a)} aria-label={t('sl.whatsapp')} className="text-lg">💬</a>}
                {a.kind !== 'waitlist' && !soloLectura && <button type="button" onClick={() => alertDone(a)} className={`${ui.btnGhost} !py-1 text-xs`}>{t('sl.al.done')}</button>}
              </span>
            </div>
          ))}
        </Card>
      )}

      {(p['salon.reports'] || p['salon.commissions']) && (
        <div className="flex flex-wrap items-end gap-2">
          <div><label className={ui.label}>{t('sl.fromDate')}</label><input type="date" value={from} max={to} onChange={(e) => e.target.value && setFrom(e.target.value)} className={ui.input} /></div>
          <div><label className={ui.label}>{t('sl.toDate')}</label><input type="date" value={to} min={from} onChange={(e) => e.target.value && setTo(e.target.value)} className={ui.input} /></div>
        </div>
      )}

      {p['salon.commissions'] && (c === undefined ? <Loading list /> : c && (
        <Card className="space-y-2">
          <h3 className="font-bold">💰 {t('sl.commissions')}</h3>
          {c.staff.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('sl.noCommissions')}</p> : c.staff.map((s) => {
            const left = Math.max(0, Number(s.total) - Number(s.paid));
            return (
              <div key={s.staff_id} className="space-y-2 text-sm">
                <div className="flex items-start justify-between gap-2">
                  <span className="min-w-0"><b>{s.name}</b>
                    <span className={`block text-xs ${ui.muted}`}>{[s.services != null ? `${t('sl.services')} ${fmt(s.services)}` : '', `${t('sl.productsSold')} ${fmt(s.products)}`, `${t('sl.tip')} ${fmt(s.tips)}`, `${t('sl.paid')} ${fmt(s.paid)}`].filter(Boolean).join(' · ')}</span></span>
                  <span className="shrink-0 text-right"><b>{fmt(s.total)}</b>{left > 0.004 && <span className="block text-xs text-amber-700 dark:text-amber-300">{t('sl.pending', { amount: fmt(left) })}</span>}</span>
                </div>
                {c.can_pay && !soloLectura && left > 0.004 && (pay?.staff === s.staff_id ? (
                  <div className="flex flex-wrap items-end gap-2 rounded-xl border border-slate-200 p-2 dark:border-slate-800">
                    <div><label className={ui.label}>{t('sl.amount')}</label><input inputMode="decimal" value={pay.amount} onChange={(e) => setPay({ ...pay, amount: e.target.value })} className={`${ui.input} !w-32`} /></div>
                    <label className="flex items-center gap-2 text-sm"><input type="checkbox" checked={pay.cash} onChange={(e) => setPay({ ...pay, cash: e.target.checked })} /> {t('sl.fromCash')}</label>
                    <button type="button" disabled={busy} onClick={() => void payNow()} className={ui.btnPrimary}>{busy ? t('common.wait') : t('sl.pay')}</button>
                    <button type="button" onClick={() => setPay(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
                  </div>
                ) : <button type="button" onClick={() => setPay({ staff: s.staff_id, amount: String(Math.round(left * 100) / 100), cash: false })} className={`${ui.btnGhost} !py-1 text-xs`}>{t('sl.payCommission')}</button>)}
              </div>
            );
          })}
          {c.rows.length > 0 && <button type="button" onClick={() => setDetail(!detail)} className={`${ui.btnGhost} !py-1 text-xs`}>{t(detail ? 'sl.hideDetail' : 'sl.showDetail')}</button>}
          {detail && (
            <div className="max-h-80 space-y-1 overflow-y-auto text-xs">
              {c.rows.map((x, k) => (
                <div key={k} className="flex justify-between gap-2">
                  <span className="min-w-0">{x.date} · {x.staff} · {t(`sl.ck.${x.kind}` as DictKey)} · {x.description}{x.client ? ` · ${x.client}` : ''}</span>
                  <span className="shrink-0">{x.kind === 'tip' ? '' : `${fmt(x.base)} × ${Number(x.pct)} % = `}<b>{fmt(x.amount)}</b></span>
                </div>
              ))}
            </div>
          )}
        </Card>
      ))}

      {p['salon.reports'] && (r === undefined ? <Loading list /> : r === null ? (
        <Card><p className="text-sm text-red-600 dark:text-red-400">{rep?.err}</p></Card>
      ) : (
        <div className="space-y-3">
          <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
            {tile(t('sl.r.appointments'), String(r.appointments.total), t('sl.r.done', { n: r.appointments.done }))}
            {tile(t('sl.r.noShows'), String(r.appointments.no_show), pct(r.appointments.no_show, r.appointments.total))}
            {tile(t('sl.r.cancelled'), String(r.appointments.cancelled), t('sl.r.late', { n: r.appointments.late_cancel }))}
            {tile(t('sl.r.tickets'), String(r.sales.tickets))}
            {r.sales.services != null && tile(t('sl.services'), fmt(r.sales.services))}
            {r.sales.products != null && tile(t('sl.productsSold'), fmt(r.sales.products))}
            {tile(t('sl.tip'), fmt(r.sales.tips))}
            {tile(t('sl.r.clients'), String(r.clients.total), t('sl.r.new', { n: r.clients.new }))}
            {tile(t('sl.r.rebooked'), pct(r.rebooked, r.clients.total))}
            {r.deposits_kept > 0 && tile(t('sl.r.depositsKept'), fmt(r.deposits_kept))}
            {r.packages_sold > 0 && tile(t('sl.r.packagesSold'), String(r.packages_sold))}
            {r.gift_cards.sold > 0 && tile(t('sl.giftCards'), fmt(r.gift_cards.sold_amount), t('sl.r.giftOutstanding', { amount: fmt(r.gift_cards.outstanding) }))}
          </div>
          {r.services.length > 0 && (
            <Card className="space-y-1">
              <h3 className="font-bold">{t('sl.r.topServices')}</h3>
              {r.services.map((s) => <div key={s.name} className="flex justify-between gap-2 text-sm"><span>{s.name} · {s.count}</span><span>{fmt(s.amount)}</span></div>)}
            </Card>
          )}
          {r.staff.length > 0 && (
            <Card className="space-y-1">
              <h3 className="font-bold">{t('sl.r.occupancy')}</h3>
              {r.staff.map((s) => <div key={s.name} className="flex justify-between gap-2 text-sm"><span>{s.name} · {t('sl.r.servicesN', { n: s.services })} · {fmt(s.amount)}</span><span>{pct(s.booked_min, s.available_min)}</span></div>)}
            </Card>
          )}
        </div>
      ))}

      {p['salon.gift_cards'] && gifts !== null && (
        <Card className="space-y-2">
          <h3 className="font-bold">🎁 {t('sl.giftCards')}</h3>
          {gifts.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('sl.noGiftCards')}</p> : gifts.map((g) => (
            <div key={g.id} className="flex items-center justify-between gap-2 text-sm">
              <span className="min-w-0"><b className="font-mono">{g.code}</b> · {g.buyer}{g.to_name ? ` → ${g.to_name}` : ''} · {t('sl.until', { date: g.expires_on })}
                {Number(g.balance_due) > 0.004 ? ` · ${t('sl.unpaid')}` : ''}</span>
              <span className="shrink-0">{fmt(g.balance)} / {fmt(g.amount)}</span>
            </div>
          ))}
        </Card>
      )}
    </div>
  );
}
