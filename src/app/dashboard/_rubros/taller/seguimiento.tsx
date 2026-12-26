'use client';
// Taller: seguimiento de trabajos rechazados. Lo que el cliente no aprobó en la inspección (amarillo o rojo) queda aquí
// hasta que se haga en otra visita, salga bien o alguien lo descarte. Se le recuerda por WhatsApp y queda anotado
// cuántas veces, cuándo y quién. Ver y avisar = permiso workshop.followup; descartar = workshop.followup_dismiss.
// La regla de qué sigue pendiente es una sola, en la base (_wo_reco_pending).
import { useCallback, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { money } from '../../_nucleo/datos/format';
import { useLoadOnOpen } from '../../_nucleo/datos/sync';
import { light, openWa, woError, type Light } from './tipos';

type Followup = {
  id: string; item: string; status: Light; note: string | null; estimate: number | null; at: string; wo_id: string; currency: string;
  customer: string | null; phone: string | null; vehicle: string | null; identifier: string | null; asset_id: string | null;
  contacts: number; contacted_at: string | null; contacted_by: string | null;
};

export function WorkshopFollowups({ branchId, canDismiss, flash, onOpen }: {
  branchId: string; canDismiss: boolean; flash: (ok: boolean, text: string) => void; onOpen: (id: string) => void;
}) {
  const { t, lang } = useT();
  const [list, setList] = useState<Followup[] | null>(null);
  const load = useCallback(async () => {
    try { setList(await rpc<Followup[]>('wo_followups', { p_branch: branchId })); }
    catch (e) { flash(false, woError((e as Error).message, t)); }
  }, [branchId, flash, t]);
  useLoadOnOpen(load);

  // Recordatorio por WhatsApp (se abre en el toque) y queda anotado el aviso
  const remind = async (f: Followup) => {
    openWa(f.phone, [
      t('shop.waHelloName', { name: f.customer ?? '' }),
      t('fu.waText', { vehicle: [f.vehicle, f.identifier].filter(Boolean).join(' · '), date: new Date(f.at).toLocaleDateString(lang) }),
      `${f.status === 'red' ? '🔴' : '🟡'} ${f.item}${f.note ? ` — ${f.note}` : ''}${f.estimate != null ? ` (${money(f.estimate, f.currency, lang)})` : ''}`,
      t('fu.waClose'),
    ].join('\n'));
    try { await rpc('wo_followup_contact', { p_id: f.id }); await load(); }
    catch (e) { flash(false, woError((e as Error).message, t)); }
  };
  const dismiss = async (f: Followup) => {
    try { await rpc('wo_followup_dismiss', { p_id: f.id }); flash(true, t('fu.dismissed')); await load(); }
    catch (e) { flash(false, woError((e as Error).message, t)); }
  };

  if (list === null) return null;
  return (
    <div className="space-y-3">
      <p className={`text-sm ${ui.muted}`}>{t('fu.hint')}</p>
      {list.length === 0 ? <Card><p className={`text-sm ${ui.muted}`}>{t('fu.empty')}</p></Card> : (
        <ul className="space-y-2">
          {list.map((f) => (
            <li key={f.id}>
              <Card className="space-y-2 !p-4">
                <div className="flex items-start gap-2">
                  <span className={`mt-1.5 h-3 w-3 shrink-0 rounded-full ${light[f.status]}`} aria-hidden />
                  <div className="min-w-0 flex-1">
                    <p className="font-bold">{f.item}{f.estimate != null && <span className="font-semibold"> · {money(f.estimate, f.currency, lang)}</span>}</p>
                    {f.note && <p className="text-sm">{f.note}</p>}
                    <p className={`truncate text-xs ${ui.muted}`}>{[f.customer, f.vehicle, f.identifier].filter(Boolean).join(' · ')}</p>
                    <p className={`text-xs ${ui.muted}`}>
                      {t('fu.since', { date: new Date(f.at).toLocaleDateString(lang) })}
                      {f.contacts > 0 && f.contacted_at ? ` · ${t('fu.contacted', { n: f.contacts, date: new Date(f.contacted_at).toLocaleDateString(lang), by: f.contacted_by ?? '—' })}` : ''}
                    </p>
                  </div>
                </div>
                <div className="flex flex-wrap gap-2">
                  {f.phone && <button type="button" onClick={() => void remind(f)} className={`${ui.btnPrimary} !py-1.5 text-xs`}>💬 {t('fu.remind')}</button>}
                  <button type="button" onClick={() => onOpen(f.wo_id)} className={`${ui.btnGhost} !py-1.5 text-xs`}>{t('fu.openOrder')}</button>
                  {canDismiss && <button type="button" onClick={() => void dismiss(f)} className="px-2 text-xs font-semibold text-red-600 cursor-pointer dark:text-red-400">{t('fu.dismiss')}</button>}
                </div>
              </Card>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
