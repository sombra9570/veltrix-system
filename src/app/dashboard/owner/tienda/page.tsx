'use client';
import { copyText, publicUrl } from '../../../copy';
import { useCallback, useEffect, useState } from 'react';
import { supabase, rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { money } from '../../_nucleo/datos/format';
import { StoreOrders } from './orders';
import { PhotoSlot } from '../../_nucleo/interfaz/photo-picker';
import { compressImage, extFor, storeImageUrl, storeThumbUrl, makeThumb, thumbPath, prepareLogo, LOGO_ACCEPT } from '../../_nucleo/datos/image';

type Company = { id: string; legal_name: string };
type Product = { id: string; name: string; price: number; type: string; in_store: boolean; description: string | null; photo: string | null; active: boolean; variants?: number; sku?: string | null; codes?: string | null };
type Store = { id: string; company_id: string; branch_id: string; slug: string; name: string; description: string | null; whatsapp: string | null; logo_path: string | null; own_qr_path?: string | null; is_published: boolean; theme?: string; admin_bg?: string; page_bg?: string | null; carta_mode?: string; address?: string | null; map_url?: string | null };
type Admin = {
  perms?: { photo: boolean; publish: boolean; edit: boolean; orders?: boolean }; store: Store & { org_id?: string }; currency: string; max_products: number | null; branches: { id: string; name: string }[]; products: Product[] };

import { COLOR_GRID, resolveAdminBg } from '../../../store-theme';
import { SkuTag } from '../../_nucleo/interfaz/sku-tag';
import { Loading } from '../../_nucleo/interfaz/fit';
import { useRestaurant } from '../../_rubros/restaurante/supplies';
import { MealWindowsCard, PortionsSheet, portionsLabel, usePortions } from './portions';
import { BgEditor, CategoryProducts, HeadingsCard, HeadingPicker, useStoreHeadings } from './headings-admin';
import { cartaView, HeadingTitle, SectionTabs } from '../../../tienda/headings';
import { useNotice } from '../../_nucleo/datos/notice';
import { NoticeBox } from '../../_nucleo/interfaz/aviso';
import { friendlyError, PHOTO_ERRORS, type ErrorRule, type Translate } from '../../_nucleo/datos/errores';
import { useLoadOnOpen } from '../../_nucleo/datos/sync';
import { useModoEntrega } from '../../_rubros/delivery/modo-entrega';
import { RoomQrs } from './room-qrs';
import { useDelNavegador } from '../../../../lib/hooks';
import { IconClose, IconRefresh, EN_LINEA } from '../../../icons';
const BUCKET = 'store-images';
/** Ruta nueva de una imagen de la tienda (organización / empresa / nombre-hora.ext): nunca pisa la anterior */
const imagePath = (orgId: string, companyId: string, name: string, ext: string) => `${orgId}/${companyId}/${name}-${Date.now()}.${ext}`;

/** Errores de la tienda virtual (además de fotos y comunes) */
const STORE_ERRORS: ErrorRule[] = [
  { match: 'STORE_SLUG_INVALID', key: 'store.slugInvalid' },
  { match: 'STORE_SLUG_TAKEN', key: 'store.slugTaken' },
  { match: 'STORE_NEEDS_WHATSAPP', key: 'store.needsWhatsapp' },
  { match: 'MODEL_EXISTS', key: 'sp.exists' },
  { match: 'STORE_PHOTO_REQUIRED', key: 'store.photoRequired' },
  { match: 'PLAN_LIMIT_STORE', key: 'store.limit' },
];
const storeError = (msg: string, t: Translate) => friendlyError(msg, t, STORE_ERRORS, PHOTO_ERRORS);

export default function StoreAdminPage() {
  const { t, lang } = useT();
  const [companies, setCompanies] = useState<Company[]>([]);
  const [companyId, setCompanyId] = useState('');
  const [orgId, setOrgId] = useState('');
  const [data, setData] = useState<Admin | null>(null);
  const [form, setForm] = useState<Store | null>(null);
  const [busy, setBusy] = useState(false);
  const [msg, , flash] = useNotice();
  const origin = useDelNavegador(() => publicUrl(''), publicUrl('')); // dominio público de la tienda
  const [editing, setEditing] = useState(false);
  // La tienda se maneja en dos partes: Ajustes (datos, colores, secciones de la carta, horarios) y Productos
  const [view, setView] = useState<'settings' | 'products' | null>(null);
  const [secIdx, setSecIdx] = useState(0); // sección de la carta que se ve en Productos
  const [picker, setPicker] = useState(false);
  const [pq, setPq] = useState('');
  // Restaurante: platos disponibles por día o por horario
  const restaurant = useRestaurant();
  const modo = useModoEntrega();
  const portions = usePortions(companyId, !!restaurant);
  const [porOf, setPorOf] = useState<{ id: string; name: string } | null>(null);
  // Títulos y subtítulos que separan los productos (todos los rubros)
  const headings = useStoreHeadings(companyId);

  useEffect(() => {
    supabase.from('companies').select('id, legal_name, org_id').is('deleted_at', null).order('created_at')
      .then(({ data: c }) => {
        setCompanies((c ?? []) as Company[]);
        if (c?.length) { setCompanyId(c[0].id); setOrgId(c[0].org_id); }
      });
  }, []);

  const load = useCallback(async () => {
    if (!companyId) return;
    try {
      const d = await rpc<Admin>('store_admin', { p_company: companyId });
      setData(d);
      setForm(d.store);
    } catch { /* sin conexión */ }
  }, [companyId]);
  useLoadOnOpen(load);

  const fmt = (n: number) => money(Number(n), data?.currency ?? 'USD', lang);
  const link = form ? `${origin}/tienda/${form.slug}` : '';

  const save = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!form) return;
    setBusy(true);
    try {
      await rpc('save_store', {
        p_company: companyId, p_slug: form.slug, p_name: form.name, p_description: form.description,
        p_whatsapp: form.whatsapp, p_branch: form.branch_id, p_published: form.is_published,
      });
      await rpc('set_store_location', { p_company: companyId, p_address: form.address ?? '', p_url: form.map_url ?? '' });
      flash(true, t('store.saved'));
      await load();
      setEditing(false);
    } catch (err) { flash(false, storeError((err as Error).message, t)); } finally { setBusy(false); }
  };

  const upload = async (file: File, name: string, maxSide: number) => {
    const blob = await compressImage(file, maxSide, 0.75);
    const path = imagePath(orgId, companyId, name, extFor(blob));
    const { error } = await supabase.storage.from(BUCKET).upload(path, blob, { contentType: blob.type, cacheControl: '31536000', upsert: false });
    if (error) throw new Error(error.message);
    return path;
  };
  const removeOld = async (path: string | null) => { if (path) await supabase.storage.from(BUCKET).remove([path, thumbPath(path)]); };

  // QR propio del negocio (carta existente): se guarda nítido y sin recorte
  const setOwnQr = async (file: File | undefined) => {
    if (!file || !data) return;
    setBusy(true);
    try {
      const path = await upload(file, 'qr', 1000);
      await rpc('set_store_qr', { p_company: companyId, p_path: path });
      await removeOld(data.store.own_qr_path ?? null);
      flash(true, t('store.saved'));
      await load();
    } catch (err) { flash(false, storeError((err as Error).message, t)); } finally { setBusy(false); }
  };
  const useVeltrixQr = async () => {
    if (!data?.store.own_qr_path) return;
    setBusy(true);
    try {
      await rpc('set_store_qr', { p_company: companyId, p_path: null });
      await removeOld(data.store.own_qr_path);
      await load();
    } catch (err) { flash(false, storeError((err as Error).message, t)); } finally { setBusy(false); }
  };
  // Hoja imprimible: logo, nombre, QR grande y llamado a escanear (para mesas, mostrador o vitrina)
  const printCard = (qrSrc: string) => {
    const w = window.open('', '_blank', 'width=600,height=800');
    if (!w || !form) return;
    const logo = data?.store.logo_path ? storeImageUrl(data.store.logo_path) : '';
    const esc = (x: string) => x.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]!));
    w.document.write(`<!doctype html><html><head><meta charset="utf-8"><title>${esc(form.name)}</title>
<style>body{font-family:system-ui,sans-serif;margin:0;display:grid;place-items:center;min-height:100vh}
.c{text-align:center;padding:32px;border:2px solid #e2e8f0;border-radius:24px;width:340px}
img.l{max-height:80px;max-width:200px;object-fit:contain}h1{margin:12px 0 4px;font-size:26px}
p{margin:4px 0;color:#475569}img.q{width:260px;height:260px;margin:16px auto;display:block}
small{color:#94a3b8}@media print{.c{border:none}}</style></head><body><div class="c">
${logo ? `<img class="l" src="${logo}" alt="">` : ''}<h1>${esc(form.name)}</h1><p>${esc(t('store.scanToSee'))}</p>
<img class="q" src="${qrSrc}" alt="QR"><small>${esc(link)}</small></div>
<script>window.onload=()=>setTimeout(()=>window.print(),400)</script></body></html>`);
    w.document.close();
  };

  const setLogo = async (file: File | undefined) => {
    if (!file || !data) return;
    setBusy(true);
    try {
      // El logo se ajusta solo: recorta bordes vacíos, lo achica y conserva la transparencia
      const lg = await prepareLogo(file);
      const path = imagePath(orgId, companyId, 'logo', lg.ext);
      const { error } = await supabase.storage.from(BUCKET).upload(path, lg.blob, { contentType: lg.blob.type, cacheControl: '31536000', upsert: false });
      if (error) throw new Error(error.message);
      await rpc('set_store_logo', { p_company: companyId, p_path: path });
      await removeOld(data.store.logo_path);
      await load();
    } catch (err) { flash(false, storeError((err as Error).message, t)); } finally { setBusy(false); }
  };
  const setPhoto = async (p: Product, file: File | undefined) => {
    if (!file) return;
    setBusy(true);
    try {
      const path = await upload(file, `p-${p.id}`, 1200);
      // Miniatura para las listas: si falla, la foto igual queda (la lista usa la grande)
      try {
        const tb = await makeThumb(file);
        await supabase.storage.from(BUCKET).upload(thumbPath(path), tb, { contentType: tb.type, cacheControl: '31536000', upsert: false });
      } catch { /* sin miniatura */ }
      await rpc('set_product_photo', { p_product: p.id, p_path: path });
      await removeOld(p.photo);
      await load();
    } catch (err) { flash(false, storeError((err as Error).message, t)); } finally { setBusy(false); }
  };
  // Fotos antiguas sin miniatura: se crean una sola vez desde este equipo, de a una y sin apuro
  useEffect(() => {
    const items = (data?.products ?? []).filter((p) => p.photo);
    if (!items.length) return;
    let stop = false;
    (async () => {
      for (const p of items) {
        if (stop) return;
        const key = `vx:thumb:${p.photo}`;
        try { if (localStorage.getItem(key)) continue; } catch { /* */ }
        try {
          // Si la miniatura ya está subida no se vuelve a generar (evita subidas rechazadas en otro equipo)
          const has = await fetch(storeThumbUrl(p.photo)!, { method: 'HEAD' }).then((r) => r.ok).catch(() => false);
          if (has) { try { localStorage.setItem(key, '1'); } catch { /* */ } continue; }
          const res = await fetch(storeImageUrl(p.photo)!);
          if (!res.ok) continue;
          const tb = await makeThumb(await res.blob());
          // si ya existía, el servidor la rechaza y no pasa nada
          await supabase.storage.from(BUCKET).upload(thumbPath(p.photo!), tb, { contentType: tb.type, cacheControl: '31536000', upsert: false });
        } catch { /* se intenta otro día */ }
        try { localStorage.setItem(key, '1'); } catch { /* */ }
        await new Promise((r) => setTimeout(r, 400));
      }
    })();
    return () => { stop = true; };
  }, [data?.products]);
  const toggle = async (p: Product, description?: string) => {
    try {
      await rpc('set_product_store', { p_product: p.id, p_in_store: description !== undefined ? p.in_store : !p.in_store, p_description: description ?? p.description });
      await load();
    } catch (err) { flash(false, storeError((err as Error).message, t)); }
  };

  const share = async () => {
    try {
      if (navigator.share) await navigator.share({ title: form?.name, url: link });
      else { const ok = await copyText(link); flash(ok, ok ? t('store.copied') : t('sh.copyManual')); }
    } catch { /* cancelado */ }
  };

  if (!data || !form) return <Loading />;
  const pm = data.perms ?? { photo: true, publish: true, edit: true };
  const pe = pm.edit;
  const showForm = pe && (editing || !data.store.whatsapp);
  // Sin configurar todavía, se abre en Ajustes; si no, en Productos
  const tab = view ?? (showForm ? 'settings' : 'products');
  const published = data.products.filter((p) => p.in_store).length;
  const logo = storeImageUrl(data.store.logo_path);
  const abg = resolveAdminBg(data.store.admin_bg);
  const setLook = async (theme: string, bg: string) => {
    setBusy(true);
    try { await rpc('set_store_look', { p_company: companyId, p_theme: theme, p_admin_bg: bg }); await load(); }
    catch (err) { flash(false, storeError((err as Error).message, t)); } finally { setBusy(false); }
  };

  return (
    <div className="space-y-5 rounded-2xl p-2 transition-colors sm:p-3 bg-[var(--abg)] dark:bg-[var(--abgd)]" style={{ ['--abg' as string]: abg.l, ['--abgd' as string]: abg.d }}>
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div className="min-w-0">
          <h1 className="text-xl font-extrabold sm:text-2xl">🛍️ {t('store.title')}</h1>
          <p className={`text-sm ${ui.muted}`}>{t('store.subtitle')}</p>
        </div>
        {companies.length > 1 && (
          <select value={companyId} onChange={(e) => setCompanyId(e.target.value)} className={`${ui.input} !w-auto max-sm:!w-full`}>
            {companies.map((c) => <option key={c.id} value={c.id}>{c.legal_name}</option>)}
          </select>
        )}
      </div>

      <NoticeBox msg={msg} />

      {pm.orders && <div id="pedidos-tienda" className="scroll-mt-24"><StoreOrders companyId={companyId} currency={data.currency} flash={flash} /></div>}

      <div className="grid grid-cols-2 gap-2">
        {(['settings', 'products'] as const).map((v) => (
          <button key={v} type="button" aria-pressed={tab === v} onClick={() => setView(v)}
            className={`rounded-xl py-3 text-sm font-bold cursor-pointer ${tab === v ? 'bg-blue-600 text-white' : `${ui.card} border border-slate-300 dark:border-slate-700`}`}>
            {v === 'settings' ? `⚙️ ${t('nav.settings')}` : `📦 ${t('nav.products')}`}
          </button>
        ))}
      </div>

      {tab === 'settings' && <>
      {/* Tienda ya configurada: solo logo, nombre y editar */}
      {!showForm && (
        <Card className="flex items-center gap-3 !p-3">
          <span className="grid h-14 w-14 shrink-0 place-items-center overflow-hidden rounded-xl bg-slate-100 text-2xl dark:bg-slate-800">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            {logo ? <img src={logo} alt="" className="h-full w-full object-cover" /> : '🏪'}
          </span>
          <div className="min-w-0 flex-1">
            <p className="truncate font-bold">{data.store.name}</p>
            {data.store.description && <p className={`line-clamp-1 text-xs ${ui.muted}`}>{data.store.description}</p>}
          </div>
          {pe && <button type="button" onClick={() => setEditing(true)} className={`${ui.btnGhost} shrink-0`}>✏️ {t('store.editBtn')}</button>}
        </Card>
      )}
      {showForm && (
        <Card>
          <form onSubmit={save} className="grid gap-4 sm:grid-cols-2">
          <fieldset disabled={!pe} className="contents">
            <div className="flex items-center gap-4 sm:col-span-2">
              <PhotoSlot current={logo} onFile={(f) => setLogo(f)} busy={busy} size="h-20 w-20" icon="🏪" accept={LOGO_ACCEPT} contain />
              <p className={`text-xs ${ui.muted}`}>{t('store.logoHint')}</p>
            </div>
            <div>
              <label className={ui.label}>{t('store.name')}</label>
              <input required value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} className={ui.input} />
            </div>
            <div>
              <label className={ui.label}>{t('store.whatsapp')}</label>
              <input type="tel" inputMode="tel" value={form.whatsapp ?? ''} placeholder="+591 70000000" onChange={(e) => setForm({ ...form, whatsapp: e.target.value })} className={ui.input} />
            </div>
            <div className="sm:col-span-2">
              <label className={ui.label}>📍 {t('store.addressLabel')}</label>
              <input value={form.address ?? ''} maxLength={200} onChange={(e) => setForm({ ...form, address: e.target.value })} className={ui.input} />
            </div>
            <div className="sm:col-span-2">
              <label className={ui.label}>🗺️ {t('store.mapUrlLabel')}</label>
              <input type="url" value={form.map_url ?? ''} maxLength={400} placeholder="https://maps.google.com/..." onChange={(e) => setForm({ ...form, map_url: e.target.value })} className={ui.input} />
            </div>
            <div className="sm:col-span-2">
              <label className={ui.label}>🔒 {t('store.link')}</label>
              <p className="break-all rounded-xl border border-slate-200 bg-slate-50 px-3 py-2.5 font-mono text-xs dark:border-slate-800 dark:bg-slate-800/50">{link}</p>
              <p className={`mt-1 text-xs ${ui.muted}`}>{t('store.linkLocked')}</p>
            </div>
            <div className="sm:col-span-2">
              <label className={ui.label}>{t('store.description')}</label>
              <textarea rows={2} maxLength={300} value={form.description ?? ''} onChange={(e) => setForm({ ...form, description: e.target.value })} className={ui.input} />
            </div>
            {data.branches.length > 1 && (
              <div>
                <label className={ui.label}>{t('store.stockFrom')}</label>
                <select value={form.branch_id} onChange={(e) => setForm({ ...form, branch_id: e.target.value })} className={ui.input}>
                  {data.branches.map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}
                </select>
              </div>
            )}
            <label className="flex cursor-pointer items-center gap-3 rounded-xl border border-slate-300 p-3 sm:col-span-2 dark:border-slate-700">
              <input type="checkbox" checked={form.is_published} onChange={(e) => setForm({ ...form, is_published: e.target.checked })} className="h-5 w-5" />
              <span>
                <span className="block text-sm font-bold">{t('store.publish')}</span>
                <span className={`block text-xs ${ui.muted}`}>{t('store.publishHint')}</span>
              </span>
            </label>
            <div className="grid gap-2 sm:col-span-2 sm:grid-cols-2">
              {data.store.whatsapp && <button type="button" onClick={() => { setForm(data.store); setEditing(false); }} className={ui.btnGhost}>{t('card.cancel')}</button>}
              <button type="submit" disabled={busy} className={`${ui.btnPrimary} ${data.store.whatsapp ? '' : 'sm:col-span-2'}`}>{busy ? t('common.wait') : t('prod.save')}</button>
            </div>
          </fieldset>
          </form>
        </Card>
      )}

      {showForm && pe && (
        <Card className="space-y-4">
          <h2 className="font-bold">🎨 {t('store.look')}</h2>
          {([['store.lookPublic', 'theme', data.store.theme ?? '#2563eb'], ['store.lookAdmin', 'bg', data.store.admin_bg ?? 'none']] as const).map(([label, kind, cur]) => {
            const pick = (c: string) => (kind === 'theme' ? setLook(c, data.store.admin_bg ?? 'none') : setLook(data.store.theme ?? 'ocean', c));
            const curHex = /^#/.test(cur) ? cur.toLowerCase() : '';
            return (
              <div key={kind} className="space-y-2">
                <p className={ui.label}>{t(label)}</p>
                <div className="inline-grid gap-1" style={{ gridTemplateColumns: `repeat(${COLOR_GRID[0].length}, minmax(0, 1fr))` }}>
                  {COLOR_GRID.flat().map((c) => (
                    <button key={c} type="button" disabled={busy} aria-label={c} title={c} onClick={() => pick(c)}
                      className={`h-8 w-8 cursor-pointer rounded-md border transition sm:h-9 sm:w-9 ${curHex === c ? 'scale-110 border-2 border-slate-900 ring-2 ring-slate-400 dark:border-white' : 'border-black/10'}`}
                      style={{ background: c }} />
                  ))}
                </div>
                <div className="flex flex-wrap items-center gap-3">
                  <label className={`flex items-center gap-2 text-xs font-semibold ${ui.muted}`}>
                    🎨 {t('store.lookCustom')}
                    <input type="color" value={curHex || '#2563eb'} disabled={busy} onChange={(e) => pick(e.target.value)} className="h-9 w-14 cursor-pointer rounded-md border border-slate-300 bg-transparent dark:border-slate-600" />
                  </label>
                  {kind === 'bg' && cur !== 'none' && <button type="button" disabled={busy} onClick={() => pick('none')} className={`${ui.btnGhost} !min-h-9 !px-3 !py-1 text-xs`}><IconClose className="inline-block h-4 w-4 align-[-3px]" /> {t('store.lookNone')}</button>}
                </div>
              </div>
            );
          })}
          <p className={`text-xs ${ui.muted}`}>{t('store.lookHint')}</p>
        </Card>
      )}

      {/* Vista de la carta: Libro (una página por sección) o Deslizar (todo seguido) */}
      {pe && (
        <Card className="space-y-3">
          <h2 className="font-bold">📖 {t('store.cartaMode')}</h2>
          <div className="grid grid-cols-2 gap-2">
            {([['book', '📖', 'store.cartaBook', 'store.cartaBookD'], ['scroll', '📜', 'store.cartaScroll', 'store.cartaScrollD']] as const).map(([m, ic, l, d]) => {
              const on = (data.store.carta_mode ?? 'book') === m;
              return (
                <button key={m} type="button" aria-pressed={on} disabled={busy || on}
                  onClick={async () => {
                    setBusy(true);
                    try { await rpc('set_store_carta_mode', { p_company: companyId, p_mode: m }); await load(); flash(true, t('store.saved')); }
                    catch (err) { flash(false, storeError((err as Error).message, t)); } finally { setBusy(false); }
                  }}
                  className={`rounded-xl border p-3 text-start cursor-pointer disabled:cursor-default ${on ? 'border-blue-600 bg-blue-50 ring-2 ring-blue-600 dark:bg-blue-500/10' : 'border-slate-300 dark:border-slate-700'}`}>
                  <span className="block font-bold">{ic} {t(l)}</span>
                  <span className={`mt-0.5 block text-xs ${ui.muted}`}>{t(d)}</span>
                </button>
              );
            })}
          </div>
        </Card>
      )}

      {/* Fondo de la tienda pública y del menú QR: cubre toda la pantalla (cada sección puede tener el suyo en Productos) */}
      {pe && (
        <Card className="space-y-3">
          <div>
            <h2 className="font-bold">🖼️ {t('store.pageBg')}</h2>
            <p className={`text-xs ${ui.muted}`}>{t('store.pageBgHint')}</p>
          </div>
          <BgEditor value={data.store.page_bg ?? null} label={data.store.name} fileTag="fondo" companyId={companyId} orgId={orgId} busy={busy}
            onSave={async (bg) => {
              setBusy(true);
              try { await rpc('set_store_page_bg', { p_company: companyId, p_bg: bg }); await load(); flash(true, t('sh.bgSaved')); }
              catch (err) { flash(false, storeError((err as Error).message, t)); } finally { setBusy(false); }
            }}
            onError={() => flash(false, t('err.generic'))} />
        </Card>
      )}
      {portions.data && <MealWindowsCard companyId={companyId} data={portions.data} onSaved={portions.reload} flash={flash} />}
      </>}
      {porOf && portions.data && <PortionsSheet product={porOf} data={portions.data} onClose={() => setPorOf(null)} onSaved={portions.reload} flash={flash} />}

      {/* La carta se arma desde Productos: secciones (páginas), títulos y subtítulos */}
      {tab === 'products' && headings.data && (pm.publish || headings.data.headings.length > 0) && <HeadingsCard companyId={companyId} orgId={orgId} data={headings.data} onChanged={headings.reload} flash={flash} />}
      {tab === 'products' && <div className="grid gap-4 desk:grid-cols-5">
      {/* Productos de la tienda */}
        <Card className={`space-y-3 desk:col-span-3 ${pm.photo || pm.publish ? '' : 'hidden'}`}>
        <div className="flex flex-wrap items-center justify-between gap-2">
          <h2 className="font-bold">{t('store.products')}</h2>
          <span className={`rounded-full px-3 py-1 text-xs font-bold ${data.max_products !== null && published >= data.max_products ? 'bg-red-50 text-red-700 dark:bg-red-500/10 dark:text-red-300' : 'bg-blue-50 text-blue-700 dark:bg-blue-500/10 dark:text-blue-300'}`}>
            {t('store.published', { n: published, max: data.max_products ?? '∞' })}
          </span>
        </div>
        <p className={`text-xs ${ui.muted}`}>{t('store.photoHint')}</p>
        {(() => {
          const row = (p: Product) => {
            const img = storeThumbUrl(p.photo);
            const imgFull = storeImageUrl(p.photo);
            return (
              <li key={p.id} className={`flex flex-wrap items-center gap-3 py-3 ${p.active ? '' : 'opacity-50'}`}>
                {pm.photo ? <PhotoSlot current={img} fallback={imgFull} onFile={(f) => setPhoto(p, f)} busy={busy} /> : (
                  // eslint-disable-next-line @next/next/no-img-element
                  <span className="grid h-16 w-16 shrink-0 place-items-center overflow-hidden rounded-xl bg-slate-100 dark:bg-slate-800">{img ? <img src={img} alt="" loading="lazy" onError={(e) => { if (imgFull && e.currentTarget.src !== imgFull) e.currentTarget.src = imgFull; }} className="h-full w-full object-cover" /> : '📷'}</span>
                )}
                <div className="min-w-0 flex-1 basis-40">
                  <p className="truncate font-semibold">{p.name}<SkuTag sku={p.sku} /></p>
                  <p className={`text-xs ${ui.muted}`}>{fmt(p.price)}{(p.variants ?? 1) > 1 && <> · {t('store.variants', { n: p.variants ?? 1 })}</>}</p>
                  {!p.photo && <p className="text-xs font-semibold text-amber-600 dark:text-amber-400">📷 {t('store.needsPhoto')}</p>}
                  {p.in_store && headings.data && <HeadingPicker productId={p.id} data={headings.data} onChanged={headings.reload} flash={flash} />}
                  {p.in_store && portions.data && (
                    <button type="button" disabled={!portions.data.can} onClick={() => setPorOf({ id: p.id, name: p.name })}
                      className="mt-1 rounded-full border border-slate-300 px-2.5 py-1 text-xs font-bold cursor-pointer disabled:cursor-default dark:border-slate-700">
                      🍽️ {portionsLabel(portions.data.portions[p.id], t)}
                    </button>
                  )}
                  {p.in_store && pm.publish && (
                    <input defaultValue={p.description ?? ''} placeholder={t('store.productDesc')} maxLength={300}
                      onBlur={(e) => { if (e.target.value !== (p.description ?? '')) toggle(p, e.target.value); }}
                      className={`${ui.input} mt-1 !py-1.5 text-xs`} />
                  )}
                </div>
                <button type="button" disabled={!pm.publish || (!p.in_store && !p.photo)} onClick={() => toggle(p)}
                  className={`shrink-0 rounded-full disabled:cursor-not-allowed disabled:opacity-40 px-3 py-1.5 text-xs font-bold transition cursor-pointer ${p.in_store ? 'border border-red-300 text-red-600 dark:border-red-500/40 dark:text-red-400' : 'border border-slate-300 dark:border-slate-700'}`}>
                  {p.in_store ? `🗑️ ${t('store.remove')}` : `➕ ${t('store.addToStore')}`}
                </button>
              </li>
            );
                    };
          const inStore = data.products.filter((p) => p.in_store);
          const rest = data.products.filter((p) => !p.in_store && (p.name.toLowerCase().includes(pq.trim().toLowerCase()) || (p.codes ?? '').toLowerCase().includes(pq.trim().toLowerCase())));
          return (
            <>
              {inStore.length === 0 && <p className={`text-sm ${ui.muted}`}>{t('store.noneYet')}</p>}
              {/* Como la carta: por secciones (pestañas) y dentro cada título y subtítulo con sus productos */}
              {(() => {
                const cv = cartaView(inStore.map((p) => ({ ...p, heading: headings.data?.products[p.id] ?? null })), headings.data?.headings, secIdx, false);
                return (
                  <>
                    {cv.hasSections && <SectionTabs sections={cv.sections} current={cv.current} onPick={setSecIdx} othersLabel={t('sh.others')} hasOthers={cv.hasOthers} label={t('sh.sections')} />}
                    {/* La sección misma también es una categoría: sus productos sueltos van primero */}
                    {cv.section && headings.data && !headings.data.from_categories && (
                      <CategoryProducts heading={cv.section} products={data.products} data={headings.data} fmt={fmt} onChanged={async () => { await headings.reload(); await load(); }} flash={flash} errText={(m) => storeError(m, t)} />
                    )}
                    {cv.blocks.map((b, bi) => (b.heading || b.items.length > 0) && (
                      <div key={b.heading?.id ?? `rest-${bi}`}>
                        {b.heading && <HeadingTitle h={b.heading} />}
                        <ul className="divide-y divide-slate-200 dark:divide-slate-800">{b.items.map(row)}</ul>
                        {b.heading && headings.data && !headings.data.from_categories && (
                          <CategoryProducts heading={b.heading} products={data.products} data={headings.data} fmt={fmt} onChanged={async () => { await headings.reload(); await load(); }} flash={flash} errText={(m) => storeError(m, t)} />
                        )}
                      </div>
                    ))}
                  </>
                );
              })()}
              {pm.publish && (
                <div className="space-y-3 rounded-2xl border border-dashed border-slate-300 p-3 dark:border-slate-700">
                  <button type="button" onClick={() => setPicker(!picker)} className={`${ui.btnPrimary} w-full`}>{picker ? <><IconClose className="inline-block h-4 w-4 align-[-3px]" /> {t('store.closePicker')}</> : `➕ ${t('store.pickProducts')}`}</button>
                  {picker && (
                    <>
                      <input type="search" value={pq} onChange={(e) => setPq(e.target.value)} placeholder={t('prod.search')} className={ui.input} />
                      {rest.length === 0 && <p className={`text-sm ${ui.muted}`}>{t('prod.empty')}</p>}
                      <ul className="max-h-[60vh] divide-y divide-slate-200 overflow-y-auto dark:divide-slate-800">{rest.map(row)}</ul>
                    </>
                  )}
                </div>
              )}
            </>
          );
        })()}
      </Card>
        {/* Compartir */}
        <Card className="space-y-3 desk:order-last desk:col-span-2">
          <h2 className="font-bold">📣 {t('store.share')}</h2>
          {data.store.is_published ? (
            <>
              <p className="break-all rounded-lg bg-slate-50 p-2 font-mono text-xs dark:bg-slate-800">{link}</p>
              <div className="grid grid-cols-2 gap-2">
                <button type="button" onClick={share} className={ui.btnPrimary}>🔗 {t('store.shareBtn')}</button>
                <a href={link} target="_blank" rel="noopener noreferrer" className={ui.btnGhost}>👁️ {t('store.view')}</a>
                <a href={`https://wa.me/?text=${encodeURIComponent(`${form.name} 👉 ${link}`)}`} target="_blank" rel="noopener noreferrer" className={ui.btnGhost}>💬 WhatsApp</a>
                <a href={`https://www.facebook.com/sharer/sharer.php?u=${encodeURIComponent(link)}`} target="_blank" rel="noopener noreferrer" className={ui.btnGhost}>📘 Facebook</a>
              </div>
              {(() => {
                const own = data.store.own_qr_path ? storeImageUrl(data.store.own_qr_path) : null;
                const gen = `https://api.qrserver.com/v1/create-qr-code/?size=600x600&margin=12&format=png&data=${encodeURIComponent(link)}`;
                const qr = own ?? gen;
                return (
                  <>
                    {/* eslint-disable-next-line @next/next/no-img-element */}
                    <img src={qr} alt="QR" width={240} height={240} className="mx-auto h-60 w-60 rounded-xl bg-white object-contain p-1" />
                    <p className={`text-center text-xs ${ui.muted}`}>{own ? t('store.qrOwn') : t('store.qrHint')}</p>
                    <div className="grid grid-cols-2 gap-2">
                      <a href={qr} download={`qr-${form.slug}.png`} target="_blank" rel="noopener noreferrer" className={ui.btnGhost}>⬇️ {t('store.qrDownload')}</a>
                      <button type="button" onClick={() => printCard(qr)} className={`${ui.btnGhost} cursor-pointer`}>🖨️ {t('store.qrPrint')}</button>
                      <label className={`${ui.btnGhost} relative cursor-pointer text-center`}>📤 {t('store.qrUpload')}
                        <input type="file" accept="image/*" disabled={busy} onChange={(e) => { const f = e.target.files?.[0]; e.target.value = ''; setOwnQr(f); }} className="absolute inset-0 h-full w-full cursor-pointer opacity-0" />
                      </label>
                      {own && <button type="button" disabled={busy} onClick={useVeltrixQr} className={`${ui.btnGhost} cursor-pointer`}><IconRefresh className={`${EN_LINEA} -scale-x-100`} /> {t('store.qrUseVeltrix')}</button>}
                    </div>
                  </>
                );
              })()}
              {modo.habitacion && <RoomQrs link={link} storeName={form.name} />}
            </>
          ) : (
            <p className={`text-sm ${ui.muted}`}>{t('store.notPublished')}</p>
          )}
        </Card>
      </div>}
    </div>
  );
}
