'use client';
// Taller: recepción del vehículo o equipo. Busca al cliente por placa, teléfono o nombre para no cargarlo de nuevo.
// Anota el checklist de recepción, puede abrir un retorno en garantía y, si viene de una cita, la marca como atendida.
import { useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { parseAmount } from '../../_nucleo/datos/format';
import { IconClose } from '../../../icons';
import type { PerfilTaller } from './perfil';
import { KINDS, hasKm, woError, type Appointment, type Perms, type Tech } from './tipos';
import { ChecklistFields, type Reception } from './checklist';

type FoundAsset = {
  id: string; kind: string; brand: string | null; model: string | null; identifier: string | null; year: number | null; color: string | null;
  visits: number; last_odometer: number | null; in_warranty: { id: string; delivered_at: string; problem: string }[];
};
type Found = { id: string; name: string; phone: string | null; assets: FoundAsset[] };

const assetName = (a: Pick<FoundAsset, 'brand' | 'model' | 'identifier'>) => [a.brand, a.model, a.identifier].filter(Boolean).join(' · ');

export function NewOrder({ branchId, technicians, perms, from, perfil, kinds, onCancel, onCreated, flash }: {
  branchId: string; technicians: Tech[]; perms: Perms; from?: Appointment | null;
  /** Perfil del rubro y tipos que recibe la sucursal (workshop_setup) */
  perfil: PerfilTaller; kinds: string[];
  onCancel: () => void; onCreated: (id: string) => Promise<void>; flash: (ok: boolean, text: string) => void;
}) {
  const { t, lang } = useT();
  // Si viene de una cita: se busca a ese cliente y se trae el motivo como falla
  const [q, setQ] = useState(from ? (from.phone ?? from.customer) : '');
  const [found, setFound] = useState<Found[]>([]);
  const [cust, setCust] = useState<Found | null>(null);
  const [asset, setAsset] = useState<FoundAsset | null>(null);
  const [f, setF] = useState({ name: from?.customer ?? '', phone: from?.phone ?? '', kind: '', brand: '', model: '', identifier: '', year: '', color: '', km: '', problem: from?.reason ?? '', tech: '', promised: '', fee: '' });
  const [rec, setRec] = useState<Reception>({ checklist: {}, accessories: '', unlock: '' });
  const [warrantyOf, setWarrantyOf] = useState('');
  const [busy, setBusy] = useState(false);

  // Búsqueda mientras se escribe (placa, teléfono o nombre)
  useEffect(() => {
    if (cust) return;
    const id = setTimeout(() => {
      if (q.trim().length < 2) { setFound([]); return; }
      rpc<Found[]>('wo_lookup', { p_branch: branchId, p_q: q }).then((r) => setFound(r ?? [])).catch(() => setFound([]));
    }, 300);
    return () => clearTimeout(id);
  }, [q, cust, branchId]);

  const newKind = f.kind || kinds[0] || '';

  const pick = (c: Found, a: FoundAsset | null) => { setCust(c); setAsset(a); setFound([]); setWarrantyOf(''); };
  const clear = () => { setCust(null); setAsset(null); setQ(''); setWarrantyOf(''); };
  const kind = asset?.kind ?? newKind;
  const km = f.km.trim() === '' ? null : Math.round(parseAmount(f.km));
  const kmBad = km !== null && (Number.isNaN(km) || km < 0);
  // Cobro de revisión: se cobra solo si el cliente no aprueba la reparación
  const fee = f.fee.trim() === '' ? 0 : parseAmount(f.fee);
  const feeBad = Number.isNaN(fee) || fee < 0;

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (kmBad || feeBad) return;
    setBusy(true);
    try {
      const id = await rpc<string>('wo_create', {
        p_branch: branchId, p_customer: cust?.id ?? null, p_customer_name: f.name, p_customer_phone: f.phone,
        p_asset: asset?.id ?? null, p_kind: newKind || null, p_brand: f.brand, p_model: f.model, p_identifier: f.identifier,
        p_year: f.year ? Number(f.year) : null, p_color: f.color, p_odometer: hasKm(kind) ? km : null,
        p_problem: f.problem, p_technician: f.tech || null, p_promised_at: f.promised ? new Date(f.promised).toISOString() : null,
        p_checklist: rec.checklist, p_accessories: rec.accessories, p_unlock_code: kind === 'device' ? rec.unlock : null,
        p_warranty_of: warrantyOf || null, p_appointment: from?.id ?? null,
      });
      if (fee > 0) await rpc('wo_set_fee', { p_wo: id, p_fee: fee });
      await onCreated(id);
    } catch (err) { flash(false, woError((err as Error).message, t)); } finally { setBusy(false); }
  };

  return (
    <Card>
      <form onSubmit={submit} className="grid gap-3 sm:grid-cols-2">
        <h2 className="font-bold sm:col-span-2">{t('shop.new')}{from ? ` · 📅 ${from.customer}` : ''}</h2>

        {/* Cliente y vehículo: elegido de la búsqueda o nuevo */}
        {cust ? (
          <div className="flex items-start justify-between gap-2 rounded-xl bg-blue-50 p-3 sm:col-span-2 dark:bg-blue-500/10">
            <div className="min-w-0 text-sm">
              <p className="truncate font-bold">{cust.name}{cust.phone ? ` · ${cust.phone}` : ''}</p>
              {asset ? <p className="truncate">{perfil.icono} {assetName(asset)}{asset.visits > 0 ? ` · ${t('shop.visits', { n: asset.visits })}` : ''}</p>
                : <p className={ui.muted}>{t('shop.otherAsset')}</p>}
            </div>
            <button type="button" onClick={clear} aria-label={t('pos.close')} className="grid h-8 w-8 shrink-0 place-items-center rounded-lg border border-slate-300 cursor-pointer dark:border-slate-700"><IconClose /></button>
          </div>
        ) : (
          <div className="sm:col-span-2">
            <input type="search" value={q} onChange={(e) => setQ(e.target.value)} placeholder={`🔎 ${t('shop.search')}`} className={ui.input} />
            {found.length > 0 && (
              <ul className="mt-2 space-y-2">
                {found.map((c) => (
                  <li key={c.id} className={`rounded-xl p-3 ${ui.card}`}>
                    <p className="text-sm font-bold">{c.name}{c.phone ? ` · ${c.phone}` : ''}</p>
                    <div className="mt-2 flex flex-wrap gap-2">
                      {c.assets.map((a) => (
                        <button key={a.id} type="button" onClick={() => pick(c, a)} className={`${ui.btnGhost} !px-3 !py-1.5 text-xs`}>
                          {perfil.icono} {assetName(a) || t(`shop.k.${a.kind}` as DictKey)}{a.visits > 0 ? ` · ${t('shop.visits', { n: a.visits })}` : ''}
                        </button>
                      ))}
                      <button type="button" onClick={() => pick(c, null)} className={`${ui.btnGhost} !px-3 !py-1.5 text-xs`}>+ {t('shop.otherAsset')}</button>
                    </div>
                  </li>
                ))}
              </ul>
            )}
          </div>
        )}

        {!cust && <>
          <div><label className={ui.label}>{t('cust.name')}</label><input required value={f.name} onChange={(e) => setF({ ...f, name: e.target.value })} className={ui.input} /></div>
          <div><label className={ui.label}>{t('cust.phone')}</label><input type="tel" value={f.phone} onChange={(e) => setF({ ...f, phone: e.target.value })} className={ui.input} /></div>
        </>}

        {!asset && <>
          <div>
            <label className={ui.label}>{t('shop.kind')}</label>
            <select value={newKind} onChange={(e) => setF({ ...f, kind: e.target.value })} className={ui.input}>
              {KINDS.filter((k) => kinds.includes(k)).map((k) => <option key={k} value={k}>{t(`shop.k.${k}` as DictKey)}</option>)}
            </select>
          </div>
          <div><label className={ui.label}>{t(perfil.identificador)}</label><input value={f.identifier} onChange={(e) => setF({ ...f, identifier: e.target.value })} className={`${ui.input} uppercase`} /></div>
          <div><label className={ui.label}>{t('shop.brand')}</label><input value={f.brand} onChange={(e) => setF({ ...f, brand: e.target.value })} className={ui.input} /></div>
          <div><label className={ui.label}>{t('shop.model')}</label><input value={f.model} onChange={(e) => setF({ ...f, model: e.target.value })} className={ui.input} /></div>
          {hasKm(kind) && <div><label className={ui.label}>{t('shop.year')}</label><input inputMode="numeric" maxLength={4} value={f.year} onChange={(e) => setF({ ...f, year: e.target.value.replace(/\D/g, '') })} className={ui.input} /></div>}
          <div><label className={ui.label}>{t('shop.color')}</label><input value={f.color} onChange={(e) => setF({ ...f, color: e.target.value })} className={ui.input} /></div>
        </>}

        {hasKm(kind) && (
          <div>
            <label className={ui.label}>{t('shop.kmIn')}</label>
            <input inputMode="numeric" value={f.km} onChange={(e) => setF({ ...f, km: e.target.value })}
              placeholder={asset?.last_odometer != null ? t('shop.lastKm', { km: asset.last_odometer.toLocaleString() }) : ''} className={ui.input} />
            {kmBad && <p className="mt-1 text-xs font-semibold text-red-600 dark:text-red-400">{t('shop.e.km')}</p>}
          </div>
        )}
        {/* Retorno en garantía: el vehículo tiene un servicio entregado que sigue en garantía */}
        {perms.warranty && asset && asset.in_warranty.length > 0 && (
          <div className="rounded-xl border border-amber-300 bg-amber-50 p-3 sm:col-span-2 dark:border-amber-500/40 dark:bg-amber-500/10">
            <label className={ui.label}>🛡️ {t('shop.warrantyReturn')}</label>
            <select value={warrantyOf} onChange={(e) => setWarrantyOf(e.target.value)} className={ui.input}>
              <option value="">{t('shop.notWarranty')}</option>
              {asset.in_warranty.map((w) => <option key={w.id} value={w.id}>{t('shop.warrantyOf', { date: new Date(w.delivered_at).toLocaleDateString(lang) })} · {w.problem}</option>)}
            </select>
            {warrantyOf && <p className={`mt-1 text-xs ${ui.muted}`}>{t('shop.warrantyHint')}</p>}
          </div>
        )}
        <div className="sm:col-span-2"><label className={ui.label}>{t('shop.problem')}</label><textarea required rows={2} value={f.problem} onChange={(e) => setF({ ...f, problem: e.target.value })} className={ui.input} /></div>
        {perms.assign && (
          <div>
            <label className={ui.label}>{t('shop.technician')}</label>
            <select value={f.tech} onChange={(e) => setF({ ...f, tech: e.target.value })} className={ui.input}>
              <option value="">{t('shop.unassigned')}</option>
              {technicians.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}
            </select>
          </div>
        )}
        {perms.diag_fee && (
          <div>
            <label className={ui.label}>{t('shop.fee')}</label>
            <input inputMode="decimal" value={f.fee} onChange={(e) => setF({ ...f, fee: e.target.value })} placeholder="0" className={ui.input} />
            <p className={`mt-1 text-xs ${feeBad ? 'font-semibold text-red-600 dark:text-red-400' : ui.muted}`}>{t('shop.feeHint')}</p>
          </div>
        )}
        <div><label className={ui.label}>{t('shop.promised')}</label><input type="datetime-local" value={f.promised} onChange={(e) => setF({ ...f, promised: e.target.value })} className={ui.input} /></div>
        <div className="sm:col-span-2"><ChecklistFields kind={kind} value={rec} onChange={setRec} /></div>
        <div className="flex gap-2 sm:col-span-2 sm:justify-end">
          <button type="button" onClick={onCancel} className={`${ui.btnGhost} max-sm:flex-1`}>{t('prod.cancel')}</button>
          <button type="submit" disabled={busy || kmBad || feeBad} className={`${ui.btnPrimary} max-sm:flex-1`}>{busy ? t('common.wait') : t('shop.create')}</button>
        </div>
      </form>
    </Card>
  );
}
