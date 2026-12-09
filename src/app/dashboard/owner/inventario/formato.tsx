'use client';
import { useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { friendlyError } from '../../_nucleo/datos/errores';

// Formato de inventario de la empresa: cómo se valoriza el costo y si se controla por lote y vencimiento.
export type Costing = 'avg' | 'fifo' | 'last';
export type InvSettings = { costing: Costing; lots: boolean; can_edit: boolean };

const METHODS: Costing[] = ['avg', 'fifo', 'last'];

export function useInvSettings(branchId: string) {
  const [res, setRes] = useState<{ branch: string; value: InvSettings } | null>(null);
  useEffect(() => {
    if (!branchId) return;
    rpc<InvSettings>('inv_settings', { p_branch: branchId }).then((value) => setRes({ branch: branchId, value })).catch(() => undefined);
  }, [branchId]);
  const settings = res?.branch === branchId ? res.value : null;
  const update = (value: InvSettings) => setRes({ branch: branchId, value });
  return [settings, update] as const;
}

export function FormatoInventario({ branchId, settings, onChange, notify }: {
  branchId: string; settings: InvSettings; onChange: (s: InvSettings) => void; notify: (ok: boolean, text: string) => void;
}) {
  const { t } = useT();
  const [busy, setBusy] = useState(false);

  const save = async (costing: Costing, lots: boolean) => {
    setBusy(true);
    try {
      onChange(await rpc<InvSettings>('inv_settings_set', { p_branch: branchId, p_costing: costing, p_lots: lots }));
      notify(true, t('inv.fmt.saved'));
    } catch (e) { notify(false, friendlyError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  return (
    <Card className="space-y-5">
      <h2 className="font-bold">{t('inv.fmt.title')}</h2>
      <div className="space-y-2">
        <p className={ui.label}>{t('inv.fmt.costing')}</p>
        {METHODS.map((m) => (
          <label key={m} className={`flex cursor-pointer items-start gap-3 rounded-xl border p-3 ${settings.costing === m ? 'border-blue-600' : 'border-slate-300 dark:border-slate-700'}`}>
            <input type="radio" name="inv-costing" checked={settings.costing === m} disabled={busy} onChange={() => save(m, settings.lots)} className="mt-1" />
            <span>
              <span className="block text-sm font-semibold">{t(`inv.fmt.${m}` as 'inv.fmt.avg')}</span>
              <span className={`block text-xs ${ui.muted}`}>{t(`inv.fmt.${m}.d` as 'inv.fmt.avg.d')}</span>
            </span>
          </label>
        ))}
      </div>
      <label className={`flex cursor-pointer items-start gap-3 rounded-xl border p-3 ${settings.lots ? 'border-blue-600' : 'border-slate-300 dark:border-slate-700'}`}>
        <input type="checkbox" checked={settings.lots} disabled={busy} onChange={(e) => save(settings.costing, e.target.checked)} className="mt-1" />
        <span>
          <span className="block text-sm font-semibold">{t('inv.fmt.lots')}</span>
          <span className={`block text-xs ${ui.muted}`}>{t('inv.fmt.lots.d')}</span>
        </span>
      </label>
    </Card>
  );
}
