'use client';
// Taller: una orden de trabajo. Cada bloque aparece solo si la persona tiene el permiso de esa acción.
import { useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { dayLabel, parseAmount } from '../../_nucleo/datos/format';
import { WorkshopFiles } from '../../_nucleo/ventas/sale-files';
import { PaymentReceiptButtons } from '../../_nucleo/ventas/receipt-buttons';
import { IconClose } from '../../../icons';
import { useAhora, useAlCambiar } from '../../../../lib/hooks';
import { isoDay } from '../../_nucleo/interfaz/sheet';
import { hasKm, openWa, pill, publicLink, statusLabel, woError, type Call, type Detail, type Perms, type Status, type Tech } from './tipos';
import { PartsOrder } from './repuestos';
import { RepairFee, FunctionTests, StorageBox } from './servicio';
import { InternalNotes, LocationField } from './notas';
import { printLabel } from './etiqueta';
import type { PerfilTaller } from './perfil';
import { useCatalog } from './catalogo';
import { InspectionCard } from './inspeccion';
import { PackagePicker } from './paquetes';
import { ChecklistFields, ChecklistSummary, type Reception } from './checklist';

type Visit = { id: string; status: Status; received_at: string; problem: string; diagnosis: string | null; odometer: number | null; total: number | null };

export function OrderDetail({ d, perfil, technicians, perms, branchId, fmt, onClose, onChanged, flash }: {
  d: Detail; perfil: PerfilTaller; technicians: Tech[]; perms: Perms; branchId: string; fmt: (n: number) => string;
  onClose: () => void; onChanged: () => Promise<void>; flash: (ok: boolean, text: string) => void;
}) {
  const { t, lang } = useT();
  const [diag, setDiag] = useState(d.diagnosis ?? '');
  const [busy, setBusy] = useState(false);
  const dt = (s: string) => new Date(s).toLocaleString(lang, { dateStyle: 'short', timeStyle: 'short' });
  // Llegó la orden actualizada del servidor: se muestra su diagnóstico
  useAlCambiar([d], () => setDiag(d.diagnosis ?? ''));

  const call: Call = async (fn, args, ok, onResult) => {
    setBusy(true);
    try { const r = await rpc(fn, args); onResult?.(r); if (ok) flash(true, ok); await onChanged(); return true; }
    catch (err) { flash(false, woError((err as Error).message, t)); return false; }
    finally { setBusy(false); }
  };

  const a = d.asset;
  const open = !['delivered', 'cancelled'].includes(d.status);
  // Mismas condiciones que la base (_wo_assert_lines_open): abierta, sin facturar y sin "no aprobó"
  const editable = open && !d.invoiced && !d.repair.declined;
  const quoting = ['received', 'diagnosing', 'waiting_approval'].includes(d.status);
  const what = a ? [t(`shop.k.${a.kind}` as DictKey), a.brand, a.model, a.identifier].filter(Boolean).join(' · ') : '';
  const phone = d.customer.phone?.trim() || null;
  const wa = (text: string) => openWa(phone, text);
  const link = publicLink(d.public_token);

  // Estado de la orden (o el que está por tomar: al marcar terminado sale el aviso de "listo para retirar")
  const statusText = (st: Status = d.status) => {
    const L: string[] = [`*${t('shop.waTitle')}* · ${t('rc.no')} ${d.id.slice(0, 8).toUpperCase()}`, t('shop.waHello', { name: d.customer.name })];
    if (what) L.push(`🔧 ${what}`);
    L.push(`📌 ${t('shop.status')}: *${t(statusLabel(st))}*`);
    if (d.diagnosis) L.push(`📝 ${t('shop.diagnosis')}: ${d.diagnosis}`);
    if (d.promised_at && open && st !== 'done') L.push(`📅 ${t('shop.promisedAt', { date: dt(d.promised_at) })}`);
    if (st === 'done') L.push(`✅ ${t('shop.waReady')}`);
    if (st === 'done' && d.repair.pickup_until) L.push(`📦 ${t('unc.until', { date: dayLabel(d.repair.pickup_until, lang) })}`);
    L.push('', `🔗 ${t('shop.waLink')} ${link}`);
    return L.join('\n');
  };
  // Proforma: repuestos, mano de obra y total, para que el cliente apruebe
  const quoteText = () => {
    const L: string[] = [`*${t('shop.quote')}* · ${t('rc.no')} ${d.id.slice(0, 8).toUpperCase()}`, t('shop.waHello', { name: d.customer.name })];
    if (what) L.push(`🔧 ${what}`);
    if (d.diagnosis) L.push(`📝 ${t('shop.diagnosis')}: ${d.diagnosis}`);
    L.push('');
    for (const l of d.lines) L.push(`${Number(l.qty)} × ${l.description} — ${fmt(l.total)}`);
    L.push(`*${t('rc.total')}: ${fmt(d.total)}*`, '', `❓ ${t('shop.waApprove')}`, `🔗 ${t('shop.waApproveLink')} ${link}`);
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
            {perms.label && <button type="button" onClick={() => void printLabel(d, t, lang)} title={t('lbl.print')} aria-label={t('lbl.print')} className={`${ui.btnGhost} !px-3 !py-1.5 text-xs`}>🏷️</button>}
            <a href={`${link}?imprimir=1`} target="_blank" rel="noopener" title={t('shop.print')} aria-label={t('shop.print')} className={`${ui.btnGhost} !px-3 !py-1.5 text-xs`}>🖨️</a>
            <button type="button" onClick={onClose} aria-label={t('pos.close')} className="grid h-8 w-8 place-items-center rounded-lg border border-slate-300 cursor-pointer dark:border-slate-700"><IconClose /></button>
          </div>
        </div>
        <div className="flex flex-wrap gap-2">
          <span className={`inline-block rounded-full px-2.5 py-0.5 text-xs font-bold ${pill[d.status]}`}>{t(statusLabel(d.status))}</span>
          {/* Servicio técnico: plazo de retiro del equipo terminado (lo fija la empresa) */}
          {d.repair.pickup_until && (
            <span className={`inline-block rounded-full px-2.5 py-0.5 text-xs font-bold ${d.repair.pickup_until < isoDay(new Date())
              ? 'bg-red-50 text-red-700 dark:bg-red-500/10 dark:text-red-300' : 'bg-blue-50 text-blue-700 dark:bg-blue-500/10 dark:text-blue-300'}`}>
              📦 {t(d.repair.pickup_until < isoDay(new Date()) ? 'unc.over' : 'unc.until', { date: dayLabel(d.repair.pickup_until, lang) })}
            </span>
          )}
          {d.warranty_of && <span className="inline-block rounded-full bg-amber-50 px-2.5 py-0.5 text-xs font-bold text-amber-700 dark:bg-amber-500/10 dark:text-amber-300">🛡️ {t('shop.warrantyOf', { date: d.warranty_of_at ? new Date(d.warranty_of_at).toLocaleDateString(lang) : '' })}</span>}
        </div>
        <p className="text-sm"><b>{t('shop.problem')}:</b> {d.problem}</p>
        <p className={`text-xs ${ui.muted}`}>
          {t('shop.receivedAt', { date: dt(d.received_at) })}
          {d.promised_at ? ` · ${t('shop.promisedAt', { date: dt(d.promised_at) })}` : ''}
          {d.odometer != null ? ` · ${t('shop.kmIn')}: ${d.odometer.toLocaleString(lang)}` : ''}
        </p>
        {a && a.visits > 0 && <History assetId={a.id} currentId={d.id} fmt={fmt} />}
        <Events d={d} dt={dt} />
      </Card>

      {/* Lo que se recibió: checklist, accesorios y clave del equipo */}
      <ReceptionCard d={d} canEdit={perms.create && open} busy={busy} call={call} />

      {/* Cobro de revisión y "el cliente no aprobó" */}
      <RepairFee d={d} perms={perms} busy={busy} fmt={fmt} call={call} />
      {perfil.equipos && <StorageBox d={d} perms={perms} busy={busy} fmt={fmt} call={call} />}

      {/* Servicio técnico: prueba de funciones antes y después de reparar */}
      {perfil.pruebas && <FunctionTests d={d} perms={perms} busy={busy} call={call} />}

      {/* Ubicación del equipo y notas internas del personal */}
      <LocationField d={d} perms={perms} busy={busy} call={call} />
      <InternalNotes d={d} perms={perms} busy={busy} call={call} />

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

      {/* Inspección por semáforo y trabajos recomendados de visitas anteriores */}
      {perfil.inspeccion && (perms.diagnose || d.inspection.length > 0 || d.recommended.length > 0) && (
        <InspectionCard d={d} perms={perms} open={open} editable={editable} busy={busy} fmt={fmt} call={call} />
      )}

      <WorkshopFiles woId={d.id} canEdit={open} onChanged={() => void onChanged()} />

      {/* Repuestos, mano de obra y total */}
      <Lines d={d} perfil={perfil} perms={perms} editable={editable} branchId={branchId} busy={busy} fmt={fmt} call={call} />

      {/* Repuestos pedidos al proveedor */}
      {(perms.parts_order || perms.parts_receive) && (open || d.parts.length > 0) && <PartsOrder d={d} branchId={branchId} perms={perms} open={open} busy={busy} call={call} />}

      {/* Adelanto del cliente: se cobra en caja y se descuenta al facturar */}
      {(d.advance > 0 || (perms.advance && editable && d.lines.length > 0)) && <Advance d={d} canTake={perms.advance && editable} busy={busy} fmt={fmt} call={call} />}

      {/* Proforma y aprobación del cliente */}
      {perms.quote && editable && quoting && d.lines.length > 0 && (
        <Approval d={d} busy={busy} fmt={fmt} dt={dt} onSendQuote={sendQuote} call={call} />
      )}
      {d.approved_at && (
        <p className={`text-xs ${ui.muted}`}>✅ {t('shop.approvedBy', { name: d.approved_by ?? t('shop.byCustomer'), date: dt(d.approved_at) })}{d.approval_note ? ` · ${d.approval_note}` : ''}</p>
      )}

      {/* Avance del trabajo */}
      {perms.progress && <Progress d={d} busy={busy} call={call} onReady={phone ? () => wa(statusText('done')) : undefined} />}

      {/* Facturar, cobro y entrega */}
      <Closing d={d} perms={perms} mantenimiento={perfil.mantenimiento} busy={busy} fmt={fmt} dt={dt} call={call} />

      {/* Cancelar: solo antes de facturar */}
      {perms.cancel && editable && <CancelOrder busy={busy} onCancel={() => call('wo_cancel', { p_wo: d.id }, t('shop.cancelled'))} />}
    </div>
  );
}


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

function Lines({ d, perfil, perms, editable, branchId, busy, fmt, call }: {
  d: Detail; perfil: PerfilTaller; perms: Perms; editable: boolean; branchId: string; busy: boolean; fmt: (n: number) => string; call: Call;
}) {
  const { t } = useT();
  const catalog = useCatalog(branchId, editable && perms.add_parts, d);
  const [part, setPart] = useState('');
  const [partQty, setPartQty] = useState('1');
  const [partPrice, setPartPrice] = useState('');
  const [labor, setLabor] = useState('');
  const [laborPrice, setLaborPrice] = useState('');
  const [edit, setEdit] = useState<{ id: string; price: string } | null>(null);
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
          {perms.add_parts && perms.add_labor && <PackagePicker woId={d.id} assetKey={`${d.asset?.brand ?? ''}|${d.asset?.model ?? ''}`} perfil={perfil} busy={busy} fmt={fmt} onPick={(id) => call('wo_add_package', { p_wo: d.id, p_package: id }, t(perfil.catalogo.agregado))} />}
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
      {/* Costo de los repuestos y margen: solo para quien ve costos */}
      {d.cost != null && d.lines.length > 0 && (
        <p className={`text-right text-xs ${ui.muted}`}>{t('shop.costMargin', { cost: fmt(d.cost), margin: fmt(Number(d.total) - Number(d.cost)) })}</p>
      )}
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
function Progress({ d, busy, call, onReady }: { d: Detail; busy: boolean; call: Call; onReady?: () => void }) {
  const { t } = useT();
  const steps: { to: Status; label: DictKey }[] =
    d.status === 'received' ? [{ to: 'diagnosing', label: 'shop.toDiagnosis' }]
    : d.status === 'waiting_parts' ? [{ to: 'in_progress', label: 'shop.start' }]
    : d.status === 'in_progress' ? [{ to: 'waiting_parts', label: 'shop.waitParts' }, { to: 'done', label: 'shop.finish' }]
    : d.status === 'done' && !d.invoiced ? [{ to: 'in_progress', label: 'shop.reopen' }]
    : [];
  const running = d.clock.some((c) => c.mine && c.running);
  if (steps.length === 0 && d.clock.length === 0) return null;
  return (
    <div className="space-y-2">
      {/* Reloj del técnico: horas trabajadas contra el tiempo estándar */}
      {(d.status === 'in_progress' || d.clock.length > 0) && (
        <Card className="flex items-center gap-3 !p-3">
          <div className="min-w-0 flex-1 text-sm">
            <p className="font-bold">⏱️ {t('shop.clock.hours', { h: Number(d.hours).toLocaleString() })}{d.std_hours ? <span className={`font-normal ${ui.muted}`}> · {t('shop.clock.std', { h: Number(d.std_hours).toLocaleString() })}</span> : null}</p>
            {d.clock.some((c) => c.running) && <p className={`truncate text-xs ${ui.muted}`}>{d.clock.filter((c) => c.running).map((c) => c.user).join(', ')} · {t('shop.clock.running')}</p>}
          </div>
          {d.status === 'in_progress' && (
            <button type="button" disabled={busy} onClick={() => call('wo_clock', { p_wo: d.id, p_on: !running })}
              className={`${running ? ui.btnGhost : ui.btnPrimary} shrink-0 !py-2 text-xs`}>{running ? `⏸ ${t('shop.clock.stop')}` : `▶ ${t('shop.clock.start')}`}</button>
          )}
        </Card>
      )}
      {steps.length > 0 && <div className={`grid gap-2 ${steps.length > 1 ? 'grid-cols-2' : ''}`}>
        {steps.map((s) => (
          <button key={s.to} type="button" disabled={busy}
            onClick={() => { if (s.to === 'done') onReady?.(); void call('wo_set_status', { p_wo: d.id, p_status: s.to }, t(s.to === 'done' && onReady ? 'shop.readySent' : 'shop.saved')); }}
            className={s.to === 'done' || (s.to === 'in_progress' && d.status === 'waiting_parts') ? `${ui.btnPrimary} py-3` : `${ui.btnGhost} py-3`}>
            {t(s.label)}
          </button>
        ))}
      </div>}
    </div>
  );
}

/** Facturar y enviar a caja, saldo por cobrar y entrega al cliente */
function Closing({ d, perms, mantenimiento, busy, fmt, dt, call }: {
  d: Detail; perms: Perms; mantenimiento: boolean; busy: boolean; fmt: (n: number) => string; dt: (s: string) => string; call: Call;
}) {
  const { t, lang } = useT();
  const [km, setKm] = useState('');
  const [warranty, setWarranty] = useState(String(d.warranty_days || ''));
  const kmOut = km.trim() === '' ? null : Math.round(parseAmount(km));
  const kmBad = kmOut !== null && (Number.isNaN(kmOut) || kmOut < 0 || (d.odometer != null && kmOut < d.odometer));
  const days = warranty.trim() === '' ? null : Math.round(parseAmount(warranty));
  // Próximo servicio: con fecha aparece en Recordatorios para avisarle al cliente (desde mañana)
  const ahora = useAhora();
  const [next, setNext] = useState({ date: '', km: '', note: '' });
  const nextKm = next.km.trim() === '' ? null : Math.round(parseAmount(next.km));
  const nextKmBad = nextKm !== null && (Number.isNaN(nextKm) || nextKm <= (kmOut ?? d.odometer ?? -1));
  // A crédito (empresas y flotas con cuenta aprobada): plazo en días
  const [creditDays, setCreditDays] = useState<number | null>(null);

  if (d.status === 'delivered') {
    return (
      <Card className="space-y-1 text-center">
        <p className="font-semibold text-emerald-600 dark:text-emerald-400">✅ {t('shop.s.delivered')}{d.delivered_at ? ` · ${dt(d.delivered_at)}` : ''}</p>
        {d.odometer_out != null && <p className={`text-xs ${ui.muted}`}>{t('shop.kmOut')}: {d.odometer_out.toLocaleString(lang)}</p>}
        {d.warranty_days > 0 && d.delivered_at && (
          <p className={`text-xs ${ui.muted}`}>{t('shop.warrantyUntil', { date: new Date(new Date(d.delivered_at).getTime() + d.warranty_days * 864e5).toLocaleDateString(lang) })}</p>
        )}
        {(d.next_service_date || d.next_service_km) && (
          <p className={`text-xs ${ui.muted}`}>🔔 {t('shop.nextService')}: {[d.next_service_date && new Date(`${d.next_service_date}T12:00`).toLocaleDateString(lang),
            d.next_service_km != null && `${d.next_service_km.toLocaleString(lang)} km`, d.next_service_note].filter(Boolean).join(' · ')}</p>
        )}
        {d.survey && <p className="text-sm">{'⭐'.repeat(d.survey.rating)}{d.survey.comment ? <span className={`text-xs ${ui.muted}`}> · {d.survey.comment}</span> : null}</p>}
      </Card>
    );
  }
  if (d.status === 'cancelled') return null;
  if (!d.invoiced) {
    if (!perms.invoice || d.status !== 'done') return null;
    return (
      <div className="space-y-2">
        {perms.invoice_credit && d.customer_credit && (
          <div className="flex flex-wrap items-center gap-2 text-sm">
            <span className="font-semibold">🏢 {t('shop.cr.title')}</span>
            {[null, 15, 30, 45, 60].map((n) => (
              <button key={n ?? 0} type="button" onClick={() => setCreditDays(n)}
                className={`rounded-full px-3 py-1 text-xs font-bold cursor-pointer ${creditDays === n ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
                {n === null ? t('shop.cr.cash') : t('shop.cr.days', { n })}
              </button>
            ))}
          </div>
        )}
        <button type="button" disabled={busy || d.lines.length === 0} onClick={() => call('wo_invoice', { p_wo: d.id, p_credit_days: creditDays }, t('shop.invoiced'))} className={`${ui.btnPrimary} w-full py-3`}>
          🧾 {creditDays ? t('shop.cr.invoice', { n: creditDays }) : t('shop.invoice')}
        </button>
      </div>
    );
  }
  // A crédito aprobado se entrega sin cobrar en caja; si espera aprobación del supervisor, todavía no
  const credited = d.credit && !d.credit_pending;
  const canDeliver = perms.deliver && d.status === 'done' && (d.paid || credited || perms.deliver_unpaid);
  if (d.paid && !canDeliver) return null;
  return (
    <Card className="space-y-3">
      {d.credit_pending && <p className="text-center text-sm font-semibold text-amber-700 dark:text-amber-300">🏢 {t('shop.e.creditPending')}</p>}
      {d.credit && !d.credit_pending && !d.paid && <p className="text-center text-sm font-semibold text-blue-700 dark:text-blue-300">🏢 {t('shop.cr.onAccount')}{d.due != null ? ` · ${fmt(d.due)}` : ''}</p>}
      {!d.credit && !d.paid && <p className="text-center text-sm font-semibold text-amber-700 dark:text-amber-300">🧾 {t('shop.waitingPayment')}{d.due != null ? ` · ${fmt(d.due)}` : ''}</p>}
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
        {/* Próximo servicio: mantenimiento de automotores (en servicio técnico no aplica) */}
        {mantenimiento && <fieldset className="grid gap-3 border-t border-slate-200 pt-3 sm:grid-cols-2 dark:border-slate-800">
          <legend className={`${ui.label} pt-3`}>🔔 {t('shop.nextService')}</legend>
          <div>
            <label className={ui.label}>{t('shop.nextDate')}</label>
            <input type="date" value={next.date} min={ahora ? isoDay(new Date(ahora + 864e5)) : undefined} onChange={(e) => setNext({ ...next, date: e.target.value })} className={ui.input} />
          </div>
          {hasKm(d.asset?.kind) && (
            <div>
              <label className={ui.label}>{t('shop.nextKm')}</label>
              <input inputMode="numeric" value={next.km} onChange={(e) => setNext({ ...next, km: e.target.value })} className={ui.input} />
              {nextKmBad && <p className="mt-1 text-xs font-semibold text-red-600 dark:text-red-400">{t('shop.e.km')}</p>}
            </div>
          )}
          <input value={next.note} onChange={(e) => setNext({ ...next, note: e.target.value })} maxLength={200} placeholder={t('shop.nextNote')} className={`${ui.input} sm:col-span-2`} />
        </fieldset>}
        <button type="button" disabled={busy || kmBad || nextKmBad}
          onClick={() => call('wo_deliver', { p_wo: d.id, p_odometer_out: kmOut, p_warranty_days: days, p_next_date: next.date || null, p_next_km: nextKm, p_next_note: next.note }, t('shop.deliveredOk'))}
          className={`${ui.btnPrimary} w-full py-3`}>
          🚗 {d.paid || credited ? t('shop.deliver') : t('shop.deliverUnpaid')}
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

/** Historial de estados: quién movió la orden y cuándo */
function Events({ d, dt }: { d: Detail; dt: (s: string) => string }) {
  const { t } = useT();
  const [show, setShow] = useState(false);
  if (d.events.length < 2) return null;
  return (
    <div>
      <button type="button" onClick={() => setShow(!show)} className={`${ui.btnGhost} w-full !py-2 text-xs`}>🕘 {t('shop.events')}</button>
      {show && (
        <ol className="mt-2 space-y-1 text-xs">
          {d.events.map((e, i) => (
            <li key={i} className="flex justify-between gap-2">
              <span className="font-semibold">{t(statusLabel(e.to))}</span>
              <span className={`text-right ${ui.muted}`}>{dt(e.at)}{e.by ? ` · ${e.by}` : ` · ${t('shop.byCustomer')}`}</span>
            </li>
          ))}
        </ol>
      )}
    </div>
  );
}

/** Recepción: lo que entró con el vehículo o equipo; se puede corregir mientras la orden está abierta */
function ReceptionCard({ d, canEdit, busy, call }: { d: Detail; canEdit: boolean; busy: boolean; call: Call }) {
  const { t } = useT();
  const kind = d.asset?.kind ?? 'other';
  const [edit, setEdit] = useState<Reception | null>(null);
  const empty = Object.keys(d.checklist).length === 0 && !d.accessories && !d.unlock_code;
  if (empty && !canEdit) return null;
  return (
    <Card className="space-y-3">
      <div className="flex items-center justify-between gap-2">
        <h3 className="font-bold">📋 {t('shop.checklist')}</h3>
        {canEdit && !edit && <button type="button" onClick={() => setEdit({ checklist: d.checklist, accessories: d.accessories ?? '', unlock: d.unlock_code ?? '' })} className={`${ui.btnGhost} !px-3 !py-1 text-xs`}>✏️ {t('prod.edit')}</button>}
      </div>
      {edit ? (
        <>
          <ChecklistFields kind={kind} value={edit} onChange={setEdit} />
          <div className="grid grid-cols-2 gap-2">
            <button type="button" onClick={() => setEdit(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
            <button type="button" disabled={busy}
              onClick={async () => { if (await call('wo_set_checklist', { p_wo: d.id, p_checklist: edit.checklist, p_accessories: edit.accessories, p_unlock_code: kind === 'device' ? edit.unlock : null }, t('shop.saved'))) setEdit(null); }}
              className={ui.btnPrimary}>{t('prod.save')}</button>
          </div>
        </>
      ) : empty ? <p className={`text-sm ${ui.muted}`}>{t('shop.checklistEmpty')}</p>
        : <ChecklistSummary kind={kind} checklist={d.checklist} accessories={d.accessories} unlock={d.unlock_code} />}
    </Card>
  );
}

/** Adelanto: lo cobra caja con su turno abierto; se descuenta solo al facturar */
function Advance({ d, canTake, busy, fmt, call }: { d: Detail; canTake: boolean; busy: boolean; fmt: (n: number) => string; call: Call }) {
  const { t } = useT();
  const [amount, setAmount] = useState('');
  const [method, setMethod] = useState<'cash' | 'qr_transfer'>('cash');
  // Último adelanto cobrado: su recibo, para imprimir o enviar
  const [lastPay, setLastPay] = useState<string | null>(null);
  const n = parseAmount(amount);
  const left = Math.max(Number(d.total) - Number(d.advance), 0);
  const bad = amount.trim() !== '' && (Number.isNaN(n) || n <= 0 || n > left + 0.004);
  return (
    <Card className="space-y-3">
      <div className="flex items-baseline justify-between gap-2">
        <h3 className="font-bold">💵 {t('shop.advance')}</h3>
        {d.advance > 0 && <span className="font-extrabold">{fmt(d.advance)}</span>}
      </div>
      {d.advance > 0 && !d.invoiced && <p className={`text-xs ${ui.muted}`}>{t('shop.advanceHint')}</p>}
      {canTake && left > 0 && (
        <div className="flex flex-wrap gap-2">
          <input inputMode="decimal" value={amount} onChange={(e) => setAmount(e.target.value)} placeholder={fmt(left)} className={`${ui.input} min-w-0 flex-1`} />
          <select value={method} onChange={(e) => setMethod(e.target.value as 'cash' | 'qr_transfer')} className={`${ui.input} !w-auto`}>
            <option value="cash">{t('cash.m.cash')}</option>
            <option value="qr_transfer">{t('cash.m.qr_transfer')}</option>
          </select>
          <button type="button" disabled={busy || bad || amount.trim() === ''}
            onClick={async () => { if (await call('wo_take_advance', { p_wo: d.id, p_method: method, p_amount: n }, t('shop.advanceOk'), (r) => setLastPay(typeof r === 'string' ? r : null))) setAmount(''); }}
            className={`${ui.btnPrimary} max-sm:w-full`}>{t('shop.advanceTake')}</button>
          {bad && <p className="w-full text-xs font-semibold text-red-600 dark:text-red-400">{t('shop.e.advance')}</p>}
        </div>
      )}
      {lastPay && (
        <div className="flex flex-wrap items-center justify-between gap-2">
          <span className={`text-xs ${ui.muted}`}>🧾 {t('rc.payTitle')}</span>
          <PaymentReceiptButtons paymentId={lastPay} />
        </div>
      )}
    </Card>
  );
}
