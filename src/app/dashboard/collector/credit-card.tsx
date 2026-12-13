'use client';
import { useLayoutEffect, useMemo, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { ui } from '../../site-header';
import { useT } from '../../i18n';
import type { DictKey } from '../../i18n/es';
import { parseAmount } from '../_nucleo/datos/format';
import { rpc } from '../../../lib/supabase';
import { IconClose } from '../../icons';

/* ------------------------------------------------------------------
 * Tarjeta de cobro: una casilla por cuota, numeradas del 1 al total elegido al dar el crédito.
 *  - Se marcan en orden: tocar una casilla selecciona desde la primera pendiente hasta ella.
 *  - Abono: un monto libre que llena las casillas en orden; la que queda a medias guarda lo abonado
 *    y se completa con el siguiente pago.
 *  - Cada casilla pagada muestra su número y la fecha en que se completó.
 * ------------------------------------------------------------------ */
export type Inst = { id: string; n: number; due: string; amount: number; paid: number; last_at: string | null };
export type Credit = { id: string; created: string; total: number; every_days: number | null; installments: Inst[] };
export type Freq = 'daily' | 'weekly' | 'biweekly' | 'monthly';
export type Method = 'cash' | 'qr_transfer' | 'card';

export const freqOf = (c: Credit): Freq => {
  const d = c.every_days ?? 30;
  return d <= 3 ? 'daily' : d <= 10 ? 'weekly' : d <= 20 ? 'biweekly' : 'monthly';
};

const r2 = (n: number) => Math.round(n * 100) / 100;
const bal = (i: Inst) => r2(Number(i.amount) - Number(i.paid));

/** Reparte un pago en las cuotas, en orden (igual que el servidor) */
/** Cuotas liquidadas: un color pastel por cuota, 4 distintos en secuencia */
const PAID_TONES = [
  'border-emerald-400 bg-emerald-300 text-emerald-950 dark:border-emerald-300 dark:bg-emerald-500 dark:text-white',
  'border-sky-400 bg-sky-300 text-sky-950 dark:border-sky-300 dark:bg-sky-500 dark:text-white',
  'border-[#c9ae78] bg-[#e3cc9c] text-stone-900 dark:border-amber-200 dark:bg-amber-300 dark:text-slate-900',
  'border-teal-400 bg-teal-300 text-teal-950 dark:border-teal-300 dark:bg-teal-500 dark:text-white',
];
const PAID_DOTS = ['bg-emerald-400', 'bg-sky-400', 'bg-[#d4ba86]', 'bg-teal-400'];
/** Ancho máximo de una casilla: con pocas cuotas no se estiran hasta quedar enormes */
const CASILLA_MAX = 96;
const HUECO = 8;
/** Filas parejas se prefieren mientras las casillas no queden más chicas que este tanto del tamaño máximo posible */
const PAREJO_MIN = 0.75;

/** Reparte las casillas en el espacio disponible: elige las columnas que dan casillas más grandes
 *  y las agranda o achica para que entren todas, sean 6 cuotas o 120, sin desplazar la pantalla. */
function useCuadricula(n: number) {
  const ref = useRef<HTMLDivElement>(null);
  const [dim, setDim] = useState<{ cols: number; size: number } | null>(null);
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el) return;
    const calc = () => {
      const w = el.clientWidth, h = el.clientHeight;
      if (!w || !h || n < 1) return;
      const rowsOf = (c: number) => Math.ceil(n / c);
      const all = Array.from({ length: n }, (_, k) => {
        const c = k + 1, rows = rowsOf(c);
        return { cols: c, size: Math.min((w - (c - 1) * HUECO) / c, (h - (rows - 1) * HUECO) / rows, CASILLA_MAX) };
      });
      const largest = (xs: typeof all) => xs.reduce((a, b) => (b.size >= a.size - 0.01 ? b : a)); // a igual tamaño, más columnas
      const best = largest(all);
      // Filas parejas (24 → 4 × 6, 30 → 5 × 6, 4 → 2 × 2) mientras las casillas no queden mucho más chicas
      const even = all.filter((x) => n % x.cols === 0 && x.size >= best.size * PAREJO_MIN);
      // En vertical, columnas hacia abajo (no más columnas que filas)
      const vertical = h >= w * 0.75 ? even.filter((x) => x.cols <= rowsOf(x.cols)) : [];
      const pick = vertical.length ? largest(vertical) : even.length ? largest(even) : best;
      setDim({ cols: pick.cols, size: Math.max(14, Math.floor(pick.size)) });
    };
    calc();
    const ro = new ResizeObserver(calc);
    ro.observe(el);
    return () => ro.disconnect();
  }, [n]);
  return { ref, dim };
}

/** Periodo de una cuota cobrada: cuántas liquidaciones ocurrieron antes de su cobro */
const periodOf = (at: string, liqs: string[]) => { const t = new Date(at.length === 10 ? at + 'T12:00:00' : at).getTime(); return liqs.filter((l) => new Date(l).getTime() < t).length; };

export function applyPayment(c: Credit, amount: number, at: string): Credit {
  let left = amount;
  const installments = [...c.installments].sort((a, b) => a.n - b.n).map((i) => {
    const b = bal(i);
    if (left <= 0 || b <= 0) return i;
    const take = Math.min(left, b);
    left = r2(left - take);
    return { ...i, paid: r2(Number(i.paid) + take), last_at: at };
  });
  return { ...c, installments };
}

export function CreditCard({ credit, today, fmt, onSave, readOnly = false, onReverse, liqs, tone = 'ok', payKinds }: {
  /** Estado de atraso del crédito (regla por frecuencia): pinta el borde interior */
  tone?: 'red' | 'amber' | 'ok';
  /** Fechas de las liquidaciones de la ruta: cada periodo entre liquidaciones lleva su color */
  liqs?: string[];
  credit: Credit; today: string; fmt: (n: number) => string;
  onSave: (amount: number, method: Method, kind?: 'installment' | 'partial') => void; readOnly?: boolean;
  /** Solo el supervisor lo usa: qué tipos de cobro tiene permitidos (cuota completa / abono). Sin esto, ambos. */
  payKinds?: { installment: boolean; partial: boolean };
  /** Borrar cuota = revertir un cobro ya hecho; solo si quien mira tiene ese permiso */
  onReverse?: (ns: number[]) => Promise<void> | void;
}) {
  const { t, lang } = useT();
  const canInst = payKinds?.installment !== false;
  const canPart = payKinds?.partial !== false;
  const list = useMemo(() => [...credit.installments].sort((a, b) => a.n - b.n), [credit]);
  const firstOpen = list.findIndex((i) => bal(i) > 0);
  const [upTo, setUpTo] = useState(-1);          // índice de la última casilla seleccionada
  const [abono, setAbono] = useState<string | null>(null);
  const [method, setMethod] = useState<Method>('cash');
  const [revSel, setRevSel] = useState<number[]>([]); // cuotas pagadas marcadas para borrar (varias a la vez)
  const [revBusy, setRevBusy] = useState(false);
  const [hist, setHist] = useState<{ amount: number; at: string; method: string }[] | null>(null);
  const openAbono = () => {
    setUpTo(-1); setAbono('');
    setHist(null);
    rpc<{ amount: number; at: string; method: string }[]>('credit_abonos', { p_order: credit.id }).then((h) => setHist(h ?? [])).catch(() => setHist([]));
  };

  const open = list.reduce((s, i) => s + Math.max(0, bal(i)), 0);
  const paidCount = list.filter((i) => bal(i) <= 0).length;
  const selAmount = upTo >= firstOpen && firstOpen >= 0 ? r2(list.slice(firstOpen, upTo + 1).reduce((s, i) => s + bal(i), 0)) : 0;
  const abonoN = abono === null ? NaN : parseAmount(abono);
  const amount = abono !== null ? (Number.isNaN(abonoN) ? 0 : r2(abonoN)) : selAmount;
  const invalid = amount <= 0 || amount > r2(open);
  const { ref: gridRef, dim } = useCuadricula(list.length);
  const preview = useMemo(() => (abono !== null && !invalid ? applyPayment(credit, amount, '') : null), [abono, invalid, credit, amount]);

  const tap = (idx: number) => {
    if (readOnly || firstOpen < 0 || idx < firstOpen) return;
    setAbono(null);
    setUpTo((u) => (u === idx ? idx - 1 : idx)); // tocar la última seleccionada la quita
  };
  const reset = () => { setUpTo(-1); setAbono(null); };
  const short = (s: string) => new Date(s.length === 10 ? s + 'T12:00:00' : s).toLocaleDateString(lang, { day: '2-digit', month: '2-digit' });

  return (
    <div className="flex min-h-0 flex-1 flex-col gap-2">
      <div className="flex shrink-0 flex-wrap items-center justify-between gap-2 text-xs">
        <span className="rounded-full bg-blue-100 px-2 py-0.5 font-bold text-blue-700 dark:text-blue-300 dark:bg-blue-500/15">{t(`card.f.${freqOf(credit)}` as DictKey)}</span>
        <span className="font-semibold text-blue-700 dark:text-blue-300">{t('card.progress', { done: paidCount, total: list.length })} · {t('card.owes', { amount: fmt(open) })}</span>
      </div>

      {/* Todas las casillas caben en el espacio que queda: el tamaño se calcula según el alto y el ancho disponibles */}
      <div className="min-h-0 flex-1 rounded-2xl border-2 border-blue-400 bg-blue-50/70 p-2 dark:border-blue-500 dark:bg-slate-950/70">
      <div ref={gridRef} className="flex h-full w-full items-center justify-center">
      {dim && <div className="grid" style={{ gridTemplateColumns: `repeat(${dim.cols}, ${dim.size}px)`, gap: HUECO }}>
        {list.map((i, idx) => {
          const paidOrder = list.slice(0, idx).filter((x) => bal(x) <= 0).length;
          const pv = preview?.installments.find((x) => x.id === i.id);
          const paid = pv ? Number(pv.paid) : Number(i.paid);
          const full = paid >= Number(i.amount) - 0.004;
          const was = bal(i) <= 0;
          const partial = !full && paid > 0;
          const selected = abono === null && firstOpen >= 0 && idx >= firstOpen && idx <= upTo;
          const willFill = !!pv && !was && (full || paid > Number(i.paid));
          const late = !was && i.due < today;
          const cls = was && revSel.includes(i.n) ? 'border-red-500 bg-red-600 text-white'
            : was ? PAID_TONES[(liqs && i.last_at ? periodOf(i.last_at, liqs) : paidOrder) % PAID_TONES.length]
            : selected || willFill ? 'border-blue-500 bg-blue-600 text-white'
            : partial ? 'border-amber-400 bg-amber-50 text-amber-800 dark:border-amber-300 dark:bg-amber-500/25 dark:text-amber-200'
            : late ? 'border-red-500 bg-white text-red-600 dark:bg-slate-950/70 dark:text-red-400'
            : 'border-blue-500 bg-white text-blue-900 dark:border-blue-400/60 dark:bg-slate-950/70 dark:text-blue-100';
          // El borde de todos los cuadros sigue la regla de atrasos de la tarjeta (azul / amarillo / rojo) y no cambia con el color de la liquidación
          const edge = tone === 'red' ? 'border-red-500' : tone === 'amber' ? 'border-amber-400' : 'border-blue-500 dark:border-blue-400';
          const cell = (was && revSel.includes(i.n) ? cls : `${cls.replace(/(?:dark:)?border-(?:\[[^\]]+\]|[a-z]+-\d+(?:\/\d+)?)\s?/g, '')} ${edge}`);
          return (
            <button key={i.id} type="button" onClick={() => (was ? setRevSel((v) => (v.includes(i.n) ? v.filter((x) => x !== i.n) : [...v, i.n])) : tap(idx))} disabled={(was && !onReverse) || (!was && !canInst)}
              title={`${t('card.inst', { n: i.n })} · ${fmt(Number(i.amount))}`}
              style={{ width: dim.size, height: dim.size }}
              className={`relative flex flex-col items-center justify-center overflow-hidden rounded-xl border-2 text-center leading-none shadow-sm transition cursor-pointer disabled:cursor-default ${cell}`}>
              {partial && !selected && !willFill && (
                <span className="absolute inset-x-0 bottom-0 bg-amber-300/60" style={{ height: `${(paid / Number(i.amount)) * 100}%` }} />
              )}
              <span className="relative font-extrabold" style={{ fontSize: Math.max(9, dim.size * 0.4) }}>{i.n}</span>
              {dim.size >= 26 && <span className="relative mt-0.5 font-semibold opacity-90" style={{ fontSize: Math.max(8, dim.size * 0.2) }}>
                {was && i.last_at ? short(i.last_at) : partial && !willFill ? t('card.abono') : short(i.due)}
              </span>}
            </button>
          );
        })}
      </div>}
      </div>
      </div>

      <div className="flex flex-wrap gap-3 text-[11px] text-slate-500">
        <span className="inline-flex items-center gap-1"><span className="inline-flex gap-0.5">{PAID_DOTS.map((d) => <i key={d} className={`h-2.5 w-2.5 rounded-sm ${d}`} />)}</span>{t('card.legPaid')}</span><span>🟦 {t('card.legSel')}</span><span>🟨 {t('card.legPartial')}</span><span className="text-red-500"><span className="inline-block h-3 w-3 rounded-sm border-2 border-current align-[-1px]" /> {t('card.legLate')}</span>
      </div>

      {/* Franja fija: el alto no cambia al tocar casillas, así la tarjeta no se mueve. El aviso de borrar cuotas flota encima de ella. */}
      <div className="relative shrink-0">
      {onReverse && revSel.length > 0 && (
        <div className="absolute inset-x-0 bottom-full z-10 mb-2 space-y-2 rounded-xl border border-red-300 bg-red-50 p-3 text-sm shadow-lg dark:border-red-500/30 dark:bg-slate-900">
          <p className="font-semibold text-red-700 dark:text-red-300">{t('card.delInstHint', { n: [...revSel].sort((a, b) => a - b).join(', ') })}</p>
          <div className="grid grid-cols-2 gap-2">
            <button type="button" disabled={revBusy} onClick={() => setRevSel([])} className={`${ui.btnGhost} !py-2 text-xs`}><IconClose className="inline-block h-4 w-4 align-[-3px]" /> {t('card.cancel')}</button>
            <button type="button" disabled={revBusy}
              onClick={async () => { setRevBusy(true); try { await onReverse([...revSel].sort((a, b) => a - b)); } finally { setRevBusy(false); setRevSel([]); } }}
              className="rounded-xl bg-red-600 px-3 py-2 text-xs font-bold text-white cursor-pointer disabled:opacity-50">🗑️ {t('card.delInst', { n: [...revSel].sort((a, b) => a - b).join(', ') })}</button>
          </div>
        </div>
      )}
      {!readOnly && (
        <div className={`grid grid-cols-2 gap-2 ${abono === null && amount > 0 ? '' : 'invisible'}`}>
          {(['cash', 'qr_transfer'] as Method[]).map((m) => (
            <button key={m} type="button" onClick={() => setMethod(m)}
              className={`rounded-xl px-2 py-2 text-xs font-bold transition cursor-pointer ${method === m ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
              {t(`cash.m.${m}` as DictKey)}
            </button>
          ))}
        </div>
      )}
      </div>

      {!readOnly && abono !== null && typeof document !== 'undefined' && createPortal(
        <div className="fixed inset-0 z-[1000] flex items-end justify-center bg-black/50 sm:items-center" onClick={() => reset()}>
          <div className="max-h-[92dvh] w-full max-w-md desk:max-w-lg space-y-3 overflow-y-auto rounded-t-2xl bg-white p-4 pb-[max(1rem,env(safe-area-inset-bottom))] shadow-xl dark:bg-slate-900 sm:rounded-2xl" onClick={(e) => e.stopPropagation()}>
            <div className="flex items-center justify-between">
              <h3 className="text-base font-extrabold text-blue-700 dark:text-blue-300">➗ {t('card.abono')}</h3>
              <button type="button" onClick={reset} aria-label={t('pos.close')} className="px-2 cursor-pointer"><IconClose /></button>
            </div>
            <div className="max-h-48 space-y-1 overflow-y-auto rounded-xl bg-slate-50 p-2 text-sm dark:bg-slate-800/50">
              {hist === null ? <p className={`px-1 ${ui.muted}`}>…</p>
                : hist.length === 0 ? <p className={`px-1 ${ui.muted}`}>—</p>
                : hist.map((h, k) => (
                  <div key={k} className="flex items-center justify-between rounded-lg px-2 py-1">
                    <span className="text-blue-900 dark:text-slate-200">{new Date(h.at).toLocaleDateString(lang)}</span>
                    <span className="font-bold text-blue-700 dark:text-blue-300">{fmt(Number(h.amount))}</span>
                  </div>
                ))}
            </div>
            <div>
              <label className={ui.label}>{t('card.abonoAmount')}</label>
              <input inputMode="decimal" autoFocus value={abono} onChange={(e) => setAbono(e.target.value)} className={`${ui.input} text-xl font-bold`} />
              {amount > r2(open) && <p className="mt-1 text-sm font-semibold text-red-600 dark:text-red-400">{t('cash.exceeds')}</p>}
              <p className={`mt-1 text-xs ${ui.muted}`}>{t('card.abonoHint')}</p>
            </div>
            <div className="grid grid-cols-2 gap-2">
              {(['cash', 'qr_transfer'] as Method[]).map((m) => (
                <button key={m} type="button" onClick={() => setMethod(m)}
                  className={`rounded-xl px-2 py-2 text-xs font-bold transition cursor-pointer ${method === m ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
                  {t(`cash.m.${m}` as DictKey)}
                </button>
              ))}
            </div>
            <button type="button" disabled={invalid} onClick={() => { onSave(amount, method, 'partial'); reset(); }}
              className={`${ui.btnPrimary} w-full text-sm`}>💾 {t('card.save')}{invalid ? '' : ` ${fmt(amount)}`}</button>
          </div>
        </div>,
        document.body,
      )}

      {!readOnly && <div className={`grid gap-2 ${canInst && canPart ? 'grid-cols-2' : 'grid-cols-1'}`}>
        {canPart && <button type="button" disabled={firstOpen < 0} onClick={openAbono}
          className={`${ui.btnGhost} !px-2 text-sm`}>➗ {t('card.abono')}</button>}
        {canInst && <button type="button" disabled={invalid} onClick={() => { onSave(amount, method, 'installment'); reset(); }}
          className={`${ui.btnPrimary} !px-2 text-sm`}>💾 {t('card.save')}{invalid ? '' : ` ${fmt(amount)}`}</button>}
      </div>}
    </div>
  );
}
