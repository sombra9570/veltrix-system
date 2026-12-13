'use client';
import { useCallback, useEffect, useRef, useState } from 'react';
import { rpc } from '../../../../../lib/supabase';
import { Card } from '../../interfaz/shell';
import { ui } from '../../../../site-header';
import { useT } from '../../../../i18n';
import { money, shortTime } from '../../datos/format';
import {
  cacheCatalog, isNetworkError, loadPending, loadRejected, savePending, saveRejected, type PendingSale, type RejectedSale,
} from '../../datos/offline-sales';
import { esCuentaSuspendida } from '../../datos/errores';
import { posError, type Product } from './tipos';
import { TONE } from '../../interfaz/aviso';
import { useAlCambiar } from '../../../../../lib/hooks';
import { IconRefresh, EN_LINEA } from '../../../../icons';

/**
 * Ventas sin internet: lo vendido sin señal se guarda en el equipo, aparece al instante
 * y se envía solo, de a una, cuando vuelve la señal. Un rechazo real no se pierde: queda visible.
 */
export function useOfflineSales({ userId, onSynced, setCatalog }: {
  userId: string;
  /** Avisa cuántas ventas guardadas llegaron al servidor */
  onSynced: (n: number) => void | Promise<void>;
  setCatalog: (fn: (cur: Product[]) => Product[]) => void;
}) {
  // Ventas guardadas en este equipo (el punto de venta solo se dibuja en el navegador, con la sesión ya cargada)
  const [online, setOnline] = useState(() => typeof navigator === 'undefined' || navigator.onLine);
  const [pending, setPending] = useState<PendingSale[]>(() => (userId ? loadPending(userId) : []));
  const [rejected, setRejected] = useState<RejectedSale[]>(() => (userId ? loadRejected(userId) : []));
  useAlCambiar([userId], () => { setPending(userId ? loadPending(userId) : []); setRejected(userId ? loadRejected(userId) : []); });
  const flushing = useRef(false);
  const synced = useRef(onSynced);
  useEffect(() => { synced.current = onSynced; });

  useEffect(() => {
    const on = () => setOnline(true);
    const off = () => setOnline(false);
    window.addEventListener('online', on);
    window.addEventListener('offline', off);
    return () => { window.removeEventListener('online', on); window.removeEventListener('offline', off); };
  }, []);

  const flush = useCallback(async () => {
    if (flushing.current || !userId) return;
    flushing.current = true;
    let sent = 0;
    try {
      let list = loadPending(userId);
      while (list.length) {
        const s = list[0];
        try {
          await rpc('create_sale_idem', { p_branch: s.branchId, p_items: s.items, p_notes: s.notes, p_discount: s.discount, p_uuid: s.id, p_at: s.at, p_type: s.type ?? null, p_table: s.table ?? null });
          sent++;
        } catch (err) {
          const m = (err as Error).message;
          if (isNetworkError(m)) break;          // sin señal: se reintenta más tarde
          if (esCuentaSuspendida(m)) break;      // cuenta vencida: las ventas guardadas se envían al renovar
          saveRejected(userId, [...loadRejected(userId), { ...s, reason: m }]);
          setRejected(loadRejected(userId));
        }
        list = loadPending(userId).filter((o) => o.id !== s.id);
        savePending(userId, list);
        setPending(list);
        await new Promise((r) => setTimeout(r, 150));   // de a una, sin saturar la señal
      }
    } finally { flushing.current = false; }
    if (sent > 0) await synced.current(sent);
  }, [userId]);

  useEffect(() => {
    if (!online || !userId) return;
    flush();
    const id = setInterval(() => { if (loadPending(userId).length > 0) flush(); }, 60_000);
    return () => clearInterval(id);
  }, [online, userId, flush]);

  /** Guarda una venta para enviarla después y descuenta el stock en pantalla para no vender de más */
  const enqueue = (sale: PendingSale) => {
    const next = [...loadPending(userId), sale];
    savePending(userId, next);
    setPending(next);
    setCatalog((cur) => {
      const upd = cur.map((p) => {
        const it = sale.items.find((i) => i.product_id === p.id);
        return it && p.stock !== null ? { ...p, stock: Number(p.stock) - it.qty } : p;
      });
      cacheCatalog(sale.branchId, upd);
      return upd;
    });
  };
  const retry = (id: string) => {
    const r = loadRejected(userId);
    const s = r.find((x) => x.id === id);
    if (!s) return;
    saveRejected(userId, r.filter((x) => x.id !== id));
    setRejected(loadRejected(userId));
    const next = [...loadPending(userId), s];
    savePending(userId, next);
    setPending(next);
    flush();
  };
  const discard = (id: string) => {
    saveRejected(userId, loadRejected(userId).filter((x) => x.id !== id));
    setRejected(loadRejected(userId));
  };

  return { online, pending, rejected, flush, enqueue, retry, discard };
}

/** Ventas guardadas sin señal: las rechazadas (para reintentar o descartar) y las que esperan envío */
export function OfflineSalesPanels({ online, pending, rejected, onFlush, onRetry, onDiscard }: {
  online: boolean; pending: PendingSale[]; rejected: RejectedSale[];
  onFlush: () => void; onRetry: (id: string) => void; onDiscard: (id: string) => void;
}) {
  const { t, lang } = useT();
  return (
    <>
      {!online && (
        <p role="status" className="rounded-xl border border-amber-300 bg-amber-50 p-3 text-sm font-semibold text-amber-900 dark:border-amber-500/30 dark:bg-amber-500/10 dark:text-amber-200">📡 {t('pos.offlineNote')}</p>
      )}

      {rejected.length > 0 && (
        <Card className={`space-y-3 ${TONE.error}`}>
          <div>
            <h2 className="font-bold">⚠️ {t('pos.rejectedTitle', { n: rejected.length })}</h2>
            <p className="text-xs">{t('pos.rejectedHint')}</p>
          </div>
          <ul className="space-y-2">
            {rejected.map((r) => (
              <li key={r.id} className="rounded-xl border border-red-200 bg-white/70 p-3 text-sm dark:border-red-500/30 dark:bg-slate-900/40">
                <p className="font-semibold">{shortTime(r.at, lang)} · {money(r.total, r.currency, lang)}</p>
                <p className={`text-xs ${ui.muted}`}>{r.lines.map((l) => `${l.qty}× ${l.name}`).join(', ')}</p>
                <p className="mt-1 text-xs font-semibold">{posError(r.reason, t)}</p>
                <div className="mt-2 flex gap-2">
                  <button type="button" onClick={() => onRetry(r.id)} className={`${ui.btnGhost} !px-3 !py-1.5 text-xs`}><IconRefresh className={EN_LINEA} /> {t('pos.retry')}</button>
                  <button type="button" onClick={() => onDiscard(r.id)} className={`${ui.btnGhost} !px-3 !py-1.5 text-xs`}>🗑️ {t('pos.discard')}</button>
                </div>
              </li>
            ))}
          </ul>
        </Card>
      )}

      {pending.length > 0 && (
        <Card className="!p-0 overflow-hidden">
          <div className="flex items-center justify-between gap-2 border-b border-slate-200 px-5 py-3 dark:border-slate-800">
            <h2 className="font-bold">⏳ {t('pos.pendingTitle', { n: pending.length })}</h2>
            {online && <button type="button" onClick={onFlush} className={`${ui.btnGhost} !px-3 !py-1.5 text-xs`}><IconRefresh className={EN_LINEA} /> {t('pos.sendNow')}</button>}
          </div>
          <ul className="divide-y divide-slate-200 dark:divide-slate-800">
            {pending.map((p) => (
              <li key={p.id} className="flex flex-wrap items-center gap-x-3 gap-y-1 px-5 py-3 text-sm">
                <span className={`w-12 shrink-0 text-xs ${ui.muted}`}>{shortTime(p.at, lang)}</span>
                <span className={`min-w-16 flex-1 text-xs ${ui.muted}`}>{p.lines.map((l) => `${l.qty}× ${l.name}`).join(', ')}</span>
                <span className="rounded-full bg-amber-50 px-2.5 py-1 text-xs font-bold text-amber-700 dark:bg-amber-500/10 dark:text-amber-300">{t('pos.pendingTag')}</span>
                <span className="w-24 text-right font-bold">{money(p.total, p.currency, lang)}</span>
              </li>
            ))}
          </ul>
        </Card>
      )}
    </>
  );
}
