'use client';
// Servicio técnico: cobro de revisión, "el cliente no aprobó" y prueba de funciones del equipo antes y después de reparar.
// El cobro de revisión y el cierre sin reparar sirven a todo rubro con órdenes (también al taller mecánico);
// la prueba de funciones es propia del servicio técnico (perfil devices); su lista (TestsChecklist) la usa también la compra de usados.
import { useState } from 'react';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { parseAmount } from '../../_nucleo/datos/format';
import { TESTS, type Call, type Detail, type Perms, type TestResult } from './tipos';

const DECIDE: Detail['status'][] = ['received', 'diagnosing', 'waiting_approval'];

/** Cobro de revisión y cierre sin reparar */
export function RepairFee({ d, perms, busy, fmt, call }: { d: Detail; perms: Perms; busy: boolean; fmt: (n: number) => string; call: Call }) {
  const { t } = useT();
  const [edit, setEdit] = useState<string | null>(null);
  const [ask, setAsk] = useState(false);
  const r = d.repair;
  const can = !d.invoiced && !r.declined && DECIDE.includes(d.status);
  const n = edit === null ? 0 : edit.trim() === '' ? 0 : parseAmount(edit);
  const bad = Number.isNaN(n) || n < 0;
  if (r.declined) {
    return <p className="rounded-xl bg-amber-50 p-3 text-sm font-semibold text-amber-800 dark:bg-amber-500/10 dark:text-amber-300">🚫 {t(r.fee > 0 ? 'shop.declinedFee' : 'shop.declinedFree', { fee: fmt(r.fee) })}</p>;
  }
  if (!can || (!perms.diag_fee && !perms.decline && r.fee <= 0)) return null;
  return (
    <Card className="space-y-3">
      <div className="flex items-center justify-between gap-2">
        <p className="text-sm"><b>{t('shop.fee')}:</b> {fmt(r.fee)}</p>
        {perms.diag_fee && edit === null && <button type="button" onClick={() => setEdit(r.fee > 0 ? String(Number(r.fee)) : '')} className={`${ui.btnGhost} !px-3 !py-1.5 text-xs`}>{t('shop.change')}</button>}
      </div>
      {edit !== null && (
        <div className="flex gap-2">
          <input inputMode="decimal" autoFocus value={edit} onChange={(e) => setEdit(e.target.value)} placeholder="0" className={`${ui.input} flex-1`} />
          <button type="button" onClick={() => setEdit(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
          <button type="button" disabled={busy || bad} onClick={async () => { if (await call('wo_set_fee', { p_wo: d.id, p_fee: n }, t('shop.saved'))) setEdit(null); }} className={ui.btnPrimary}>✓</button>
        </div>
      )}
      <p className={`text-xs ${ui.muted}`}>{t('shop.feeHint')}</p>
      {perms.decline && (ask ? (
        <div className="grid grid-cols-2 gap-2">
          <button type="button" onClick={() => setAsk(false)} className={ui.btnGhost}>{t('prod.cancel')}</button>
          <button type="button" disabled={busy} onClick={async () => { if (await call('wo_decline', { p_wo: d.id, p_label: t('shop.feeLine') }, t('shop.saved'))) setAsk(false); }}
            className={`${ui.btnPrimary} !bg-amber-600`}>{t(r.fee > 0 ? 'shop.declineFee' : 'shop.declineFree', { fee: fmt(r.fee) })}</button>
        </div>
      ) : (
        <button type="button" onClick={() => setAsk(true)} className={`${ui.btnGhost} w-full`}>🚫 {t('shop.decline')}</button>
      ))}
    </Card>
  );
}

/** Prueba de funciones del equipo: al recibir (antes) y al terminar (después). Respalda ante reclamos */
export function FunctionTests({ d, perms, busy, call }: { d: Detail; perms: Perms; busy: boolean; call: Call }) {
  const { t } = useT();
  const tests = d.repair.tests;
  const open = !['delivered', 'cancelled'].includes(d.status);
  const canAfter = ['in_progress', 'done'].includes(d.status) && !d.repair.declined;
  const [stage, setStage] = useState<'before' | 'after' | null>(null);
  const [draft, setDraft] = useState<Record<string, TestResult>>({});
  if (!perms.tests && !tests.before && !tests.after) return null;
  const start = (s: 'before' | 'after') => { setDraft({ ...(tests[s] ?? {}) }); setStage(s); };
  return (
    <Card className="space-y-3">
      <h3 className="font-bold">🧪 {t('shop.tests')}</h3>
      {stage ? (
        <div className="space-y-2">
          <p className={`text-xs font-bold ${ui.muted}`}>{t(stage === 'before' ? 'shop.testsBefore' : 'shop.testsAfter')}</p>
          <TestsChecklist value={draft} onChange={setDraft} />
          <div className="grid grid-cols-2 gap-2">
            <button type="button" onClick={() => setStage(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
            <button type="button" disabled={busy} onClick={async () => { if (await call('wo_set_tests', { p_wo: d.id, p_stage: stage, p_tests: draft }, t('shop.saved'))) setStage(null); }} className={ui.btnPrimary}>{t('shop.saveTests')}</button>
          </div>
        </div>
      ) : <>
        <TestsSummary tests={tests} />
        {perms.tests && open && (
          <div className="grid grid-cols-2 gap-2">
            <button type="button" onClick={() => start('before')} className={ui.btnGhost}>{t('shop.testsBefore')}</button>
            <button type="button" disabled={!canAfter} onClick={() => start('after')} className={ui.btnGhost}>{t('shop.testsAfter')}</button>
          </div>
        )}
      </>}
    </Card>
  );
}

const MARK: Record<TestResult, string> = { ok: '✅', fail: '❌', na: '➖' };

/** Almacenaje de un equipo no retirado (lo fija la empresa): cuánto corre, cobrarlo en caja si la orden ya se facturó, o perdonarlo.
 *  Sin facturar, se agrega solo al facturar. Equipo abandonado: a dónde fue. */
export function StorageBox({ d, perms, busy, fmt, call }: { d: Detail; perms: Perms; busy: boolean; fmt: (n: number) => string; call: Call }) {
  const { t, lang } = useT();
  const r = d.repair;
  if (r.abandoned) {
    return <p className="rounded-xl bg-slate-100 p-3 text-sm font-semibold dark:bg-slate-800">📦 {t('aband.info', { dest: t(`aband.${r.abandoned.destination}`), date: new Date(r.abandoned.at).toLocaleDateString(lang), by: r.abandoned.by ?? '—' })}</p>;
  }
  const s = r.storage;
  const pendingApart = r.storage_order && r.storage_order.due > 0;
  if ((!s || s.due <= 0) && !pendingApart) return null;
  return (
    <Card className="space-y-2">
      <h3 className="font-bold">🗄️ {t('stor.title')}</h3>
      {s && s.due > 0 && <p className="text-sm">{t('stor.running', { days: s.days, fee: fmt(s.fee), amount: fmt(s.due) })}</p>}
      {s && s.due > 0 && !d.invoiced && <p className={`text-xs ${ui.muted}`}>{t('stor.onInvoice')}</p>}
      {pendingApart && <p className="text-sm font-semibold">{t('stor.apart', { amount: fmt(r.storage_order!.due) })}</p>}
      <div className="flex flex-wrap gap-2">
        {s && s.due > 0 && d.invoiced && perms.invoice && (
          <button type="button" disabled={busy} onClick={() => call('wo_storage_bill', { p_wo: d.id }, t('stor.billed'))} className={`${ui.btnPrimary} !py-2 text-sm`}>💵 {t('stor.bill')}</button>
        )}
        {s && s.due > 0 && perms.storage_waive && (
          <button type="button" disabled={busy} onClick={() => call('wo_storage_waive', { p_wo: d.id }, t('stor.waived'))} className={`${ui.btnGhost} !py-2 text-sm`}>{t('stor.waive')}</button>
        )}
      </div>
    </Card>
  );
}

/** Lista para marcar la prueba de funciones (orden de servicio y compra de usados): ✅ ❌ ➖ por función */
export function TestsChecklist({ value, onChange }: {
  value: Record<string, TestResult>; onChange: (next: Record<string, TestResult>) => void;
}) {
  const { t } = useT();
  return (
    <ul className="divide-y divide-slate-100 text-sm dark:divide-slate-800">
      {TESTS.map((k) => (
        <li key={k} className="flex items-center justify-between gap-2 py-1.5">
          <span className="min-w-0 truncate">{t(`shop.ts.${k}` as DictKey)}</span>
          <span className="flex shrink-0 gap-1">
            {(['ok', 'fail', 'na'] as TestResult[]).map((v) => (
              <button key={v} type="button" onClick={() => onChange({ ...value, [k]: v })} aria-label={t(`shop.tr.${v}` as DictKey)}
                className={`h-8 w-9 rounded-lg text-sm cursor-pointer ${value[k] === v ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>{MARK[v]}</button>
            ))}
          </span>
        </li>
      ))}
    </ul>
  );
}

/** Resultado de la prueba de funciones (también en el enlace del cliente y la orden impresa) */
export function TestsSummary({ tests }: { tests: Detail['repair']['tests'] }) {
  const { t } = useT();
  const rows = TESTS.filter((k) => tests.before?.[k] || tests.after?.[k]);
  if (rows.length === 0) return null;
  return (
    <table className="w-full text-sm">
      <thead>
        <tr className={`text-xs ${ui.muted}`}>
          <th className="py-1 text-left font-semibold">{t('shop.tests')}</th>
          <th className="w-20 py-1 text-center font-semibold">{t('shop.before')}</th>
          <th className="w-20 py-1 text-center font-semibold">{t('shop.after')}</th>
        </tr>
      </thead>
      <tbody>
        {rows.map((k) => (
          <tr key={k} className="border-t border-slate-100 dark:border-slate-800">
            <td className="py-1">{t(`shop.ts.${k}` as DictKey)}</td>
            <td className="py-1 text-center">{tests.before?.[k] ? MARK[tests.before[k]!] : ''}</td>
            <td className="py-1 text-center">{tests.after?.[k] ? MARK[tests.after[k]!] : ''}</td>
          </tr>
        ))}
      </tbody>
    </table>
  );
}
