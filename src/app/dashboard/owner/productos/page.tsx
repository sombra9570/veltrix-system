'use client';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { supabase, rpc } from '../../../../lib/supabase';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { usePaged, ShowMore } from '../../_nucleo/interfaz/paged';
import { useT } from '../../../i18n';
import { money, parseAmount, parseOptionalAmount } from '../../_nucleo/datos/format';
import { useOwner } from '../owner-context';
import { allFoodCategories } from '../../_nucleo/organizacion/rubro-comida';
import { ModelForm } from './model-form';
import { uploadNewPhoto, useCanPhoto } from './new-photo';
import { PhotoSlot, photoErrorKey } from '../../_nucleo/interfaz/photo-picker';
import { Loading } from '../../_nucleo/interfaz/fit';
import { ModsManager } from '../../_rubros/restaurante/mods';
import { storeThumbUrl } from '../../_nucleo/datos/image';
import { CategoryBar, type Cat } from './categories';
import { RecipeEditor } from './recipe-editor';
import { useOrgServices } from '../../_nucleo/organizacion/org-services';
import { useNotice } from '../../_nucleo/datos/notice';
import { BUSINESS_CATEGORIES } from '../../../business-catalog';
import { NoticeBox } from '../../_nucleo/interfaz/aviso';
import { friendlyError } from '../../_nucleo/datos/errores';
import { useLoadOnOpen } from '../../_nucleo/datos/sync';
import { IconClose, IconChevronDown, EN_LINEA } from '../../../icons';

type Company = { id: string; org_id: string; legal_name: string; base_currency: string };
type Product = {
  id: string; sku: string; name: string; price: number; currency: string;
  type: 'good' | 'service' | 'ingredient' | 'combo'; track: boolean; unit: string; active: boolean;
  stock: Record<string, number>; model?: string | null; size?: string | null; color?: string | null;
  cost?: number | null; recipe_n?: number; recipe_cost?: number | null; category?: string | null; photo?: string | null;
  barcode?: string | null; fractional?: boolean; wholesale?: number | null;
  /** Farmacia: principio activo, laboratorio, pide receta, controlado y la caja (unidades y precio) */
  ingredient?: string | null; lab?: string | null; rx?: boolean; controlled?: boolean; pack_units?: number | null; pack_price?: number | null;
};
type Admin = { branches: { id: string; name: string }[]; products: Product[] };
type Row = { kind: 'p'; p: Product } | { kind: 'm'; model: string; items: Product[] };
type Form = {
  id: string | null; name: string; price: string; type: 'good' | 'service' | 'ingredient' | 'combo'; track: boolean; unit: string; sku: string; stock: string; category: string;
  /** Tienda y distribuidora: código de barras, venta fraccionada (2,5 m) y precio por mayor */
  barcode: string; fractional: boolean; wholesale: string;
  /** Farmacia: principio activo, laboratorio, receta, controlado y la caja */
  ingredient: string; lab: string; rx: boolean; controlled: boolean; packUnits: string; packPrice: string;
};
const pharmaEmpty = { ingredient: '', lab: '', rx: false, controlled: false, packUnits: '', packPrice: '' };

const empty: Form = { id: null, name: '', price: '', type: 'good', track: true, unit: 'unid', sku: '', stock: '', category: '', barcode: '', fractional: false, wholesale: '', ...pharmaEmpty };
/** Formulario de un producto que ya existe */
const formOf = (p: Product): Form => ({
  id: p.id, name: p.name, price: String(p.type === 'ingredient' ? p.cost ?? 0 : p.price), type: p.type, track: p.track, unit: p.unit, sku: p.sku, stock: '',
  category: p.category ?? '', barcode: p.barcode ?? '', fractional: !!p.fractional, wholesale: p.wholesale != null ? String(p.wholesale) : '',
  ingredient: p.ingredient ?? '', lab: p.lab ?? '', rx: !!p.rx, controlled: !!p.controlled,
  packUnits: p.pack_units != null ? String(p.pack_units) : '', packPrice: p.pack_price != null ? String(p.pack_price) : '',
});
/** Errores del código de barras del producto */
const PRODUCT_ERRORS = [
  { match: 'BARCODE_TAKEN', key: 'prod.e.barcodeTaken' as const }, { match: 'BARCODE_INVALID', key: 'prod.e.barcodeInvalid' as const },
  { match: 'PACK_INCOMPLETE', key: 'prod.e.packIncomplete' as const }, { match: 'PACK_UNITS', key: 'prod.e.packUnits' as const },
];

export default function ProductsPage() {
  const { t, lang } = useT();
  const [companies, setCompanies] = useState<Company[]>([]);
  const [companyId, setCompanyId] = useState('');
  const [data, setData] = useState<Admin | null>(null);
  const [branchId, setBranchId] = useState('');
  const [form, setForm] = useState<Form | null>(null);
  const { categories, storeEnabled, modules } = useOwner();
  // Opciones de los platos (término, tamaño, extras): restaurante, comida rápida, cafetería y panadería
  const food = modules.includes('restaurant') || categories.includes('bakery');
  // Restaurante: los insumos se crean y se ven en Insumos; aquí solo los platos y lo que se vende
  const suppliesApart = modules.includes('restaurant') || allFoodCategories(categories);
  const [modsOpen, setModsOpen] = useState(false);
  const svc = useOrgServices(); // "Opciones de los platos" lo enciende el administrador
  // Receta del plato (insumos que descuenta al venderse)
  const [recipeOf, setRecipeOf] = useState<Product | null>(null);
  const apparel = categories.includes('clothing');
  // Tienda (ferretería, farmacia, almacén…) y distribuidora: código de barras, venta fraccionada y precio por mayor
  const saleInfo = modules.some((m) => m === 'retail' || m === 'distribution');
  // Farmacia: principio activo, laboratorio, receta, controlado y venta por caja
  const pharmacy = categories.includes('pharmacy');
  // "Servicio" solo en rubros de servicios (que además venden productos); un rubro de productos vende productos
  const offersServices = categories.length === 0 || categories.some((c) => BUSINESS_CATEGORIES.find((b) => b.id === c)?.kind === 'services');
  const [modelOpen, setModelOpen] = useState(false);
  const [modelAdd, setModelAdd] = useState<{ name: string; price: number; category: string } | null>(null);
  const [modelEdit, setModelEdit] = useState<{ model: string; name: string; price: string; category: string; photo: string | null } | null>(null);
  const [modelPhoto, setModelPhoto] = useState<File | null>(null);
  const [inMenu, setInMenu] = useState(true);
  const [query, setQuery] = useState('');
  const [busy, setBusy] = useState(false);
  const [photo, setPhoto] = useState<File | null>(null);
  const [photoKey, setPhotoKey] = useState('n0'); // vacía la foto al crear otro
  const nameRef = useRef<HTMLInputElement>(null);
  const canPhoto = useCanPhoto(companyId);
  const [msg, , flash] = useNotice();
  // Categorías: se crean aquí y ordenan los productos en el Punto de venta
  const [cats, setCats] = useState<Cat[]>([]);
  const [catSel, setCatSel] = useState<string>(''); // '' = todas · 'none' = sin categoría
  const loadCats = useCallback(async () => {
    if (!companyId) return;
    setCats(await rpc<Cat[]>('product_categories_list', { p_company: companyId }).catch(() => []) ?? []);
  }, [companyId]);
  useLoadOnOpen(loadCats);

  useEffect(() => {
    supabase.from('companies').select('id, org_id, legal_name, base_currency').is('deleted_at', null).order('created_at')
      .then(({ data }) => {
        const list = (data ?? []) as Company[];
        setCompanies(list);
        if (list.length) setCompanyId(list[0].id);
      });
  }, []);

  const load = useCallback(async () => {
    if (!companyId) return;
    try {
      const d = await rpc<Admin>('products_admin', { p_company: companyId });
      setData(d);
      setBranchId((b) => (d.branches.some((x) => x.id === b) ? b : d.branches[0]?.id ?? ''));
    } catch { /* sin conexión */ }
  }, [companyId]);

  useLoadOnOpen(load);


  const company = companies.find((c) => c.id === companyId);

  // Catálogo: cada producto, y cada prenda con tallas y colores como UNA fila (su stock por talla y color está en Inventario)
  const rows = useMemo<Row[]>(() => {
    const out: Row[] = []; const models = new Map<string, Product[]>();
    for (const x of data?.products ?? []) {
      if (suppliesApart && x.type === 'ingredient') continue;
      if (x.model) { const k = x.model.toLowerCase(); if (!models.has(k)) { models.set(k, []); out.push({ kind: 'm', model: x.model, items: models.get(k)! }); } models.get(k)!.push(x); }
      else out.push({ kind: 'p', p: x });
    }
    return out;
  }, [data, suppliesApart]);
  // Sin existencia: 0 en todas las sucursales (solo así se puede eliminar)
  const noStock = (x: Product) => Object.values(x.stock ?? {}).every((q) => Number(q) <= 0);
  const removeRow = async (r: Row) => {
    if (!company) return;
    const label = r.kind === 'p' ? r.p.name : r.model;
    if (!window.confirm(t('inv.deleteZeroConfirm', { name: label }))) return;
    setBusy(true);
    try {
      if (r.kind === 'p') await rpc('delete_product', { p_product: r.p.id });
      else await rpc('delete_product_model', { p_company: company.id, p_model: r.model });
      flash(true, t('prod.deleted', { name: label }));
      await load(); await loadCats();
    } catch (e) {
      const m = (e as Error).message;
      flash(false, /HAS_STOCK/.test(m) ? t('prod.hasStock') : friendlyError(m, t));
    } finally { setBusy(false); }
  };
  const delBtn = (r: Row) => (
    <button type="button" disabled={busy} onClick={() => void removeRow(r)} aria-label={t('prod.delete')} title={t('prod.delete')}
      className="grid h-8 w-8 place-items-center rounded-lg border border-slate-300 text-sm cursor-pointer hover:border-red-400 hover:text-red-600 disabled:opacity-50 dark:border-slate-700">🗑️</button>
  );
  const rowCat = (r: Row) => (r.kind === 'p' ? r.p.category : r.items[0]?.category) ?? null;
  const list = useMemo(() => {
    const q = query.trim().toLowerCase();
    return rows.filter((r) => !catSel || (catSel === 'none' ? !rowCat(r) : rowCat(r) === catSel))
      .filter((r) => !q || (r.kind === 'p' ? r.p.name.toLowerCase().includes(q) || r.p.sku.toLowerCase().includes(q)
        : r.model.toLowerCase().includes(q) || r.items.some((x) => x.sku.toLowerCase().includes(q))));
  }, [rows, query, catSel]);
  const paged = usePaged(list, 40, list);

  // Guardar; con "Guardar y crear otro" queda el formulario limpio con el mismo tipo y categoría para cargar el siguiente
  const save = async (again = false) => {
    if (!form || !companyId) return;
    const price = parseAmount(form.price);
    if (!form.name.trim() || Number.isNaN(price) || price < 0) return flash(false, t('cash.invalidAmount'));
    const wholesale = parseOptionalAmount(form.wholesale);
    if (wholesale !== null && wholesale < 0) return flash(false, t('cash.invalidAmount'));
    const packUnits = form.packUnits.trim() ? parseInt(form.packUnits, 10) : null;
    const packPrice = parseOptionalAmount(form.packPrice);
    if (pharmacy && form.type === 'good' && ((packUnits === null) !== (packPrice === null))) return flash(false, t('prod.e.packIncomplete'));
    if (packUnits !== null && (packUnits < 2 || packUnits > 10000)) return flash(false, t('prod.e.packUnits'));
    if (packPrice !== null && packPrice < 0) return flash(false, t('cash.invalidAmount'));
    setBusy(true);
    try {
      const id = await rpc<string>('save_product', {
        p_id: form.id, p_company: companyId, p_name: form.name, p_price: form.type === 'ingredient' ? 0 : price,
        // Restaurante: los productos no llevan stock propio; se preparan con su receta, que descuenta los insumos
        p_type: form.type, p_track: form.type === 'ingredient' || (form.type === 'good' && form.track && !suppliesApart),
        p_sku: form.sku || null, p_unit: form.unit, p_active: true,
      });
      // Categoría del producto (para el Punto de venta)
      const prev = form.id ? data?.products.find((x) => x.id === form.id)?.category ?? '' : '';
      if (id && form.type !== 'ingredient' && (form.category || '') !== (prev || '')) await rpc('set_product_category', { p_product: id, p_category: form.category || null });
      // Código de barras, venta fraccionada y precio por mayor (solo si cambió)
      const was = form.id ? data?.products.find((x) => x.id === form.id) : undefined;
      if (id && saleInfo && form.type !== 'ingredient'
        && ((was?.barcode ?? '') !== form.barcode.trim() || !!was?.fractional !== form.fractional || (was?.wholesale ?? null) !== wholesale)) {
        await rpc('set_product_sale_info', { p_product: id, p_barcode: form.barcode.trim() || null, p_fractional: form.fractional, p_wholesale: wholesale });
      }
      // Farmacia: principio activo, laboratorio, receta, controlado y caja (solo si cambió)
      if (id && pharmacy && form.type === 'good'
        && ((was?.ingredient ?? '') !== form.ingredient.trim() || (was?.lab ?? '') !== form.lab.trim() || !!was?.rx !== form.rx
          || !!was?.controlled !== form.controlled || (was?.pack_units ?? null) !== packUnits || (was?.pack_price != null ? Number(was.pack_price) : null) !== packPrice)) {
        await rpc('set_product_pharma_info', {
          p_product: id, p_ingredient: form.ingredient.trim() || null, p_lab: form.lab.trim() || null, p_rx: form.rx || form.controlled,
          p_controlled: form.controlled, p_pack_units: packUnits, p_pack_price: packPrice,
        });
      }
      // Insumo: lo que se escribe es su costo por unidad
      if (id && form.type === 'ingredient') await rpc('set_product_cost', { p_product: id, p_cost: price });
      const q = form.type === 'ingredient' || form.fractional ? parseAmount(form.stock || '0') : Math.floor(Number(form.stock));
      if (id && (form.type === 'ingredient' || (form.type === 'good' && form.track && !suppliesApart)) && q > 0 && branchId) {
        await rpc('inv_receive', { p_branch: branchId, p_supplier: null, p_items: [{ product_id: id, qty: q, cost: form.type === 'ingredient' ? price : 0 }], p_doc_ref: null, p_due_days: null });
      }
      if (!form.id && inMenu && !storeEnabled && id && form.type !== 'ingredient') {
        // Si la carta ya llegó al límite del plan, el producto igual queda creado
        await rpc('set_product_store', { p_product: id, p_in_store: true, p_description: null }).catch(() => undefined);
      }
      let photoFailed = '';
      if (photo && id) {
        const org = companies.find((c) => c.id === companyId)?.org_id;
        try {
          if (!org) throw new Error('');
          await rpc('set_product_photo', { p_product: id, p_path: await uploadNewPhoto(org, companyId, id, photo) });
        } catch (pe) { photoFailed = t(photoErrorKey((pe as Error).message)); }
      }
      setPhoto(null);
      flash(!photoFailed, photoFailed ? `${t('prod.saved')} · ${photoFailed}` : t('prod.saved'));
      if (again && !form.id) {
        setForm({ ...empty, type: form.type, category: form.category, unit: form.unit, track: form.track });
        setPhotoKey((k) => `n${Number(k.slice(1)) + 1}`);
        setTimeout(() => nameRef.current?.focus(), 0);
      } else setForm(null);
      await load();
    } catch (err) {
      flash(false, friendlyError((err as Error).message, t, PRODUCT_ERRORS));
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="space-y-5">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div className="min-w-0">
          <h1 className="text-xl font-extrabold sm:text-2xl">📦 {t('prod.title')}</h1>
          <p className={`text-sm ${ui.muted}`}>{t('prod.subtitle')}</p>
        </div>
        <div className="flex flex-wrap gap-2 max-sm:w-full">
          {apparel && <button type="button" onClick={() => { setModelOpen(true); setForm(null); }} className={`${ui.btnPrimary} max-sm:w-full`}>🏷️ {t('mod.new')}</button>}
          {food && company && svc?.mods && <button type="button" onClick={() => setModsOpen(true)} className={`${ui.btnGhost} max-sm:w-full`}>🧩 {t('mods.btn')}</button>}
          <button type="button" onClick={() => { setForm({ ...empty, category: catSel && catSel !== 'none' ? catSel : '' }); setPhoto(null); setPhotoKey((k) => `n${Number(k.slice(1)) + 1}`); setModelOpen(false); }} className={`${apparel ? ui.btnGhost : ui.btnPrimary} max-sm:w-full`}>+ {t('prod.add')}</button>
        </div>
      </div>

      <NoticeBox msg={msg} />

      {recipeOf && company && (
        <RecipeEditor product={{ id: recipeOf.id, name: recipeOf.name, price: Number(recipeOf.price) }}
          fmt={(n) => money(n, company.base_currency, lang)}
          ingredients={(data?.products ?? []).filter((x) => x.track && x.active && x.id !== recipeOf.id).map((x) => ({ id: x.id, name: x.name, unit: x.unit, cost: Number(x.cost ?? 0) }))}
          onClose={() => setRecipeOf(null)} onSaved={async () => { setRecipeOf(null); flash(true, t('rec.saved')); await load(); }} />
      )}

      {modsOpen && company && (
        <ModsManager companyId={company.id} currency={company.base_currency} onClose={() => setModsOpen(false)}
          products={(data?.products ?? []).filter((x) => !x.model && x.active && x.type !== 'ingredient').map((x) => ({ id: x.id, name: x.name }))} />
      )}

      {/* Empresa y sucursal (para ver y contar el stock) */}
      {(companies.length > 1 || (data?.branches.length ?? 0) > 1) && (
        <div className="grid gap-3 sm:grid-cols-2">
          {companies.length > 1 && (
            <div>
              <label className={ui.label}>{t('prod.company')}</label>
              <select value={companyId} onChange={(e) => setCompanyId(e.target.value)} className={ui.input}>
                {companies.map((c) => <option key={c.id} value={c.id}>{c.legal_name}</option>)}
              </select>
            </div>
          )}
          {(data?.branches.length ?? 0) > 1 && (
            <div>
              <label className={ui.label}>{t('team.branch')}</label>
              <select value={branchId} onChange={(e) => setBranchId(e.target.value)} className={ui.input}>
                {data!.branches.map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}
              </select>
            </div>
          )}
        </div>
      )}

      {(modelOpen || modelAdd) && company && (
        <ModelForm key={modelAdd?.name ?? 'new'} companyId={company.id} orgId={company.org_id} canPhoto={canPhoto} currency={company.base_currency}
          cats={cats} initial={modelAdd ?? undefined} defaultCategory={catSel && catSel !== 'none' ? catSel : ''} onCancel={() => { setModelOpen(false); setModelAdd(null); }}
          onDone={async (text) => { setModelOpen(false); setModelAdd(null); flash(true, text); await load(); await loadCats(); }} />
      )}

      {/* Editar una prenda: nombre, precio, categoría y foto para todas sus tallas y colores */}
      {modelEdit && company && (
        <Card className="!p-4">
          <form onSubmit={async (e) => {
            e.preventDefault();
            const price = parseAmount(modelEdit.price);
            if (!modelEdit.name.trim() || Number.isNaN(price) || price < 0) return flash(false, t('cash.invalidAmount'));
            setBusy(true);
            try {
              await rpc('update_product_model', { p_company: company.id, p_model: modelEdit.model, p_name: modelEdit.name.trim(), p_price: price, p_category: modelEdit.category || null });
              let extra = '';
              if (modelPhoto) {
                try { await rpc('set_model_photo', { p_company: company.id, p_model: modelEdit.name.trim(), p_path: await uploadNewPhoto(company.org_id, company.id, modelEdit.name.trim().replace(/[^a-z0-9]+/gi, '-').slice(0, 30) || 'm', modelPhoto) }); }
                catch (pe) { extra = ` · ${t(photoErrorKey((pe as Error).message))}`; }
              }
              setModelEdit(null); setModelPhoto(null);
              flash(!extra, t('prod.saved') + extra);
              await load(); await loadCats();
            } catch (e2) {
              const m = (e2 as Error).message;
              flash(false, friendlyError(m, t, [{ match: 'MODEL_EXISTS', key: 'mod.exists' }]));
            } finally { setBusy(false); }
          }} className="space-y-3">
            <div className="flex items-center justify-between gap-2">
              <h2 className="text-base font-extrabold">✏️ {t('prod.edit')}</h2>
              <button type="button" onClick={() => { setModelEdit(null); setModelPhoto(null); }} aria-label={t('prod.cancel')}
                className="grid h-8 w-8 place-items-center rounded-lg border border-slate-300 text-sm cursor-pointer dark:border-slate-700"><IconClose className="h-4 w-4" /></button>
            </div>
            <div className="flex gap-3">
              {canPhoto && <PhotoSlot key={modelEdit.model} current={storeThumbUrl(modelEdit.photo) ?? null} onFile={setModelPhoto} size="h-[4.75rem] w-[4.75rem]" />}
              <div className="min-w-0 flex-1 space-y-2">
                <input required autoFocus value={modelEdit.name} onChange={(e) => setModelEdit({ ...modelEdit, name: e.target.value })} placeholder={t('mod.name')} aria-label={t('mod.name')} className={ui.input} />
                <div className={`grid gap-2 ${cats.length > 0 ? 'grid-cols-2' : 'grid-cols-1'}`}>
                  <div className="relative">
                    <input required inputMode="decimal" value={modelEdit.price} onChange={(e) => setModelEdit({ ...modelEdit, price: e.target.value })} placeholder={t('prod.price')} aria-label={t('prod.price')} className={`${ui.input} !pe-14`} />
                    <span className={`pointer-events-none absolute inset-y-0 end-3 grid place-items-center text-xs font-bold ${ui.muted}`}>{company.base_currency}</span>
                  </div>
                  {cats.length > 0 && (
                    <select value={modelEdit.category} onChange={(e) => setModelEdit({ ...modelEdit, category: e.target.value })} aria-label={t('pcat.category')} className={ui.input}>
                      <option value="">{t('pcat.none')}</option>
                      {cats.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
                    </select>
                  )}
                </div>
              </div>
            </div>
            <p className={`text-xs ${ui.muted}`}>{t('mod.editHint')}</p>
            <div className="flex justify-end">
              <button type="submit" disabled={busy} className={`${ui.btnPrimary} max-sm:flex-1`}>{busy ? t('common.wait') : t('prod.save')}</button>
            </div>
          </form>
        </Card>
      )}

      {form && (
        <Card className="!p-4">
          {/* Producto en una sola tarjeta compacta: lo de siempre a la vista y lo ocasional en "Más opciones" */}
          <form onSubmit={(e) => { e.preventDefault(); void save(false); }} className="space-y-3">
            <div className="flex items-center justify-between gap-2">
              <h2 className="text-base font-extrabold">{form.id ? `✏️ ${t('prod.edit')}` : `+ ${t('prod.add')}`}</h2>
              <button type="button" onClick={() => setForm(null)} aria-label={t('prod.cancel')}
                className="grid h-8 w-8 place-items-center rounded-lg border border-slate-300 text-sm cursor-pointer dark:border-slate-700"><IconClose className="h-4 w-4" /></button>
            </div>

            <div className="flex gap-3">
              {canPhoto && (form.type === 'good' || form.type === 'combo') && (
                <PhotoSlot key={form.id ?? photoKey} current={form.id ? storeThumbUrl(data?.products.find((x) => x.id === form.id)?.photo) ?? null : null} onFile={setPhoto} size="h-[4.75rem] w-[4.75rem]" />
              )}
              <div className="min-w-0 flex-1 space-y-2">
                <input ref={nameRef} required autoFocus value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })}
                  placeholder={t('prod.name')} aria-label={t('prod.name')} className={ui.input} />
                <div className={`grid gap-2 ${form.type !== 'ingredient' && cats.length > 0 ? 'grid-cols-2' : 'grid-cols-1'}`}>
                  <div className="relative">
                    <input required inputMode="decimal" value={form.price} onChange={(e) => setForm({ ...form, price: e.target.value })}
                      placeholder={form.type === 'ingredient' ? t('rec.costPer', { unit: form.unit || 'unid' }) : t('prod.price')}
                      aria-label={form.type === 'ingredient' ? t('rec.costPer', { unit: form.unit || 'unid' }) : t('prod.price')} className={`${ui.input} !pe-14`} />
                    <span className={`pointer-events-none absolute inset-y-0 end-3 grid place-items-center text-xs font-bold ${ui.muted}`}>{company?.base_currency}</span>
                  </div>
                  {form.type !== 'ingredient' && cats.length > 0 && (
                    <select value={form.category} onChange={(e) => setForm({ ...form, category: e.target.value })} aria-label={t('pcat.category')} className={ui.input}>
                      <option value="">{t('pcat.none')}</option>
                      {cats.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
                    </select>
                  )}
                </div>
              </div>
            </div>

            {/* Tipo: una fila de opciones chicas (si solo hay una, no se muestra) */}
            {(() => {
              const types = (food ? (suppliesApart ? ['good', 'combo', 'service'] : ['good', 'combo', 'ingredient', 'service']) : ['good', 'service'] as const)
                .filter((ty) => ty !== 'service' || offersServices || form.type === 'service') as Form['type'][];
              return types.length > 1 && (
            <div className="flex flex-wrap gap-1.5" role="group" aria-label={t('prod.type')}>
              {types.map((ty) => (
                <button key={ty} type="button" aria-pressed={form.type === ty} onClick={() => setForm({ ...form, type: ty, unit: ty === 'ingredient' && form.unit === 'unid' ? 'kg' : form.unit })}
                  className={`rounded-full px-3 py-1.5 text-xs font-bold transition cursor-pointer ${form.type === ty ? 'bg-blue-600 text-white' : 'border border-slate-300 dark:border-slate-700'}`}>
                  {ty === 'good' ? `📦 ${t('prod.good')}` : ty === 'service' ? `🛠️ ${t('prod.service')}` : ty === 'combo' ? `🍔 ${t('rec.combo')}` : `🧂 ${t('rec.ingredientType')}`}
                </button>
              ))}
            </div>
              );
            })()}
            {form.type === 'ingredient' && <p className={`-mt-1 text-xs ${ui.muted}`}>{t('rec.ingredientHint')}</p>}
            {form.type === 'combo' && <p className={`-mt-1 text-xs ${ui.muted}`}>{t('rec.comboHint')}</p>}

            {/* Stock inicial y unidad: solo donde se cuenta el stock */}
            {((form.type === 'good' && form.track && !suppliesApart) || form.type === 'ingredient') && (
              <div className="grid grid-cols-2 gap-2">
                {!form.id ? (
                  <input inputMode="decimal" value={form.stock} onChange={(e) => setForm({ ...form, stock: form.type === 'ingredient' || form.fractional ? e.target.value.replace(/[^\d.,]/g, '') : e.target.value.replace(/\D/g, '') })}
                    placeholder={t('prod.stockInit')} aria-label={t('prod.stockInit')} className={ui.input} />
                ) : <span />}
                <input value={form.unit} onChange={(e) => setForm({ ...form, unit: e.target.value })} placeholder={t('prod.unit')} aria-label={t('prod.unit')} className={ui.input} />
              </div>
            )}

            {/* Farmacia: principio activo, laboratorio, receta y venta por caja */}
            {pharmacy && form.type === 'good' && (
              <div className="space-y-2 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
                <div className="grid grid-cols-2 gap-2">
                  <input value={form.ingredient} maxLength={120} onChange={(e) => setForm({ ...form, ingredient: e.target.value })}
                    placeholder={t('prod.ingredient')} aria-label={t('prod.ingredient')} className={ui.input} />
                  <input value={form.lab} maxLength={80} onChange={(e) => setForm({ ...form, lab: e.target.value })}
                    placeholder={t('prod.lab')} aria-label={t('prod.lab')} className={ui.input} />
                </div>
                <div className="grid grid-cols-2 gap-2">
                  <input inputMode="numeric" value={form.packUnits} onChange={(e) => setForm({ ...form, packUnits: e.target.value.replace(/\D/g, '') })}
                    placeholder={t('prod.packUnits')} aria-label={t('prod.packUnits')} className={ui.input} />
                  <input inputMode="decimal" value={form.packPrice} onChange={(e) => setForm({ ...form, packPrice: e.target.value.replace(/[^\d.,]/g, '') })}
                    placeholder={t('prod.packPrice')} aria-label={t('prod.packPrice')} className={ui.input} />
                </div>
                <label className="flex cursor-pointer items-start gap-2.5">
                  <input type="checkbox" checked={form.rx || form.controlled} disabled={form.controlled} onChange={(e) => setForm({ ...form, rx: e.target.checked })} className="mt-0.5 h-4 w-4" />
                  <span className="text-sm"><span className="font-semibold">{t('prod.rx')}</span> <span className={`text-xs ${ui.muted}`}>· {t('prod.rxHint')}</span></span>
                </label>
                <label className="flex cursor-pointer items-start gap-2.5">
                  <input type="checkbox" checked={form.controlled} onChange={(e) => setForm({ ...form, controlled: e.target.checked })} className="mt-0.5 h-4 w-4" />
                  <span className="text-sm"><span className="font-semibold">{t('prod.controlled')}</span> <span className={`text-xs ${ui.muted}`}>· {t('prod.controlledHint')}</span></span>
                </label>
              </div>
            )}

            {/* Lo ocasional */}
            <details className="group rounded-xl border border-slate-200 dark:border-slate-800">
              <summary className="flex cursor-pointer list-none items-center justify-between px-3 py-2 text-sm font-semibold">
                {t('prod.more')}<span className={`text-xs transition group-open:rotate-180 ${ui.muted}`}><IconChevronDown className={EN_LINEA} /></span>
              </summary>
              <div className="space-y-2 border-t border-slate-200 p-3 dark:border-slate-800">
                <input value={form.sku} onChange={(e) => setForm({ ...form, sku: e.target.value })} placeholder={t('prod.sku')} aria-label={t('prod.sku')} className={ui.input} />
                {saleInfo && form.type !== 'ingredient' && (
                  <input value={form.barcode} maxLength={64} onChange={(e) => setForm({ ...form, barcode: e.target.value })} placeholder={t('prod.barcode')} aria-label={t('prod.barcode')} className={ui.input} />
                )}
                {saleInfo && (form.type === 'good' || form.type === 'combo') && (
                  <input inputMode="decimal" value={form.wholesale} onChange={(e) => setForm({ ...form, wholesale: e.target.value.replace(/[^\d.,]/g, '') })}
                    placeholder={t('prod.wholesale')} aria-label={t('prod.wholesale')} className={ui.input} />
                )}
                {saleInfo && form.type === 'good' && (
                  <label className="flex cursor-pointer items-start gap-2.5">
                    <input type="checkbox" checked={form.fractional} onChange={(e) => setForm({ ...form, fractional: e.target.checked })} className="mt-0.5 h-4 w-4" />
                    <span className="text-sm"><span className="font-semibold">{t('prod.fractional')}</span> <span className={`text-xs ${ui.muted}`}>· {t('prod.fractionalHint')}</span></span>
                  </label>
                )}
                {form.type === 'good' && !suppliesApart && (
                  <label className="flex cursor-pointer items-start gap-2.5">
                    <input type="checkbox" checked={form.track} onChange={(e) => setForm({ ...form, track: e.target.checked })} className="mt-0.5 h-4 w-4" />
                    <span className="text-sm"><span className="font-semibold">{t('prod.track')}</span> <span className={`text-xs ${ui.muted}`}>· {t('prod.trackHint')}</span></span>
                  </label>
                )}
                {!form.id && !storeEnabled && form.type !== 'ingredient' && (
                  <label className="flex cursor-pointer items-start gap-2.5">
                    <input type="checkbox" checked={inMenu} onChange={(e) => setInMenu(e.target.checked)} className="mt-0.5 h-4 w-4" />
                    <span className="text-sm"><span className="font-semibold">📋 {t('prod.inMenu')}</span> <span className={`text-xs ${ui.muted}`}>· {t('prod.inMenuHint')}</span></span>
                  </label>
                )}
              </div>
            </details>

            <div className="flex flex-wrap gap-2 sm:justify-end">
              {!form.id && (
                <button type="button" disabled={busy} onClick={() => { void save(true); }} className={`${ui.btnGhost} max-sm:flex-1`}>{t('prod.saveAndNew')}</button>
              )}
              <button type="submit" disabled={busy} className={`${ui.btnPrimary} max-sm:flex-1`}>{busy ? t('common.wait') : t('prod.save')}</button>
            </div>
          </form>
        </Card>
      )}

      {company && (
        <CategoryBar companyId={company.id} cats={cats} selected={catSel} onSelect={setCatSel}
          total={rows.filter((r) => r.kind === 'm' || r.p.type !== 'ingredient').length}
          without={rows.filter((r) => (r.kind === 'm' || r.p.type !== 'ingredient') && !rowCat(r)).length}
          onChanged={async () => { await loadCats(); await load(); }} flash={flash} />
      )}

      <input type="search" value={query} onChange={(e) => setQuery(e.target.value)} placeholder={t('prod.search')} className={ui.input} />

      <Card className="!p-0 overflow-hidden">
        {!data ? (
          <Loading list className="p-5" />
        ) : list.length === 0 ? (
          <p className={`p-5 text-sm ${ui.muted}`}>{t('prod.empty')}</p>
        ) : (
          <ul className="divide-y divide-slate-200 dark:divide-slate-800">
            {paged.visible.map((r) => {
              if (r.kind === 'm') {
                const it = r.items;
                const sizes = [...new Set(it.map((x) => x.size).filter(Boolean))];
                const colors = [...new Set(it.map((x) => x.color).filter(Boolean))];
                const prices = it.map((x) => Number(x.price));
                const lo = Math.min(...prices); const hi = Math.max(...prices);
                const units = it.reduce((a, x) => a + Number(x.stock?.[branchId] ?? 0), 0);
                const photo = it.find((x) => x.photo)?.photo ?? null;
                return (
                  <li key={`m-${r.model}`} className="flex flex-wrap items-center gap-3 p-4">
                    {/* eslint-disable-next-line @next/next/no-img-element -- foto ya comprimida al subirla (AGENTS.md) */}
                    {photo ? <img src={storeThumbUrl(photo) ?? ''} alt="" loading="lazy" className="h-11 w-11 shrink-0 rounded-lg object-cover" /> : <span className="grid h-11 w-11 shrink-0 place-items-center rounded-lg bg-slate-100 text-lg dark:bg-slate-800">👕</span>}
                    <div className="min-w-0 flex-1 basis-48">
                      <p className="truncate font-semibold">{r.model}</p>
                      <p className={`truncate text-xs ${ui.muted}`}>
                        {[sizes.join(' · '), colors.join(', ')].filter(Boolean).join(' — ')} · {money(lo, it[0].currency, lang)}{hi > lo ? ` – ${money(hi, it[0].currency, lang)}` : ''}
                      </p>
                    </div>
                    <button type="button" onClick={() => { setModelEdit({ model: r.model, name: r.model, price: String(lo), category: it[0].category ?? '', photo }); setModelPhoto(null); setForm(null); setModelOpen(false); setModelAdd(null); window.scrollTo({ top: 0, behavior: 'smooth' }); }}
                      className="rounded-lg border border-slate-300 px-3 py-1.5 text-sm font-semibold cursor-pointer dark:border-slate-700">✏️ {t('prod.edit')}</button>
                    <button type="button" onClick={() => { setModelAdd({ name: r.model, price: lo, category: it[0].category ?? '' }); setModelEdit(null); setForm(null); setModelOpen(false); window.scrollTo({ top: 0, behavior: 'smooth' }); }}
                      className="rounded-lg border border-slate-300 px-3 py-1.5 text-sm font-semibold cursor-pointer dark:border-slate-700">➕ {t('mod.sizesColors')}</button>
                    <span className={`rounded-lg border px-3 py-1.5 text-sm font-bold ${units <= 0 ? 'border-red-300 text-red-600 dark:border-red-500/40 dark:text-red-400' : 'border-slate-300 dark:border-slate-700'}`}>
                      {units} {t('mod.units')}
                    </span>
                    {it.every(noStock) && delBtn(r)}
                  </li>
                );
              }
              const p = r.p;
              const qty = p.stock?.[branchId] ?? 0;
              return (
                <li key={p.id} className={`flex flex-wrap items-center gap-3 p-4 ${p.active ? '' : 'opacity-60'}`}>
                  {/* eslint-disable-next-line @next/next/no-img-element -- foto ya comprimida al subirla (AGENTS.md) */}
                  {p.photo ? <img src={storeThumbUrl(p.photo) ?? ''} alt="" loading="lazy" className="h-11 w-11 shrink-0 rounded-lg object-cover" /> : null}
                  <div className="min-w-0 flex-1 basis-48">
                    <p className="truncate font-semibold">{p.photo ? '' : `${p.type === 'service' ? '🛠️' : p.type === 'ingredient' ? '🧂' : p.type === 'combo' ? '🍔' : '📦'} `}{p.name}</p>
                    <p className={`truncate text-xs ${ui.muted}`}>
                      {p.type === 'ingredient'
                        ? `${t('rec.ingredientType')} · ${t('rec.cost')} ${money(Number(p.cost ?? 0), p.currency, lang)} / ${p.unit}`
                        : `${p.sku} · ${money(Number(p.price), p.currency, lang)}`}
                      {food && (p.type === 'good' || p.type === 'combo') && Number(p.recipe_n ?? 0) > 0 && Number(p.recipe_cost ?? 0) > 0 && Number(p.price) > 0
                        ? ` · ${t('rec.margin')} ${Math.round(((Number(p.price) - Number(p.recipe_cost)) / Number(p.price)) * 100)}%` : ''}
                      {p.active ? '' : ` · ${t('prod.inactive')}`}
                    </p>
                  </div>
                  <button type="button" onClick={() => { setForm(formOf(p)); setPhoto(null); setModelOpen(false); window.scrollTo({ top: 0, behavior: 'smooth' }); }}
                    className="rounded-lg border border-slate-300 px-3 py-1.5 text-sm font-semibold cursor-pointer dark:border-slate-700">✏️ {t('prod.edit')}</button>
                  {food && (p.type === 'good' || p.type === 'combo') && (
                    <button type="button" onClick={() => setRecipeOf(p)}
                      className={`rounded-lg border px-3 py-1.5 text-sm font-semibold cursor-pointer ${Number(p.recipe_n ?? 0) > 0 ? 'border-blue-300 text-blue-700 dark:border-blue-500/40 dark:text-blue-300' : 'border-slate-300 dark:border-slate-700'}`}>
                      🧾 {t('rec.btn')}{Number(p.recipe_n ?? 0) > 0 ? ` · ${p.recipe_n}` : ''}
                    </button>
                  )}

                  {suppliesApart && p.type !== 'ingredient' ? null : p.track ? (
                    <span className={`rounded-lg border px-3 py-1.5 text-sm font-bold ${Number(qty) <= 0 ? 'border-red-300 text-red-600 dark:border-red-500/40 dark:text-red-400' : 'border-slate-300 dark:border-slate-700'}`}>
                      {Number(qty)} {p.unit}
                    </span>
                  ) : (
                    <span className={`text-xs ${ui.muted}`}>{p.type === 'service' ? t('prod.service') : t('prod.noStockCtl')}</span>
                  )}
                  {noStock(p) && delBtn(r)}
                </li>
              );
            })}
          </ul>
        )}
      </Card>
      <ShowMore rest={paged.rest} onClick={paged.more} />
    </div>
  );
}
