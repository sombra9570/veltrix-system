'use client';
import { useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { parseOptionalAmount } from '../../_nucleo/datos/format';
import { friendlyError } from '../../_nucleo/datos/errores';

// Conteo físico: se anota lo contado de varios productos y se ajusta solo lo que difiere, con un único motivo.
type CountItem = { id: string; name: string; unit: string; qty: number };

export function ConteoTab({ branchId, items, onDone, notify }: {
  branchId: string; items: CountItem[]; onDone: () => void; notify: (ok: boolean, text: string) => void;
}) {
  const { t, lang } = useT();
  const [counted, setCounted] = useState<Record<string, string>>({});
  const [note, setNote] = useState('');
  const [busy, setBusy] = useState(false);

  const fmt = (n: number) => Number(n).toLocaleString(lang, { maximumFractionDigits: 3 });
  const changes = items.flatMap((i) => {
    const v = parseOptionalAmount(counted[i.id] ?? '');
    return v !== null && v >= 0 && v !== Number(i.qty) ? [{ product_id: i.id, counted: v }] : [];
  });

  const apply = async () => {
    if (changes.length === 0) { notify(false, t('inv.count.nothing')); return; }
    if (!note.trim()) { notify(false, t('inv.noteRequired')); return; }
    setBusy(true);
    try {
      const n = await rpc<number>('inv_count', { p_branch: branchId, p_items: changes, p_note: note.trim() });
      setCounted({}); setNote('');
      notify(true, t('inv.count.done', { n }));
      onDone();
    } catch (e) { notify(false, friendlyError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  return (
    <Card className="space-y-4">
      <div>
        <h2 className="font-bold">{t('inv.count.title')}</h2>
        <p className={`text-xs ${ui.muted}`}>{t('inv.count.hint')}</p>
      </div>
      <div className="space-y-2">
        <div className={`hidden grid-cols-[1fr_7rem_8rem] gap-2 text-xs font-semibold sm:grid ${ui.muted}`}>
          <span>{t('inv.product')}</span><span>{t('inv.count.system')}</span><span>{t('inv.count.counted')}</span>
        </div>
        {items.map((i) => (
          <div key={i.id} className="grid grid-cols-[1fr_6rem] items-center gap-2 sm:grid-cols-[1fr_7rem_8rem]">
            <p className="truncate text-sm font-semibold max-sm:col-span-2">{i.name}</p>
            <p className={`text-sm ${ui.muted}`}>{fmt(i.qty)} {i.unit}</p>
            <input inputMode="decimal" value={counted[i.id] ?? ''} placeholder={t('inv.count.counted')} aria-label={`${t('inv.count.counted')}: ${i.name}`}
              onChange={(e) => setCounted({ ...counted, [i.id]: e.target.value })} className={ui.input} />
          </div>
        ))}
      </div>
      <div>
        <label className={ui.label}>{t('inv.adjustReason')}</label>
        <input value={note} maxLength={200} onChange={(e) => setNote(e.target.value)} placeholder={t('inv.adjustReasonPh')} className={ui.input} />
      </div>
      <button type="button" disabled={busy || changes.length === 0} onClick={apply} className={`${ui.btnPrimary} max-sm:w-full`}>
        {busy ? t('common.wait') : t('inv.count.apply')}
      </button>
    </Card>
  );
}
