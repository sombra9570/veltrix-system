'use client';
import Link from 'next/link';
import { useT } from '../../i18n';
import type { DictKey } from '../../i18n/es';

/**
 * Aviso cuando el plan no deja activar otro tipo de trabajador: dice por qué (cuántos permite y cuáles ya usa)
 * y ofrece mejorar el plan. Sale solo al intentar activar, no fijo en pantalla.
 */
export function RoleLimitNotice({ role, max, active, plan, onClose }: {
  role: string; max: number | null; active: string[]; plan: string; onClose?: () => void;
}) {
  const { t } = useT();
  const label = (r: string) => t(`role.${r}` as DictKey);
  return (
    <div role="alert" className="space-y-2 rounded-xl border border-amber-300 bg-amber-50 p-3 text-sm text-amber-900 dark:border-amber-500/30 dark:bg-amber-500/10 dark:text-amber-200">
      <p className="font-bold">⚠️ {t('plan.roleLimitTitle', { role: label(role) })}</p>
      <p>{t('plan.roleLimitWhy', { plan, max: max ?? active.length, used: active.length, list: active.map(label).join(', ') })}</p>
      <div className="flex flex-wrap items-center gap-2">
        <Link href="/dashboard/owner/plan" className="rounded-lg bg-blue-600 px-3 py-2 text-sm font-bold text-white">💳 {t('plan.upgrade')}</Link>
        {onClose && <button type="button" onClick={onClose} className="px-2 py-2 text-xs font-semibold underline cursor-pointer">{t('pos.close')}</button>}
      </div>
    </div>
  );
}

/** Lee el máximo del error PLAN_ROLES_LIMIT:<n> */
export function roleLimitOf(message: string): number | null | undefined {
  const m = /PLAN_ROLES_LIMIT(?::(\d+))?/.exec(message);
  if (!m) return undefined;
  return m[1] ? Number(m[1]) : null;
}
