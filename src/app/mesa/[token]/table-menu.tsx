'use client';
import { Fragment, useCallback, useEffect, useMemo, useState } from 'react';
import Link from 'next/link';
import { supabase } from '../../../lib/supabase';
import { useT } from '../../i18n';
import { ui } from '../../site-header';
import { storeImageUrl, storeThumbUrl } from '../../dashboard/_nucleo/datos/image';
import { Spinner } from '../../spinner';
import { IconClose } from '../../icons';
import { ModsPicker, modsError, pickedKey, type Mod, type Picked } from '../../dashboard/_rubros/restaurante/mods';
import { BookNav, cartaPages, cartaView, HeadingTitle, SectionTitle, PAGE_TURN_CSS, PageBackdrop, sectionBg, SectionTabs, type StoreHeading } from '../../tienda/headings';
import { pushNotify } from '../../push-client';
import { useDelNavegador, leerAlmacen } from '../../../lib/hooks';

type Product = { id: string; name: string; price: number; type: string; description: string | null; photo: string | null; unit: string; available: boolean; left?: number | null; heading?: string | null; mods?: Mod[] };
type Menu = { table: string; name: string; logo: string | null; currency: string; products: Product[]; headings?: StoreHeading[]; page_bg?: string | null; carta_mode?: string };
type Line = { p: Product; qty: number; opts?: Picked | null };
const lkey = (l: Line) => `${l.p.id}|${pickedKey(l.opts)}`;
const lprice = (l: Line) => Number(l.p.price) + Number(l.opts?.delta ?? 0);
type Status = { status: 'pending' | 'accepted' | 'rejected'; pay_method: 'qr' | 'cash' | null; reject_reason: string | null; total: number; has_qr: boolean; qr_note: string | null };

/** Menú de la mesa: el cliente escanea el QR, arma su pedido y lo envía a caja. No necesita cuenta. */
export function TableMenu({ token }: { token: string }) {
  const { t, lang } = useT();
  const [menu, setMenu] = useState<Menu | null | undefined>(undefined);
  const [q, setQ] = useState('');
  const [secIdx, setSecIdx] = useState(0); // sección de la carta que se está viendo
  const [cart, setCart] = useState<Line[]>([]);
  const [open, setOpen] = useState(false);
  const [name, setName] = useState('');
  const [note, setNote] = useState('');
  const [pay, setPay] = useState<'qr' | 'cash'>('cash');
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');
  // Pedido en curso: el de esta visita, o el guardado en el teléfono (si recargó la página)
  const [reqHere, setReqId] = useState<string | null | undefined>(undefined);
  const [status, setStatus] = useState<Status | null>(null);
  const [qrUrl, setQrUrl] = useState<string | null>(null);
  const REQ_KEY = `vx_mesa_req_${token}`;
  const reqSaved = useDelNavegador(() => leerAlmacen(REQ_KEY), null);
  const reqId = reqHere !== undefined ? reqHere : reqSaved;

  useEffect(() => {
    supabase.rpc('public_table_menu', { p_token: token }).then(({ data }) => setMenu((data as Menu | null) ?? null));
  }, [token]);

  const currency = menu?.currency;
  const fmt = useCallback((n: number) => {
    try { return new Intl.NumberFormat(lang, { style: 'currency', currency: currency ?? 'USD' }).format(n); }
    catch { return `${currency ?? ''} ${n.toFixed(2)}`; }
  }, [lang, currency]);

  // Mientras hay un pedido en curso, consulta cada pocos segundos cómo va
  useEffect(() => {
    if (!reqId) return;
    let stop = false;
    const tick = async () => {
      const { data } = await supabase.rpc('public_table_status', { p_token: token, p_request: reqId });
      if (stop) return;
      const s = data as Status | null;
      if (!s) { try { localStorage.removeItem(REQ_KEY); } catch { /* */ } setReqId(null); return; }
      setStatus(s);
    };
    tick();
    // Aviso en vivo cuando el local cambia el estado; el reloj lento es solo un respaldo
    const ch = supabase.channel(`req:${reqId}`).on('broadcast', { event: 'ping' }, () => { if (document.visibilityState === 'visible') tick(); }).subscribe();
    const id = setInterval(() => { if (document.visibilityState === 'visible') tick(); }, 90_000);
    return () => { stop = true; clearInterval(id); void supabase.removeChannel(ch); };
  }, [reqId, token, REQ_KEY]);

  // Si caja pidió pagar por QR, trae la imagen del QR del negocio
  useEffect(() => {
    if (status?.status !== 'accepted' || status.pay_method !== 'qr' || !status.has_qr || !reqId || qrUrl) return;
    fetch(`/api/mesa/qr?token=${encodeURIComponent(token)}&request=${encodeURIComponent(reqId)}`)
      .then((r) => (r.ok ? r.json() : null)).then((j) => { if (j?.url) setQrUrl(j.url); }).catch(() => { /* */ });
  }, [status, reqId, token, qrUrl]);

  const list = useMemo(() => {
    const s = q.trim().toLowerCase();
    const all = menu?.products ?? [];
    return s ? all.filter((p) => p.name.toLowerCase().includes(s) || (p.description ?? '').toLowerCase().includes(s)) : all;
  }, [menu, q]);

  // Plato con opciones (término, tamaño, extras…): el cliente las elige antes de agregarlo
  const [picking, setPicking] = useState<Product | null>(null);
  const addLine = (p: Product, opts: Picked | null) => setCart((c) => {
    const k = `${p.id}|${pickedKey(opts)}`;
    return c.some((l) => lkey(l) === k) ? c.map((l) => (lkey(l) === k ? { ...l, qty: Math.min(20, l.qty + 1) } : l)) : [...c, { p, qty: 1, opts }];
  });
  const add = (p: Product) => (p.mods?.length ? setPicking(p) : addLine(p, null));
  /** id = renglón (producto|opciones) */
  const change = (id: string, d: number) => setCart((c) => c.map((l) => (lkey(l) === id ? { ...l, qty: Math.min(20, l.qty + d) } : l)).filter((l) => l.qty > 0));
  const total = cart.reduce((s, l) => s + l.qty * lprice(l), 0);
  const units = cart.reduce((s, l) => s + l.qty, 0);

  const send = async () => {
    if (!cart.length || busy) return;
    setBusy(true); setErr('');
    const { data, error } = await supabase.rpc('public_table_order', {
      p_token: token, p_items: cart.map((l) => ({ product_id: l.p.id, qty: l.qty, ...(l.opts?.ids.length ? { options: l.opts.ids } : {}) })), p_notes: note, p_name: name, p_pay: pay,
    });
    setBusy(false);
    if (error) {
      setErr(/PRODUCT_UNAVAILABLE/.test(error.message) ? t('tq.errUnavailable') : /TOO_MANY/.test(error.message) ? t('tq.errMany') : modsError(error.message, t) ?? t('err.generic'));
      return;
    }
    const id = data as string;
    // Aviso al celular del administrador y de quien tenga el permiso (la base decide a quién)
    pushNotify(id, 'table');
    try { localStorage.setItem(REQ_KEY, id); } catch { /* */ }
    setStatus(null); setQrUrl(null); setReqId(id); setCart([]); setOpen(false); setNote('');
  };
  const again = () => { try { localStorage.removeItem(REQ_KEY); } catch { /* */ } setReqId(null); setStatus(null); setQrUrl(null); };

  if (menu === undefined) return <div className="grid min-h-dvh place-items-center bg-slate-50 dark:bg-slate-950"><Spinner /></div>;
  if (menu === null) {
    return (
      <main className="grid min-h-dvh place-items-center bg-slate-50 p-6 text-center dark:bg-slate-950">
        <div><p className="text-5xl">🍽️</p><h1 className="mt-3 text-xl font-bold">{t('tq.invalid')}</h1><Link href="/" className={`${ui.btnGhost} mt-5`}>Veltrix</Link></div>
      </main>
    );
  }

  const logo = storeImageUrl(menu.logo);

  // Pedido enviado: espera, aceptado (con cómo pagar) o rechazado
  if (reqId) {
    return (
      <main className="grid min-h-dvh place-items-center bg-slate-50 p-5 text-center dark:bg-slate-950">
        <div className={`w-full max-w-sm space-y-4 rounded-2xl p-6 ${ui.card}`}>
          <p className="text-xs font-bold uppercase tracking-wide text-slate-500">{menu.name} · {t('tq.table')} {menu.table}</p>
          {!status || status.status === 'pending' ? (
            <>
              <p className="text-5xl">⏳</p>
              <h1 className="text-lg font-extrabold">{t('tq.sent')}</h1>
              <p className={`text-sm ${ui.muted}`}>{t('tq.waiting')}</p>
            </>
          ) : status.status === 'accepted' ? (
            <>
              <p className="text-5xl">✅</p>
              <h1 className="text-lg font-extrabold">{t('tq.accepted')}</h1>
              <p className="text-2xl font-extrabold">{t('tq.payTotal')}: {fmt(status.total)}</p>
              {status.pay_method === 'qr' ? (
                status.has_qr ? (
                  <div className="space-y-2">
                    <p className="text-sm font-semibold">{t('tq.payQrTitle')}</p>
                    {/* eslint-disable-next-line @next/next/no-img-element -- QR firmado del negocio, ya liviano */}
                    {qrUrl ? <img src={qrUrl} alt="QR" className="mx-auto w-56 rounded-xl border border-slate-200" /> : <Spinner />}
                    {status.qr_note && <p className={`text-xs ${ui.muted}`}>{status.qr_note}</p>}
                  </div>
                ) : <p className="text-sm font-semibold">{t('tq.noQr')}</p>
              ) : <p className="text-sm font-semibold">{t('tq.payCashTitle')}</p>}
              <button type="button" onClick={again} className={ui.btnPrimary}>{t('tq.again')}</button>
            </>
          ) : (
            <>
              <p className="text-5xl">🙏</p>
              <h1 className="text-lg font-extrabold">{t('tq.rejected')}</h1>
              {status.reject_reason && <p className={`text-sm ${ui.muted}`}>{status.reject_reason}</p>}
              <button type="button" onClick={again} className={ui.btnPrimary}>{t('tq.again')}</button>
            </>
          )}
        </div>
      </main>
    );
  }

  return (
    <main className="min-h-dvh bg-slate-50 pb-28 dark:bg-slate-950">
      {picking && (
        <ModsPicker name={picking.name} price={Number(picking.price)} mods={picking.mods ?? []} fmt={fmt}
          onClose={() => setPicking(null)} onPick={(o) => { addLine(picking, o); setPicking(null); }} />
      )}
      <header className="sticky top-0 z-30 border-b border-slate-200 bg-white pt-[env(safe-area-inset-top)] dark:border-slate-800 dark:bg-slate-950">
        <div className="mx-auto flex max-w-6xl items-center gap-3 px-4 py-3">
          {/* eslint-disable-next-line @next/next/no-img-element */}
          {logo ? <img src={logo} alt="" className="h-11 w-11 rounded-xl object-cover" /> : <span className="grid h-11 w-11 place-items-center rounded-xl bg-blue-600 text-xl text-white">🍽️</span>}
          <div className="min-w-0 flex-1">
            <h1 className="truncate text-lg font-extrabold">{menu.name}</h1>
            <p className={`text-xs ${ui.muted}`}>🪑 {t('tq.table')} {menu.table}</p>
          </div>
        </div>
        <div className="mx-auto max-w-6xl px-4 pb-3">
          <input type="search" value={q} onChange={(e) => setQ(e.target.value)} placeholder={t('shop2.search')} className={ui.input} />
        </div>
      </header>

      {/* Con secciones se ve como una carta: una pantalla por sección con su propio fondo */}
      {(() => { const cv = cartaView(list, menu.headings, secIdx, !!q.trim()); // Libro: una página por sección. Deslizar: todas seguidas hacia abajo (lo elige el negocio en Ajustes)
      const scroll = cv.hasSections && (menu.carta_mode ?? 'book') === 'scroll';
      const bg = sectionBg((cv.hasSections && !scroll ? cv.section?.bg : null) ?? menu.page_bg, storeImageUrl);
      const pages = scroll
        ? cartaPages(list, menu.headings).map((pg) => ({ ...pg, bg: null as ReturnType<typeof sectionBg> }))
        : [{ index: cv.current, section: null as StoreHeading | null, blocks: cv.blocks, bg: null as ReturnType<typeof sectionBg> }];
      const turn = (i: number) => {
        setSecIdx(i);
        if (scroll) document.getElementById(`vx-sec-${i}`)?.scrollIntoView({ behavior: 'smooth', block: 'start' });
        else window.scrollTo({ top: 0, behavior: 'smooth' });
      };
      return (
      <div className="relative z-[1] min-h-[60dvh]">
      <style>{PAGE_TURN_CSS}</style>
      <PageBackdrop bg={bg} scroll={scroll} />
      <section key={cv.hasSections && !scroll ? cv.current : 'all'} className={`relative mx-auto max-w-6xl px-4 py-5 ${cv.hasSections && !scroll ? 'vx-page' : ''}`}>
        {cv.hasSections && <div className="mb-4"><SectionTabs sections={cv.sections} current={cv.current} onPick={turn} othersLabel={t('sh.others')} hasOthers={cv.hasOthers} label={t('sh.sections')} /></div>}
        {menu.products.length === 0 ? <p className={`py-10 text-center ${ui.muted}`}>{t('shop2.empty')}</p> : (
          // Con títulos y subtítulos: cada uno con sus platos debajo (al buscar, todo junto)
          pages.map((pg) => { const light = scroll ? (pg.bg?.light ?? bg?.light) : bg?.light; return (
          <div key={pg.index} id={`vx-sec-${pg.index}`} style={pg.bg?.style} className={scroll ? `mt-6 scroll-mt-28 rounded-3xl first:mt-0 ${pg.bg ? 'p-4' : ''}` : ''}>
          {scroll && <SectionTitle text={pg.section?.text ?? t('sh.others')} light={light} />}
          {pg.blocks.map((b, bi) => (
          <Fragment key={b.heading?.id ?? `rest-${bi}`}>
          {b.heading && <HeadingTitle h={b.heading} light={light} />}
          {b.items.length > 0 && <div className="mt-3 grid grid-cols-2 gap-3 sm:grid-cols-3 desk:grid-cols-4 xl:grid-cols-5">
            {b.items.map((p) => {
              const src = storeThumbUrl(p.photo);
              const full = storeImageUrl(p.photo);
              const qty = cart.filter((l) => l.p.id === p.id).reduce((n, l) => n + l.qty, 0);
              const hasMods = !!p.mods?.length;
              return (
                <article key={p.id} className={`flex flex-col overflow-hidden rounded-2xl ${ui.card}`}>
                  <div className="relative aspect-square bg-slate-100 dark:bg-slate-800">
                    {/* eslint-disable-next-line @next/next/no-img-element */}
                    {src ? <img src={src} alt={p.name} loading="lazy" decoding="async" onError={(e) => { if (full && e.currentTarget.src !== full) e.currentTarget.src = full; }} className="h-full w-full object-cover" /> : <span className="grid h-full place-items-center text-4xl">🍴</span>}
                    {!p.available ? <span className="absolute inset-x-0 bottom-0 bg-black/60 py-1 text-center text-xs font-bold text-white">{t('pos.out')}</span>
                      : p.left != null && <span className="absolute inset-x-0 bottom-0 bg-amber-600/90 py-1 text-center text-xs font-bold text-white">{t('por.left', { n: p.left })}</span>}
                  </div>
                  <div className="flex flex-1 flex-col gap-2 p-3">
                    <p className="line-clamp-2 text-sm font-semibold">{p.name}</p>
                    {p.description && <p className={`line-clamp-2 text-xs ${ui.muted}`}>{p.description}</p>}
                    {Number(p.price) > 0 ? <p className="mt-auto text-lg font-extrabold">{fmt(p.price)}</p> : <span className="mt-auto" />}
                    {qty > 0 && !hasMods ? (
                      <div className="flex items-center justify-between rounded-xl border border-blue-500">
                        <button type="button" onClick={() => change(`${p.id}|`, -1)} className="h-9 w-10 text-lg font-bold cursor-pointer">−</button>
                        <span className="font-bold">{qty}</span>
                        <button type="button" onClick={() => change(`${p.id}|`, 1)} className="h-9 w-10 text-lg font-bold cursor-pointer">+</button>
                      </div>
                    ) : (
                      <button type="button" disabled={!p.available} onClick={() => add(p)} className={`${ui.btnPrimary} !py-2`}>{t('shop2.add')}{qty > 0 ? ` · ${qty}` : ''}</button>
                    )}
                  </div>
                </article>
              );
            })}
          </div>}
          </Fragment>
          ))}
          </div>
          ); })
        )}
        {cv.hasSections && !scroll && <BookNav sections={cv.sections} hasOthers={cv.hasOthers} current={cv.current} onPick={turn} othersLabel={t('sh.others')} prevLabel={t('sh.prev')} nextLabel={t('sh.next')} />}
        <p className={`mt-10 text-center text-xs ${bg?.light ? 'text-white/80' : ui.muted}`}>{t('shop2.poweredBy')} <Link href="/" className={`font-bold ${bg?.light ? 'text-white' : 'text-blue-600 dark:text-blue-400'}`}>Veltrix</Link></p>
      </section>
      </div>
      ); })()}

      {cart.length > 0 && !open && (
        <div className="fixed inset-x-0 bottom-0 z-30 border-t border-slate-200 bg-white px-4 pt-3 pb-[calc(0.75rem+env(safe-area-inset-bottom))] dark:border-slate-800 dark:bg-slate-950">
          <button type="button" onClick={() => setOpen(true)} className={`${ui.btnPrimary} mx-auto flex w-full max-w-lg justify-between`}>
            <span>🛒 {t('shop2.cart')} · {units}</span><span>{fmt(total)}</span>
          </button>
        </div>
      )}

      {open && (
        <div className="fixed inset-0 z-40 flex items-end bg-black/50 sm:items-center sm:justify-center" onClick={() => setOpen(false)}>
          <div className="max-h-[92dvh] w-full overflow-y-auto rounded-t-3xl bg-white p-5 pb-[calc(1.25rem+env(safe-area-inset-bottom))] sm:max-w-md sm:rounded-3xl dark:bg-slate-900" onClick={(e) => e.stopPropagation()}>
            <div className="mb-3 flex items-center justify-between">
              <h2 className="text-lg font-extrabold">🛒 {t('shop2.cart')}</h2>
              <button type="button" onClick={() => setOpen(false)} className="text-2xl cursor-pointer" aria-label="×"><IconClose /></button>
            </div>
            <ul className="divide-y divide-slate-200 dark:divide-slate-800">
              {cart.map((l) => (
                <li key={lkey(l)} className="flex items-center gap-3 py-2 text-sm">
                  <span className="min-w-0 flex-1">
                    <span className="block truncate font-semibold">{l.p.name}</span>
                    {l.opts?.label && <span className={`block truncate text-xs ${ui.muted}`}>{l.opts.label}</span>}
                  </span>
                  <span className="flex items-center rounded-lg border border-slate-300 dark:border-slate-700">
                    <button type="button" onClick={() => change(lkey(l), -1)} className="h-8 w-8 font-bold cursor-pointer">−</button>
                    <span className="w-6 text-center font-bold">{l.qty}</span>
                    <button type="button" onClick={() => change(lkey(l), 1)} className="h-8 w-8 font-bold cursor-pointer">+</button>
                  </span>
                  <span className="w-20 text-right font-bold">{fmt(l.qty * lprice(l))}</span>
                </li>
              ))}
            </ul>
            <div className="mt-3 flex justify-between text-lg font-extrabold"><span>{t('pos.total')}</span><span>{fmt(total)}</span></div>
            <div className="mt-4 space-y-3">
              <input value={name} maxLength={40} onChange={(e) => setName(e.target.value)} placeholder={t('tq.yourName')} className={ui.input} />
              <textarea value={note} maxLength={300} rows={2} onChange={(e) => setNote(e.target.value)} placeholder={t('tq.note')} className={ui.input} />
              <div>
                <p className="mb-1 text-sm font-semibold">{t('tq.payPref')}</p>
                <div className="grid grid-cols-2 gap-2">
                  {(['cash', 'qr'] as const).map((m) => (
                    <button key={m} type="button" onClick={() => setPay(m)}
                      className={`rounded-xl border-2 py-2 text-sm font-bold cursor-pointer ${pay === m ? 'border-blue-600 bg-blue-50 dark:bg-blue-500/10' : 'border-slate-300 dark:border-slate-700'}`}>
                      {m === 'qr' ? `📲 ${t('tq.payQr')}` : `💵 ${t('tq.payCash')}`}
                    </button>
                  ))}
                </div>
              </div>
              {err && <p className="rounded-xl border border-red-300 bg-red-50 p-2 text-sm font-semibold text-red-700 dark:border-red-500/40 dark:bg-red-500/10 dark:text-red-300">{err}</p>}
              <button type="button" disabled={busy} onClick={send} className={`${ui.btnPrimary} w-full`}>{busy ? t('common.wait') : t('tq.send')}</button>
            </div>
          </div>
        </div>
      )}
    </main>
  );
}
