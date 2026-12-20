'use client';
// Servicio técnico: equipos no retirados. Órdenes Terminadas que el cliente aún no recoge: desde cuándo están listas,
// hasta cuándo puede retirarlas (plazo que fija la empresa en el panel de permisos) y cuánto debe.
// Se le avisa por WhatsApp y queda anotado (cuántos avisos y cuándo); el aviso vuelve a tocar cada tantos días como fijó la empresa.
// Con el plazo vencido, el primer aviso es el aviso final; pasados los días de gracia, quien tiene permiso lo declara abandonado
// (al inventario como usado, para repuestos o reciclaje). Si la empresa cobra almacenaje, se ve lo que se debe.
// Las reglas las aplica la base (wo_unclaimed, wo_unclaimed_notice, wo_abandon).
import { useCallback, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { Loading } from '../../_nucleo/interfaz/fit';
import { useLoadOnOpen } from '../../_nucleo/datos/sync';
import { dayLabel, money } from '../../_nucleo/datos/format';
import { openWa, publicLink, woError } from './tipos';
import { CONDITIONS, conditionKey, type Condition } from '../../_nucleo/ventas/equipos';

type Item = {
  id: string; no: string; token: string; customer: string; phone: string | null; asset: string; identifier: string | null;
  ready_at: string; days: number; until: string | null; overdue: boolean; notice_due: boolean; notices: number; notified_at: string | null;
  final_at: string | null; abandon_ready: boolean; storage: { days: number; fee: number; due: number } | null;
  currency: string; invoiced: boolean; total: number; due: number | null;
};
type Data = {
  notice_days: number | null; limit_days: number | null; final_days: number | null; storage_fee: number | null;
  products: { id: string; name: string }[]; list: Item[];
};
type Destination = 'stock' | 'parts' | 'recycle';
const USED_CONDITIONS = CONDITIONS.filter((c) => c !== 'new');

export function WorkshopUnclaimed({ branchId, canAbandon, flash, onOpen }: {
  branchId: string; canAbandon: boolean; flash: (ok: boolean, text: string) => void; onOpen: (id: string) => void;
}) {
  const { t, lang } = useT();
  const [data, setData] = useState<Data | null>(null);
  // Declarar abandonado: destino y, si va al inventario, a qué producto y en qué estado
  const [ab, setAb] = useState<{ id: string; dest: Destination; product: string; condition: Condition } | null>(null);
  const [busy, setBusy] = useState(false);
  const abandon = async () => {
    if (!ab) return;
    setBusy(true);
    try {
      await rpc('wo_abandon', { p_wo: ab.id, p_destination: ab.dest, p_product: ab.dest === 'stock' ? ab.product : null, p_condition: ab.dest === 'stock' ? ab.condition : null });
      flash(true, t('aband.done')); setAb(null); await load();
    } catch (e) { flash(false, woError((e as Error).message, t)); } finally { setBusy(false); }
  };

  const load = useCallback(async () => {
    try { setData(await rpc<Data>('wo_unclaimed', { p_branch: branchId })); }
    catch (e) { flash(false, woError((e as Error).message, t)); }
  }, [branchId, flash, t]);
  useLoadOnOpen(load);

  // WhatsApp se abre al tocar; el aviso queda anotado en la base
  const notify = (r: Item) => {
    const fmt = (n: number) => money(n, r.currency, lang);
    const pending = r.invoiced ? r.due ?? 0 : r.total;
    const final = r.overdue && !r.final_at;
    openWa(r.phone, [
      final ? `⚠️ *${t('unc.final')}*` : '',
      t('shop.waHelloName', { name: r.customer }),
      t('unc.waReady', { asset: [r.asset, r.identifier].filter(Boolean).join(' · '), date: new Date(r.ready_at).toLocaleDateString(lang) }),
      pending > 0 ? `💵 ${t('unc.waDue', { amount: fmt(pending) })}` : '',
      r.until ? `📦 ${t(r.overdue ? 'unc.over' : 'unc.until', { date: dayLabel(r.until, lang) })}` : '',
      r.storage && r.storage.due > 0 ? `🗄️ ${t('unc.storageDue', { amount: fmt(r.storage.due), days: r.storage.days })}` : '',
      final ? t('unc.waFinal', { days: data?.final_days ?? 0 }) : '',
      `🔗 ${t('shop.waLink')} ${publicLink(r.token)}`,
    ].filter(Boolean).join('\n'));
    void rpc('wo_unclaimed_notice', { p_wo: r.id }).then(load).catch((e) => flash(false, woError((e as Error).message, t)));
  };

  if (data === null) return <Loading />;
  return (
    <div className="space-y-3">
      <p className={`text-xs ${ui.muted}`}>
        {data.limit_days ? t('unc.policy', { limit: data.limit_days }) : t('unc.noLimit')}
        {data.notice_days ? ` · ${t('unc.policyNotice', { n: data.notice_days })}` : ''}
        {data.final_days ? ` · ${t('unc.policyFinal', { n: data.final_days })}` : ''}
        {data.storage_fee ? ` · ${t('unc.policyStorage', { amount: money(data.storage_fee, data.list[0]?.currency ?? 'USD', lang) })}` : ''}
      </p>
      {data.list.length === 0 ? <Card><p className={`text-sm ${ui.muted}`}>{t('unc.empty')}</p></Card> : (
        <ul className="space-y-2">
          {data.list.map((r) => {
            const pending = r.invoiced ? r.due ?? 0 : r.total;
            return (
              <li key={r.id}>
                <Card className={`flex items-center gap-3 !p-4 ${r.overdue ? 'border-red-300 dark:border-red-500/40' : ''}`}>
                  <button type="button" onClick={() => onOpen(r.id)} className="min-w-0 flex-1 text-start cursor-pointer">
                    <p className="truncate font-bold">{r.asset || r.customer}</p>
                    {r.identifier && <p className="truncate font-mono text-xs font-semibold text-blue-700 dark:text-blue-300">{r.identifier}</p>}
                    <p className={`truncate text-xs ${ui.muted}`}>{r.customer} · {t('unc.days', { n: r.days })}</p>
                    {r.until && (
                      <p className={`text-xs font-semibold ${r.overdue ? 'text-red-600 dark:text-red-400' : 'text-blue-700 dark:text-blue-300'}`}>
                        📦 {t(r.overdue ? 'unc.over' : 'unc.until', { date: dayLabel(r.until, lang) })}
                      </p>
                    )}
                    {pending > 0 && <p className="text-xs font-semibold">💵 {t('unc.due', { amount: money(pending, r.currency, lang) })}</p>}
                    {r.storage && r.storage.due > 0 && <p className="text-xs font-semibold">🗄️ {t('unc.storageDue', { amount: money(r.storage.due, r.currency, lang), days: r.storage.days })}</p>}
                    {r.final_at && <p className="text-[11px] font-semibold text-amber-700 dark:text-amber-300">⚠️ {t('unc.finalAt', { date: new Date(r.final_at).toLocaleDateString(lang) })}</p>}
                    {r.notified_at && <p className={`text-[11px] ${ui.muted}`}>✓ {t('unc.notified', { n: r.notices, date: new Date(r.notified_at).toLocaleDateString(lang) })}</p>}
                  </button>
                  <div className="flex shrink-0 flex-col gap-1.5">
                    {r.phone && (
                      <button type="button" onClick={() => notify(r)} className={`${r.notice_due ? ui.btnPrimary : ui.btnGhost} !py-2 text-xs`}>
                        💬 {t(r.overdue && !r.final_at ? 'unc.final' : 'unc.notify')}
                      </button>
                    )}
                    {canAbandon && r.abandon_ready && (
                      <button type="button" onClick={() => setAb(ab?.id === r.id ? null : { id: r.id, dest: 'stock', product: data.products[0]?.id ?? '', condition: 'used_c' })}
                        className={`${ui.btnGhost} !py-2 text-xs`}>📦 {t('aband.btn')}</button>
                    )}
                  </div>
                </Card>
                {/* Declarar abandonado: destino del equipo (a pantalla completa en la lista, sin ventanas encima) */}
                {ab?.id === r.id && (
                  <Card className="mt-2 space-y-2 !p-4">
                    <p className="text-sm font-bold">📦 {t('aband.title')}</p>
                    <p className={`text-xs ${ui.muted}`}>{t('aband.hint')}</p>
                    <div className="grid grid-cols-3 gap-1.5" role="radiogroup" aria-label={t('aband.title')}>
                      {(['stock', 'parts', 'recycle'] as Destination[]).map((dst) => (
                        <button key={dst} type="button" role="radio" aria-checked={ab.dest === dst} onClick={() => setAb({ ...ab, dest: dst })}
                          className={`rounded-xl px-2 py-2 text-xs font-semibold cursor-pointer ${ab.dest === dst ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
                          {t(`aband.${dst}`)}
                        </button>
                      ))}
                    </div>
                    {ab.dest === 'stock' && (
                      <div className="grid grid-cols-2 gap-2">
                        <select value={ab.product} onChange={(e) => setAb({ ...ab, product: e.target.value })} aria-label={t('units.pickProduct')} className={ui.input}>
                          <option value="">{t('units.pickProduct')}</option>
                          {data.products.map((p) => <option key={p.id} value={p.id}>{p.name}</option>)}
                        </select>
                        <select value={ab.condition} onChange={(e) => setAb({ ...ab, condition: e.target.value as Condition })} aria-label={t('unit.condition')} className={ui.input}>
                          {USED_CONDITIONS.map((c) => <option key={c} value={c}>{t(conditionKey(c))}</option>)}
                        </select>
                      </div>
                    )}
                    <div className="grid grid-cols-2 gap-2">
                      <button type="button" onClick={() => setAb(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
                      <button type="button" disabled={busy || (ab.dest === 'stock' && !ab.product)} onClick={abandon} className={ui.btnPrimary}>
                        {busy ? t('common.wait') : t('aband.confirm')}
                      </button>
                    </div>
                  </Card>
                )}
              </li>
            );
          })}
        </ul>
      )}
    </div>
  );
}
