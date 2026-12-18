'use client';
// Farmacia: libro de controlados de la sucursal (permiso "Libro de controlados").
// La base arma el libro (controlled_book): cada dispensación de un controlado con su receta, médico, paciente y quién vendió.
import { useCallback, useEffect, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { Loading } from '../../_nucleo/interfaz/fit';
import { friendlyError } from '../../_nucleo/datos/errores';
import { addDays } from '../../_nucleo/ventas/punto-de-venta/tipos';

type Entry = {
  at: string; product: string; ingredient: string | null; unit: string; qty: number;
  rx: string; doctor: string; patient: string | null; by: string | null;
  receipt_no: number | null; order_id: string; status: string;
};

export function LibroControlados({ branchId }: { branchId: string }) {
  const { t, lang } = useT();
  const [from, setFrom] = useState(addDays(-30));
  const [to, setTo] = useState(addDays(0));
  const [res, setRes] = useState<{ key: string; rows: Entry[] | null; err: string } | null>(null);
  const key = `${branchId}|${from}|${to}`;

  const load = useCallback(() => {
    rpc<Entry[]>('controlled_book', { p_branch: branchId, p_from: from, p_to: to })
      .then((rows) => setRes({ key, rows: rows ?? [], err: '' }))
      .catch((e) => setRes({ key, rows: null, err: friendlyError((e as Error).message, t) }));
  }, [branchId, from, to, key, t]);
  useEffect(() => { load(); }, [load]);

  const when = (at: string) => new Date(at).toLocaleString(lang, { dateStyle: 'short', timeStyle: 'short' });
  const qty = (n: number) => Number(n).toLocaleString(lang, { maximumFractionDigits: 3 });

  const exportCsv = (rows: Entry[]) => {
    const q = (v: string | number) => `"${String(v).replace(/"/g, '""')}"`;
    const table: (string | number)[][] = [
      [t('book.title')], [t('sales.from'), from], [t('sales.to'), to], [],
      [t('book.date'), t('inv.product'), t('prod.ingredient'), t('inv.qty'), t('rx.number'), t('rx.doctor'), t('rx.patient'), t('book.by'), t('book.receipt')],
      ...rows.map((r) => [when(r.at), r.product, r.ingredient ?? '', qty(r.qty), r.rx, r.doctor, r.patient ?? '', r.by ?? '',
        `${r.receipt_no ?? ''}${r.status === 'cancelled' ? ` (${t('rc.voided')})` : ''}`]),
    ];
    const csv = '\uFEFF' + table.map((row) => row.map(q).join(',')).join('\r\n');
    const url = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' }));
    const a = document.createElement('a');
    a.href = url; a.download = `veltrix-libro-controlados-${from}_${to}.csv`; a.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  };

  const rows = res?.key === key ? res.rows : undefined;
  return (
    <div className="space-y-3">
      <div className="flex flex-wrap items-end gap-2">
        <div>
          <label className={ui.label}>{t('sales.from')}</label>
          <input type="date" value={from} max={to} onChange={(e) => e.target.value && setFrom(e.target.value)} className={ui.input} />
        </div>
        <div>
          <label className={ui.label}>{t('sales.to')}</label>
          <input type="date" value={to} min={from} onChange={(e) => e.target.value && setTo(e.target.value)} className={ui.input} />
        </div>
        {rows && rows.length > 0 && (
          <button type="button" onClick={() => exportCsv(rows)} className={`${ui.btnGhost} max-sm:w-full`}>⬇️ {t('rep.export')}</button>
        )}
      </div>
      {res?.key !== key ? <Loading /> : res.err ? (
        <Card><p className="text-sm text-red-600 dark:text-red-400">{res.err}</p></Card>
      ) : !rows?.length ? (
        <Card><p className={`text-sm ${ui.muted}`}>{t('book.none')}</p></Card>
      ) : (
        <Card className="divide-y divide-slate-200 !p-0 dark:divide-slate-800">
          {rows.map((r, i) => (
            <div key={`${r.order_id}-${i}`} className={`flex items-start justify-between gap-3 p-3 ${r.status === 'cancelled' ? 'opacity-60' : ''}`}>
              <div className="min-w-0">
                <p className="truncate text-sm font-semibold">{r.product}{r.ingredient ? <span className={`font-normal ${ui.muted}`}> · {r.ingredient}</span> : null}</p>
                <p className={`text-xs ${ui.muted}`}>℞ {r.rx} · {r.doctor} · {t('rx.patient')}: {r.patient ?? '—'}</p>
                <p className={`text-xs ${ui.muted}`}>{when(r.at)}{r.by ? ` · ${r.by}` : ''}{r.receipt_no ? ` · ${t('book.receipt')} ${r.receipt_no}` : ''}{r.status === 'cancelled' ? ` · ${t('rc.voided')}` : ''}</p>
              </div>
              <span className="shrink-0 text-sm font-bold">{qty(r.qty)} {r.unit}</span>
            </div>
          ))}
        </Card>
      )}
    </div>
  );
}
