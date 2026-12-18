'use client';
import { useCallback, useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { money } from '../../_nucleo/datos/format';
import { Loading } from '../../_nucleo/interfaz/fit';
import { friendlyError } from '../../_nucleo/datos/errores';
import { IconClose } from '../../../icons';

// Lotes con saldo de la sucursal: lo que vence primero aparece arriba y sale primero.
// Un lote vencido o retirado no se vende; quien tiene el permiso "Retirar lote" lo retira (con motivo) o lo habilita.
type Lot = {
  id: string; product: string; unit: string; qty: number; cost: number | null; expires_on: string | null;
  /** Número de lote del proveedor · retirado de la venta y por qué */
  lot?: string | null; blocked?: boolean; blocked_note?: string | null;
};
const LOT_ERRORS = [{ match: 'LOT_BLOCK_REASON', key: 'inv.lots.reasonNeeded' as const }];

const SOON_DAYS = 30;
const DAY_MS = 86_400_000;

export function LotesTab({ branchId, currency, canBlock, notify }: {
  branchId: string; currency: string;
  /** Permiso "Retirar lote" */
  canBlock: boolean; notify: (ok: boolean, text: string) => void;
}) {
  const { t, lang } = useT();
  const [res, setRes] = useState<{ branch: string; lots: Lot[] } | null>(null);
  // Lote que se está retirando (pide el motivo)
  const [blocking, setBlocking] = useState<string | null>(null);
  const [note, setNote] = useState('');
  const [busy, setBusy] = useState(false);

  const load = useCallback(() => {
    rpc<Lot[]>('inv_lots_list', { p_branch: branchId }).then((lots) => setRes({ branch: branchId, lots })).catch(() => setRes({ branch: branchId, lots: [] }));
  }, [branchId]);
  useEffect(() => { load(); }, [load]);

  const setBlock = async (id: string, block: boolean) => {
    setBusy(true);
    try {
      await rpc('inv_lot_block', { p_lot: id, p_block: block, p_note: block ? note.trim() : null });
      notify(true, t(block ? 'inv.lots.blockedOk' : 'inv.lots.releasedOk'));
      setBlocking(null); setNote('');
      load();
    } catch (e) { notify(false, friendlyError((e as Error).message, t, LOT_ERRORS)); }
    finally { setBusy(false); }
  };

  if (res?.branch !== branchId) return <Loading />;
  const lots = res.lots;
  if (lots.length === 0) return <Card><p className={`text-sm ${ui.muted}`}>{t('inv.lots.none')}</p></Card>;

  const today = new Date().setHours(0, 0, 0, 0);
  const status = (d: string | null) => {
    if (!d) return null;
    const days = (new Date(`${d}T00:00:00`).getTime() - today) / DAY_MS;
    return days < 0 ? 'expired' : days <= SOON_DAYS ? 'soon' : null;
  };

  return (
    <Card className="divide-y divide-slate-200 !p-0 dark:divide-slate-800">
      {lots.map((l) => {
        const st = status(l.expires_on);
        return (
          <div key={l.id} className="space-y-2 p-3">
            <div className="flex items-center justify-between gap-3">
              <div className="min-w-0">
                <p className="truncate text-sm font-semibold">{l.product}</p>
                <p className={`text-xs ${ui.muted}`}>
                  {l.lot ? `${t('inv.entry.lot')} ${l.lot} · ` : ''}
                  {Number(l.qty).toLocaleString(lang, { maximumFractionDigits: 3 })} {l.unit}
                  {l.cost != null ? ` · ${money(Number(l.cost), currency, lang)}` : ''}
                </p>
                {l.blocked && <p className="text-xs font-bold text-red-500">⛔ {t('inv.lots.blocked')}{l.blocked_note ? ` · ${l.blocked_note}` : ''}</p>}
              </div>
              <div className="shrink-0 text-right text-xs">
                <p className={st === 'expired' ? 'font-bold text-red-500' : st === 'soon' ? 'font-bold text-amber-500' : ui.muted}>
                  {l.expires_on ? `${t('inv.lots.expires')} ${new Date(`${l.expires_on}T00:00:00`).toLocaleDateString(lang)}` : t('inv.lots.noExpiry')}
                </p>
                {st && <p className={st === 'expired' ? 'text-red-500' : 'text-amber-500'}>{t(st === 'expired' ? 'inv.lots.expired' : 'inv.lots.soon')}</p>}
                {canBlock && blocking !== l.id && (
                  <button type="button" disabled={busy} onClick={() => { if (l.blocked) void setBlock(l.id, false); else { setBlocking(l.id); setNote(''); } }}
                    className={`mt-1 rounded-lg border px-2 py-1 font-semibold cursor-pointer disabled:opacity-50 ${l.blocked ? 'border-emerald-400 text-emerald-700 dark:text-emerald-300' : 'border-red-300 text-red-600 dark:text-red-400'}`}>
                    {t(l.blocked ? 'inv.lots.release' : 'inv.lots.block')}
                  </button>
                )}
              </div>
            </div>
            {blocking === l.id && (
              <div className="flex gap-2">
                <input value={note} maxLength={200} autoFocus onChange={(e) => setNote(e.target.value)}
                  placeholder={t('inv.lots.reason')} aria-label={t('inv.lots.reason')} className={`${ui.input} !py-2 text-sm`} />
                <button type="button" disabled={busy || !note.trim()} onClick={() => setBlock(l.id, true)}
                  className={`${ui.btnPrimary} shrink-0 !bg-red-600 !py-2 text-sm`}>{t('inv.lots.block')}</button>
                <button type="button" onClick={() => setBlocking(null)} aria-label={t('pos.close')} className={`${ui.btnGhost} shrink-0 !px-2 !py-2`}><IconClose className="h-4 w-4" /></button>
              </div>
            )}
          </div>
        );
      })}
    </Card>
  );
}
