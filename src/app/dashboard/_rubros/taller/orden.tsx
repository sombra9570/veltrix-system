'use client';
// Taller: una orden de trabajo. Cada bloque aparece solo si la persona tiene el permiso de esa acción.
import { useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { parseAmount } from '../../_nucleo/datos/format';
import { WorkshopFiles } from '../../_nucleo/ventas/sale-files';
import { IconClose } from '../../../icons';
import { useAlCambiar } from '../../../../lib/hooks';
import { hasKm, pill, statusLabel, woError, type Detail, type Perms, type Status, type Tech } from './tipos';

type Product = { id: string; name: string; price: number; stock: number | null; type: string };
type Visit = { id: string; status: Status; received_at: string; problem: string; diagnosis: string | null; odometer: number | null; total: number | null };

export function OrderDetail({ d, technicians, perms, branchId, fmt, onClose, onChanged, flash }: {
  d: Detail; technicians: Tech[]; perms: Perms; branchId: string; fmt: (n: number) => string;
  onClose: () => void; onChanged: () => Promise<void>; flash: (ok: boolean, text: string) => void;
}) {
  const { t, lang } = useT();
  const [diag, setDiag] = useState(d.diagnosis ?? '');
  const [busy, setBusy] = useState(false);
  const dt = (s: string) => new Date(s).toLocaleString(lang, { dateStyle: 'short', timeStyle: 'short' });
  // Llegó la orden actualizada del servidor: se muestra su diagnóstico
  useAlCambiar([d], () => setDiag(d.diagnosis ?? ''));

  const call = async (fn: string, args: Record<string, unknown>, ok?: string) => {
    setBusy(true);
    try { await rpc(fn, args); if (ok) flash(true, ok); await onChanged(); return true; }
    catch (err) { flash(false, woError((err as Error).message, t)); return false; }
    finally { setBusy(false); }
  };

  const a = d.asset;
  const open = !['delivered', 'cancelled'].includes(d.status);
  const editable = open && !d.invoiced;
  const quoting = ['received', 'diagnosing', 'waiting_approval'].includes(d.status);
  const what = a ? [t(`shop.k.${a.kind}` as DictKey), a.brand, a.model, a.identifier].filter(Boolean).join(' · ') : '';
  const phone = (d.customer.phone ?? '').replace(/\D/g, '');
  const wa = (text: string) => window.open(`https://wa.me/${phone}?text=${encodeURIComponent(text)}`, '_blank', 'noopener');

  // Estado de la orden por WhatsApp
  const statusText = () => {
    const L: string[] = [`*${t('shop.waTitle')}* · ${t('rc.no')} ${d.id.slice(0, 8).toUpperCase()}`, t('shop.waHello', { name: d.customer.name })];
    if (what) L.push(`🔧 ${what}`);
    L.push(`📌 ${t('shop.status')}: *${t(statusLabel(d.status))}*`);
    if (d.diagnosis) L.push(`📝 ${t('shop.diagnosis')}: ${d.diagnosis}`);
    if (d.promised_at && open && d.status !== 'done') L.push(`📅 ${t('shop.promisedAt', { date: dt(d.promised_at) })}`);
    if (d.status === 'done') L.push(`✅ ${t('shop.waReady')}`);
    return L.join('\n');
  };
  // Proforma: repuestos, mano de obra y total, para que el cliente apruebe
  const quoteText = () => {
    const L: string[] = [`*${t('shop.quote')}* · ${t('rc.no')} ${d.id.slice(0, 8).toUpperCase()}`, t('shop.waHello', { name: d.customer.name })];
    if (what) L.push(`🔧 ${what}`);
    if (d.diagnosis) L.push(`📝 ${t('shop.diagnosis')}: ${d.diagnosis}`);
    L.push('');
    for (const l of d.lines) L.push(`${Number(l.qty)} × ${l.description} — ${fmt(l.total)}`);
    L.push(`*${t('rc.total')}: ${fmt(d.total)}*`, '', `❓ ${t('shop.waApprove')}`);
    return L.join('\n');
  };
  // WhatsApp se abre al tocar (el celular no deja abrirlo después de esperar al servidor) y la orden queda esperando aprobación
  const sendQuote = () => { wa(quoteText()); void call('wo_quote_sent', { p_wo: d.id }, t('shop.quoteSentOk')); };

  return (
    <div className="space-y-4">
      {/* Vehículo, cliente y falla */}
      <Card className="space-y-3">
        <div className="flex items-start justify-between gap-3">
          <div className="min-w-0">
            <h2 className="truncate text-lg font-extrabold">{a ? [a.brand, a.model].filter(Boolean).join(' ') || t(`shop.k.${a.kind}` as DictKey) : d.customer.name}</h2>
            {a?.identifier && <p className="font-mono text-sm font-bold">{a.identifier}</p>}
            {a && (a.year || a.color) && <p className={`text-xs ${ui.muted}`}>{[a.year, a.color].filter(Boolean).join(' · ')}</p>}
            <p className={`text-sm ${ui.muted}`}>{d.customer.name}{d.customer.phone ? ` · ${d.customer.phone}` : ''}</p>
          </div>
          <div className="flex shrink-0 gap-2">
            {d.customer.phone && <a href={`tel:${d.customer.phone}`} className={`${ui.btnGhost} !px-3 !py-1.5 text-xs`}>📞</a>}
            {phone && <button type="button" onClick={() => wa(statusText())} title={t('shop.waSend')} aria-label={t('shop.waSend')} className={`${ui.btnGhost} !px-3 !py-1.5 text-xs`}>💬</button>}
            <button type="button" onClick={onClose} aria-label={t('pos.close')} className="grid h-8 w-8 place-items-center rounded-lg border border-slate-300 cursor-pointer dark:border-slate-700"><IconClose /></button>
          </div>
        </div>
        <span className={`inline-block rounded-full px-2.5 py-0.5 text-xs font-bold ${pill[d.status]}`}>{t(statusLabel(d.status))}</span>
        <p className="text-sm"><b>{t('shop.problem')}:</b> {d.problem}</p>
        <p className={`text-xs ${ui.muted}`}>
          {t('shop.receivedAt', { date: dt(d.received_at) })}
          {d.promised_at ? ` · ${t('shop.promisedAt', { date: dt(d.promised_at) })}` : ''}
          {d.odometer != null ? ` · ${t('shop.kmIn')}: ${d.odometer.toLocaleString(lang)}` : ''}
        </p>
        {a && a.visits > 0 && <History assetId={a.id} currentId={d.id} fmt={fmt} />}
      </Card>

      {/* Técnico y diagnóstico */}
      {(perms.assign || perms.diagnose || d.diagnosis) && (
        <Card className="space-y-3">
          {perms.assign && open ? (
            <div>
              <label className={ui.label}>{t('shop.technician')}</label>
              <select value={d.technician_id ?? ''} disabled={busy}
                onChange={(e) => call('wo_set_technician', { p_wo: d.id, p_technician: e.target.value || null }, t('shop.saved'))} className={ui.input}>
                <option value="">{t('shop.unassigned')}</option>
                {technicians.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
              </select>
            </div>
          ) : (
            <p className="text-sm"><b>{t('shop.technician')}:</b> {technicians.find((x) => x.id === d.technician_id)?.name ?? t('shop.unassigned')}</p>
          )}
          {perms.diagnose && open ? (
            <div>
              <label className={ui.label}>{t('shop.diagnosis')}</label>
              <textarea rows={3} value={diag} onChange={(e) => setDiag(e.target.value)} className={ui.input} />
              {diag !== (d.diagnosis ?? '') && (
                <button type="button" disabled={busy} onClick={() => call('wo_set_diagnosis', { p_wo: d.id, p_diagnosis: diag }, t('shop.saved'))} className={`${ui.btnPrimary} mt-2 w-full`}>{t('shop.saveDiag')}</button>
              )}
            </div>
          ) : d.diagnosis ? <p className="text-sm"><b>{t('shop.diagnosis')}:</b> {d.diagnosis}</p> : null}
        </Card>
      )}

      <WorkshopFiles woId={d.id} canEdit={open} />

      {/* Repuestos, mano de obra y total */}
      <Lines d={d} perms={perms} editable={editable} branchId={branchId} busy={busy} fmt={fmt} call={call} />

      {/* Proforma y aprobación del cliente */}
      {perms.quote && editable && quoting && d.lines.length > 0 && (
        <Approval d={d} busy={busy} fmt={fmt} dt={dt} onSendQuote={sendQuote} call={call} />
      )}
      {d.approved_at && (
        <p className={`text-xs ${ui.muted}`}>✅ {t('shop.approvedBy', { name: d.approved_by ?? '', date: dt(d.approved_at) })}{d.approval_note ? ` · ${d.approval_note}` : ''}</p>
      )}

      {/* Avance del trabajo */}
      {perms.progress && <Progress d={d} busy={busy} call={call} />}

      {/* Facturar, cobro y entrega */}
      <Closing d={d} perms={perms} busy={busy} fmt={fmt} dt={dt} call={call} />

      {/* Cancelar: solo antes de facturar */}
      {perms.cancel && editable && <CancelOrder busy={busy} onCancel={() => call('wo_cancel', { p_wo: d.id }, t('shop.cancelled'))} />}
    </div>
  );
}

type Call = (fn: string, args: Record<string, unknown>, ok?: string) => Promise<boolean>;

/** Historial de servicios del vehículo o equipo */
function History({ assetId, currentId, fmt }: { assetId: string; currentId: string; fmt: (n: number) => string }) {
  const { t, lang } = useT();
  const [list, setList] = useState<Visit[] | null>(null);
  const [show, setShow] = useState(false);
  useEffect(() => {
    if (!show || list) return;
    rpc<Visit[]>('wo_asset_history', { p_asset: assetId }).then((r) => setList((r ?? []).filter((v) => v.id !== currentId))).catch(() => setList([]));
  }, [show, list, assetId, currentId]);
  return (
    <div>
      <button type="button" onClick={() => setShow(!show)} className={`${ui.btnGhost} w-full !py-2 text-xs`}>🗂️ {t('shop.history')}</button>
      {show && (
        <ul className="mt-2 space-y-2 text-xs">
          {list === null ? <li className={ui.muted}>…</li> : list.length === 0 ? <li className={ui.muted}>{t('shop.noHistory')}</li> : list.map((v) => (
            <li key={v.id} className="rounded-lg bg-slate-50 p-2 dark:bg-slate-800/50">
              <p className="font-semibold">{new Date(v.received_at).toLocaleDateString(lang)}{v.odometer != null ? ` · ${v.odometer.toLocaleString(lang)} km` : ''}{v.total != null ? ` · ${fmt(v.total)}` : ''}</p>
              <p>{v.problem}</p>
              {v.diagnosis && <p className={ui.muted}>{v.diagnosis}</p>}
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}

function Lines({ d, perms, editable, branchId, busy, fmt, call }: {
  d: Detail; perms: Perms; editable: boolean; branchId: string; busy: boolean; fmt: (n: number) => string; call: Call;
}) {
  const { t } = useT();
  const [catalog, setCatalog] = useState<Product[]>([]);
  const [part, setPart] = useState('');
  const [partQty, setPartQty] = useState('1');
  const [partPrice, setPartPrice] = useState('');
  const [labor, setLabor] = useState('');
  const [laborPrice, setLaborPrice] = useState('');
  const [edit, setEdit] = useState<{ id: string; price: string } | null>(null);
  useEffect(() => {
    if (!editable || !perms.add_parts) return;
    rpc<Product[]>('pos_catalog', { p_branch: branchId }).then((c) => setCatalog(c ?? [])).catch(() => setCatalog([]));
  }, [branchId, editable, perms.add_parts]);
  const listPrice = catalog.find((p) => p.id === part)?.price;

  return (
    <Card className="space-y-3">
      <h3 className="font-bold">{t('shop.lines')}</h3>
      {d.lines.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('shop.noLines')}</p> : (
        <ul className="divide-y divide-slate-100 text-sm dark:divide-slate-800">
          {d.lines.map((l) => (
            <li key={l.id} className="flex items-center gap-2 py-2">
              <span>{l.kind === 'labor' ? '🛠️' : '🔩'}</span>
              <span className="min-w-0 flex-1 truncate">{Number(l.qty)} × {l.description}</span>
              {edit?.id === l.id ? (
                <span className="flex items-center gap-1">
                  <input inputMode="decimal" autoFocus value={edit.price} onChange={(e) => setEdit({ id: l.id, price: e.target.value })} className={`${ui.input} !w-24 !py-1`} />
                  <button type="button" disabled={busy || Number.isNaN(parseAmount(edit.price))}
                    onClick={async () => { if (await call('wo_set_line_price', { p_item: l.id, p_price: parseAmount(edit.price) })) setEdit(null); }}
                    className={`${ui.btnPrimary} !px-2 !py-1 text-xs`}>✓</button>
                </span>
              ) : (
                <button type="button" disabled={!(editable && perms.price)} onClick={() => setEdit({ id: l.id, price: String(Number(l.price)) })}
                  title={editable && perms.price ? t('shop.editPrice') : undefined} className="font-semibold disabled:cursor-default cursor-pointer">{fmt(l.total)}</button>
              )}
              {editable && perms.remove_line && <button type="button" disabled={busy} onClick={() => call('wo_remove_line', { p_item: l.id })} aria-label={t('shop.removeLine')} className={`text-xs ${ui.muted} hover:text-red-600 cursor-pointer`}><IconClose /></button>}
            </li>
          ))}
        </ul>
      )}

      {editable && (perms.add_parts || perms.add_labor) && (
        <div className="grid gap-3 border-t border-slate-200 pt-3 dark:border-slate-800">
          {perms.add_parts && (
            <div className="flex flex-wrap gap-2">
              <select value={part} onChange={(e) => { setPart(e.target.value); setPartPrice(''); }} className={`${ui.input} min-w-0 flex-1`}>
                <option value="">🔩 {t('shop.addPart')}</option>
                {catalog.map((p) => <option key={p.id} value={p.id}>{p.name} · {fmt(p.price)}{p.stock !== null ? ` (${Number(p.stock)})` : ''}</option>)}
              </select>
              <input inputMode="decimal" value={partQty} onChange={(e) => setPartQty(e.target.value)} aria-label={t('shop.qty')} className={`${ui.input} !w-16`} />
              {perms.price && part && <input inputMode="decimal" value={partPrice} onChange={(e) => setPartPrice(e.target.value)} placeholder={listPrice != null ? String(listPrice) : t('shop.price')} className={`${ui.input} !w-24`} />}
              <button type="button" disabled={!part || busy}
                onClick={async () => {
                  const price = perms.price && partPrice.trim() !== '' ? parseAmount(partPrice) : null;
                  if (await call('wo_add_line', { p_wo: d.id, p_product: part, p_description: null, p_qty: parseAmount(partQty) || 1, p_price: price })) { setPart(''); setPartQty('1'); setPartPrice(''); }
                }}
                className={`${ui.btnGhost} !px-3`}>+</button>
            </div>
          )}
          {perms.add_labor && (
            <div className="flex gap-2">
              <input value={labor} onChange={(e) => setLabor(e.target.value)} placeholder={`🛠️ ${t('shop.labor')}`} className={`${ui.input} min-w-0 flex-1`} />
              <input inputMode="decimal" value={laborPrice} onChange={(e) => setLaborPrice(e.target.value)} placeholder={t('shop.price')} className={`${ui.input} !w-24`} />
              <button type="button" disabled={!labor.trim() || Number.isNaN(parseAmount(laborPrice)) || busy}
                onClick={async () => { if (await call('wo_add_line', { p_wo: d.id, p_product: null, p_description: labor, p_qty: 1, p_price: parseAmount(laborPrice) })) { setLabor(''); setLaborPrice(''); } }}
                className={`${ui.btnGhost} !px-3`}>+</button>
            </div>
          )}
        </div>
      )}

      <div className="flex items-baseline justify-between border-t border-slate-200 pt-3 dark:border-slate-800">
        <span className="font-semibold">{t('pos.total')}</span>
        <span className="text-2xl font-extrabold">{fmt(d.total)}</span>
      </div>
    </Card>
  );
}

/** Proforma al cliente y anotación de lo que aprobó */
function Approval({ d, busy, fmt, dt, onSendQuote, call }: {
  d: Detail; busy: boolean; fmt: (n: number) => string; dt: (s: string) => string; onSendQuote: () => void; call: Call;
}) {
  const { t } = useT();
  const [open, setOpen] = useState(false);
  const [declined, setDeclined] = useState<string[]>([]);
  const [note, setNote] = useState('');
  const [parts, setParts] = useState(false);
  const approvedTotal = d.lines.filter((l) => !declined.includes(l.id)).reduce((s, l) => s + Number(l.total), 0);
  return (
    <Card className="space-y-3">
      <h3 className="font-bold">📄 {t('shop.approveTitle')}</h3>
      {d.quote_sent_at && <p className={`text-xs ${ui.muted}`}>{t('shop.quoteSentAt', { date: dt(d.quote_sent_at) })}</p>}
      {!open ? (
        <div className="grid gap-2 sm:grid-cols-2">
          {d.customer.phone && <button type="button" disabled={busy} onClick={onSendQuote} className={`${ui.btnGhost} w-full`}>💬 {t('shop.sendQuote')}</button>}
          <button type="button" disabled={busy} onClick={() => setOpen(true)} className={`${ui.btnPrimary} w-full`}>✅ {t('shop.approve')}</button>
        </div>
      ) : (
        <div className="space-y-3">
          <p className={`text-xs ${ui.muted}`}>{t('shop.approveHint')}</p>
          <ul className="space-y-1 text-sm">
            {d.lines.map((l) => (
              <li key={l.id}>
                <label className="flex items-center gap-2 cursor-pointer">
                  <input type="checkbox" checked={!declined.includes(l.id)} onChange={(e) => setDeclined((x) => (e.target.checked ? x.filter((y) => y !== l.id) : [...x, l.id]))} className="h-4 w-4" />
                  <span className={`min-w-0 flex-1 truncate ${declined.includes(l.id) ? 'line-through opacity-60' : ''}`}>{Number(l.qty)} × {l.description}</span>
                  <span className="font-semibold">{fmt(l.total)}</span>
                </label>
              </li>
            ))}
          </ul>
          <p className="text-right font-bold">{t('rc.total')}: {fmt(approvedTotal)}</p>
          <input value={note} onChange={(e) => setNote(e.target.value)} placeholder={t('shop.approveNote')} className={ui.input} />
          <label className="flex items-center gap-2 text-sm cursor-pointer">
            <input type="checkbox" checked={parts} onChange={(e) => setParts(e.target.checked)} className="h-4 w-4" /> {t('shop.needParts')}
          </label>
          <div className="grid grid-cols-2 gap-2">
            <button type="button" onClick={() => setOpen(false)} className={ui.btnGhost}>{t('prod.cancel')}</button>
            <button type="button" disabled={busy || declined.length === d.lines.length}
              onClick={async () => { if (await call('wo_approve', { p_wo: d.id, p_declined: declined, p_note: note, p_waiting_parts: parts }, t('shop.approvedOk'))) setOpen(false); }}
              className={ui.btnPrimary}>{t('shop.approveConfirm')}</button>
          </div>
        </div>
      )}
    </Card>
  );
}

/** Botones de avance según el estado: solo los pasos que corresponden */
function Progress({ d, busy, call }: { d: Detail; busy: boolean; call: Call }) {
  const { t } = useT();
  const steps: { to: Status; label: DictKey }[] =
    d.status === 'received' ? [{ to: 'diagnosing', label: 'shop.toDiagnosis' }]
    : d.status === 'waiting_parts' ? [{ to: 'in_progress', label: 'shop.start' }]
    : d.status === 'in_progress' ? [{ to: 'waiting_parts', label: 'shop.waitParts' }, { to: 'done', label: 'shop.finish' }]
    : d.status === 'done' && !d.invoiced ? [{ to: 'in_progress', label: 'shop.reopen' }]
    : [];
  if (steps.length === 0) return null;
  return (
    <div className={`grid gap-2 ${steps.length > 1 ? 'grid-cols-2' : ''}`}>
      {steps.map((s) => (
        <button key={s.to} type="button" disabled={busy} onClick={() => call('wo_set_status', { p_wo: d.id, p_status: s.to }, t('shop.saved'))}
          className={s.to === 'done' || (s.to === 'in_progress' && d.status === 'waiting_parts') ? `${ui.btnPrimary} py-3` : `${ui.btnGhost} py-3`}>
          {t(s.label)}
        </button>
      ))}
    </div>
  );
}

/** Facturar y enviar a caja, saldo por cobrar y entrega al cliente */
function Closing({ d, perms, busy, fmt, dt, call }: {
  d: Detail; perms: Perms; busy: boolean; fmt: (n: number) => string; dt: (s: string) => string; call: Call;
}) {
  const { t, lang } = useT();
  const [km, setKm] = useState('');
  const [warranty, setWarranty] = useState(String(d.warranty_days || ''));
  const kmOut = km.trim() === '' ? null : Math.round(parseAmount(km));
  const kmBad = kmOut !== null && (Number.isNaN(kmOut) || kmOut < 0 || (d.odometer != null && kmOut < d.odometer));
  const days = warranty.trim() === '' ? null : Math.round(parseAmount(warranty));

  if (d.status === 'delivered') {
    return (
      <Card className="space-y-1 text-center">
        <p className="font-semibold text-emerald-600 dark:text-emerald-400">✅ {t('shop.s.delivered')}{d.delivered_at ? ` · ${dt(d.delivered_at)}` : ''}</p>
        {d.odometer_out != null && <p className={`text-xs ${ui.muted}`}>{t('shop.kmOut')}: {d.odometer_out.toLocaleString(lang)}</p>}
        {d.warranty_days > 0 && d.delivered_at && (
          <p className={`text-xs ${ui.muted}`}>{t('shop.warrantyUntil', { date: new Date(new Date(d.delivered_at).getTime() + d.warranty_days * 864e5).toLocaleDateString(lang) })}</p>
        )}
      </Card>
    );
  }
  if (d.status === 'cancelled') return null;
  if (!d.invoiced) {
    return perms.invoice && d.status === 'done' ? (
      <button type="button" disabled={busy || d.lines.length === 0} onClick={() => call('wo_invoice', { p_wo: d.id }, t('shop.invoiced'))} className={`${ui.btnPrimary} w-full py-3`}>
        🧾 {t('shop.invoice')}
      </button>
    ) : null;
  }
  const canDeliver = perms.deliver && d.status === 'done' && (d.paid || perms.deliver_unpaid);
  if (d.paid && !canDeliver) return null;
  return (
    <Card className="space-y-3">
      {!d.paid && <p className="text-center text-sm font-semibold text-amber-700 dark:text-amber-300">🧾 {t('shop.waitingPayment')}{d.due != null ? ` · ${fmt(d.due)}` : ''}</p>}
      {canDeliver && <>
        <h3 className="font-bold">🚗 {t('shop.deliver')}</h3>
        <WorkshopFiles woId={d.id} canEdit stage="out" />
        <div className="grid gap-3 sm:grid-cols-2">
          {hasKm(d.asset?.kind) && (
            <div>
              <label className={ui.label}>{t('shop.kmOut')}</label>
              <input inputMode="numeric" value={km} onChange={(e) => setKm(e.target.value)} placeholder={d.odometer != null ? String(d.odometer) : ''} className={ui.input} />
              {kmBad && <p className="mt-1 text-xs font-semibold text-red-600 dark:text-red-400">{t('shop.e.km')}</p>}
            </div>
          )}
          <div>
            <label className={ui.label}>{t('shop.warranty')}</label>
            <input inputMode="numeric" value={warranty} onChange={(e) => setWarranty(e.target.value.replace(/\D/g, ''))} className={ui.input} />
          </div>
        </div>
        <button type="button" disabled={busy || kmBad} onClick={() => call('wo_deliver', { p_wo: d.id, p_odometer_out: kmOut, p_warranty_days: days }, t('shop.deliveredOk'))}
          className={`${ui.btnPrimary} w-full py-3`}>
          🚗 {d.paid ? t('shop.deliver') : t('shop.deliverUnpaid')}
        </button>
      </>}
    </Card>
  );
}

function CancelOrder({ busy, onCancel }: { busy: boolean; onCancel: () => void }) {
  const { t } = useT();
  const [ask, setAsk] = useState(false);
  return ask ? (
    <Card className="space-y-2">
      <p className="text-sm font-semibold text-red-700 dark:text-red-300">{t('shop.cancelAsk')}</p>
      <div className="grid grid-cols-2 gap-2">
        <button type="button" onClick={() => setAsk(false)} className={ui.btnGhost}>{t('prod.cancel')}</button>
        <button type="button" disabled={busy} onClick={onCancel} className="rounded-xl bg-red-600 px-3 py-2 text-sm font-bold text-white cursor-pointer disabled:opacity-50">{t('shop.cancelOrder')}</button>
      </div>
    </Card>
  ) : (
    <button type="button" onClick={() => setAsk(true)} className={`w-full text-center text-sm font-semibold text-red-600 cursor-pointer dark:text-red-400`}>{t('shop.cancelOrder')}</button>
  );
}
