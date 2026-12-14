'use client';
// Taller: recordatorios de mantenimiento. Los servicios entregados con "próximo servicio" que vencen en los próximos 15 días
// (o ya vencieron) y que el vehículo no volvió al taller. Se le avisa al cliente por WhatsApp y queda anotado.
import { useCallback, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { Loading } from '../../_nucleo/interfaz/fit';
import { useLoadOnOpen } from '../../_nucleo/datos/sync';
import { isoDay } from '../../_nucleo/interfaz/sheet';
import { openWa, woError } from './tipos';

type Reminder = { id: string; due: string; km: number | null; note: string | null; sent_at: string | null; customer: string; phone: string | null; asset: string };

export function WorkshopReminders({ branchId, flash }: { branchId: string; flash: (ok: boolean, text: string) => void }) {
  const { t, lang } = useT();
  const [list, setList] = useState<Reminder[] | null>(null);

  const load = useCallback(async () => {
    try { setList(await rpc<Reminder[]>('wo_reminders', { p_branch: branchId })); }
    catch (e) { flash(false, woError((e as Error).message, t)); }
  }, [branchId, flash, t]);
  useLoadOnOpen(load);

  const date = (d: string) => new Date(`${d}T12:00`).toLocaleDateString(lang);
  const send = (r: Reminder) => {
    openWa(r.phone, [t('shop.waHelloName', { name: r.customer }),
      t('shop.rm.waText', { asset: r.asset }),
      `📅 ${date(r.due)}${r.km != null ? ` · ${r.km.toLocaleString(lang)} km` : ''}`, r.note ? `🔧 ${r.note}` : '', t('shop.rm.waBook')].filter(Boolean).join('\n'));
    void rpc('wo_reminder_sent', { p_wo: r.id }).then(load).catch((e) => flash(false, woError((e as Error).message, t)));
  };

  if (list === null) return <Loading />;
  if (list.length === 0) return <Card><p className={`text-sm ${ui.muted}`}>{t('shop.rm.empty')}</p></Card>;
  const today = isoDay(new Date());
  return (
    <ul className="space-y-2">
      {list.map((r) => (
        <li key={r.id}>
          <Card className="flex items-center gap-3 !p-4">
            <div className="min-w-0 flex-1">
              <p className="truncate font-bold">{r.asset || r.customer}</p>
              <p className={`truncate text-xs ${ui.muted}`}>{r.customer}{r.note ? ` · ${r.note}` : ''}</p>
              <p className={`text-xs font-semibold ${r.due < today ? 'text-red-600 dark:text-red-400' : 'text-blue-700 dark:text-blue-300'}`}>
                📅 {date(r.due)}{r.km != null ? ` · ${r.km.toLocaleString(lang)} km` : ''}
              </p>
              {r.sent_at && <p className={`text-[11px] ${ui.muted}`}>✓ {t('shop.rm.sentAt', { date: new Date(r.sent_at).toLocaleDateString(lang) })}</p>}
            </div>
            {r.phone && <button type="button" onClick={() => send(r)} className={`${r.sent_at ? ui.btnGhost : ui.btnPrimary} shrink-0 !py-2 text-xs`}>💬 {t('shop.rm.send')}</button>}
          </Card>
        </li>
      ))}
    </ul>
  );
}
