'use client';
import { useCallback, useEffect, useRef, useState } from 'react';
import { rpc, supabase } from '../../../../lib/supabase';
import { prepareLogo, LOGO_ACCEPT } from '../datos/image';
import { useT } from '../../../i18n';
import { useNotice } from '../datos/notice';
import { NoticeBox } from '../interfaz/aviso';

/** Qué se muestra arriba del panel: logo y nombre, solo logo o solo nombre (el nombre registrado no cambia) */
export type BrandDisplay = 'logo_name' | 'logo' | 'name';
type Branding = { name: string; logo: string | null; logo_dark: string | null; display: BrandDisplay };
const DISPLAYS: { v: BrandDisplay; k: 'brand.showLogoName' | 'brand.showLogo' | 'brand.showName' }[] = [
  { v: 'logo_name', k: 'brand.showLogoName' }, { v: 'logo', k: 'brand.showLogo' }, { v: 'name', k: 'brand.showName' },
];

/** Qué partes de la marca se ven: sin logo subido siempre se ve el nombre */
export function brandParts(b: Pick<Branding, 'logo' | 'logo_dark' | 'display'> | null | undefined) {
  const hasLogo = !!(b?.logo || b?.logo_dark);
  const display = b?.display ?? 'logo_name';
  return { logo: hasLogo && display !== 'name', name: !hasLogo || display !== 'logo' };
}
const EVT = 'vx-branding';

/** Los PNG se guardan con -t en el nombre para mostrarlos sin recuadro */
export function isTransparentLogo(path?: string | null) { return !!path && /-t\.\w+$/.test(path); }

export function orgLogoUrl(path: string | null | undefined) {
  if (!path) return null;
  return `${process.env.NEXT_PUBLIC_SUPABASE_URL ?? ''}/storage/v1/object/public/org-logos/${path}`;
}

/** Nombre y logos de la empresa; se actualizan solos cuando el administrador los cambia */
export function useOrgBranding(orgId?: string | null) {
  const [b, setB] = useState<Branding | null>(null);
  const load = useCallback(() => {
    if (!orgId) return;
    rpc<Branding | null>('org_branding', { p_org: orgId }).then((r) => { if (r) setB(r); }).catch(() => {});
  }, [orgId]);
  useEffect(() => {
    load();
    window.addEventListener(EVT, load);
    return () => window.removeEventListener(EVT, load);
  }, [load]);
  return b;
}

function LogoImg({ path, name, size, cls, fit }: { path: string; name: string; size: number; cls: string; fit?: boolean }) {
  const url = orgLogoUrl(path);
  const [bad, setBad] = useState(false);
  if (!url || bad) return null;
  // Casilla fija (panel de arriba): cualquier forma o tamaño cabe centrado en el mismo cuadro
  if (fit) return (
    // eslint-disable-next-line @next/next/no-img-element
    <img src={url} alt={name} onError={() => setBad(true)} style={{ width: size, height: size }} className={`object-contain ${isTransparentLogo(path) ? '' : 'rounded-lg'} ${cls}`} />
  );
  // PNG (marcado -t): tal cual, sin recuadro. Otros formatos: imagen en cuadro.
  return isTransparentLogo(path)
    // eslint-disable-next-line @next/next/no-img-element
    ? <img src={url} alt={name} onError={() => setBad(true)} style={{ height: size, maxWidth: size * 2.5 }} className={`shrink-0 object-contain ${cls}`} />
    // eslint-disable-next-line @next/next/no-img-element
    : <img src={url} alt={name} onError={() => setBad(true)} style={{ width: size, height: size }} className={`shrink-0 rounded-lg object-cover ${cls}`} />;
}

/** Muestra el logo de día o de noche según el modo; si hay uno solo, el mismo en ambos */
export function OrgLogo({ day, night, name, size = 32, fit }: { day?: string | null; night?: string | null; name: string; size?: number; fit?: boolean }) {
  if (day && night) return (
    <>
      <LogoImg path={day} name={name} size={size} cls="dark:hidden" fit={fit} />
      <LogoImg path={night} name={name} size={size} cls="hidden dark:block" fit={fit} />
    </>
  );
  const one = day || night;
  return one ? <LogoImg path={one} name={name} size={size} cls="" fit={fit} /> : null;
}

/** Una casilla de logo (día o noche) en el editor */
function LogoSlot({ orgId, dark, current, label, busy, setBusy, done, other }: {
  orgId: string; dark: boolean; current: string | null; label: string; busy: boolean;
  setBusy: (v: boolean) => void; done: (ok: boolean, text: string) => void; other: string | null;
}) {
  const { t } = useT();
  const file = useRef<HTMLInputElement>(null);
  const pick = async (f: File | undefined) => {
    if (!f) return;
    setBusy(true);
    try {
      // Se ajusta solo: recorta los bordes vacíos, lo achica y conserva la transparencia (también en iPhone)
      const lg = await prepareLogo(f);
      const blob = lg.blob; const ext = lg.ext; const tag = lg.transparent ? '-t' : '';
      const path = `${orgId}/logo${dark ? '-n' : ''}-${Date.now()}${tag}.${ext}`;
      const { error } = await supabase.storage.from('org-logos').upload(path, blob, { contentType: blob.type, cacheControl: '31536000', upsert: false });
      if (error) throw new Error(error.message);
      await rpc('set_org_branding', { p_org: orgId, p_logo: path, p_dark: dark });
      if (current && current !== other) await supabase.storage.from('org-logos').remove([current]);
      done(true, t('brand.saved'));
    } catch (e) {
      const m = (e as Error).message ?? '';
      done(false, m.includes('PHOTO_HEIC') ? t('photo.heic') : m.includes('PHOTO_UNREADABLE') ? t('photo.unreadable') : m.includes('PHOTO_TOO_BIG') ? t('photo.tooBig') : t('brand.failed'));
    } finally { setBusy(false); if (file.current) file.current.value = ''; }
  };
  const clear = async () => {
    setBusy(true);
    try {
      await rpc('set_org_branding', { p_org: orgId, p_clear: true, p_dark: dark });
      if (current) await supabase.storage.from('org-logos').remove([current]);
      done(true, t('brand.saved'));
    } catch { done(false, t('brand.failed')); } finally { setBusy(false); }
  };
  return (
    <div className="min-w-0 flex-1">
      <p className="text-xs font-semibold">{label}</p>
      <div className={`mt-1 grid h-24 place-items-center overflow-hidden rounded-xl border border-dashed border-slate-300 ${dark ? 'bg-slate-900' : 'bg-white'} dark:border-slate-700`}>
        {current ? <LogoImg path={current} name={label} size={80} cls="" /> : <span className={`text-[10px] ${dark ? 'text-slate-400' : 'text-slate-500'}`}>{t('brand.noLogo')}</span>}
      </div>
      <div className="mt-2 flex flex-wrap gap-2">
        <button type="button" disabled={busy} onClick={() => file.current?.click()}
          className="rounded-lg border border-slate-300 px-3 py-1.5 text-xs font-semibold cursor-pointer dark:border-slate-700">{t('brand.logo')}</button>
        {current && <button type="button" disabled={busy} onClick={clear}
          className="rounded-lg border border-slate-300 px-3 py-1.5 text-xs font-semibold cursor-pointer dark:border-slate-700">{t('brand.removeLogo')}</button>}
        <input ref={file} type="file" accept={LOGO_ACCEPT} className="hidden" onChange={(e) => pick(e.target.files?.[0])} />
      </div>
    </div>
  );
}

/** Editor del administrador: logos (día y noche) de su empresa y qué se muestra arriba del panel.
 *  El nombre es el registrado al crear la empresa y aquí no se cambia. */
export function BrandingCard({ orgId }: { orgId: string }) {
  const { t } = useT();
  const b = useOrgBranding(orgId);
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useNotice();

  const done = (ok: boolean, text: string) => { setMsg({ ok, text }); if (ok) window.dispatchEvent(new Event(EVT)); };
  const saveDisplay = async (display: BrandDisplay) => {
    setBusy(true);
    try { await rpc('set_org_branding', { p_org: orgId, p_display: display }); done(true, t('brand.saved')); }
    catch { done(false, t('brand.failed')); } finally { setBusy(false); }
  };
  const hasLogo = !!(b?.logo || b?.logo_dark);

  return (
    <div className="rounded-xl border border-slate-200 p-4 dark:border-slate-800">
      <p className="text-sm font-bold">{t('brand.title')}</p>
      <div className="mt-3 flex gap-3">
        <LogoSlot orgId={orgId} dark={false} current={b?.logo ?? null} other={b?.logo_dark ?? null} label={t('brand.logoDay')} busy={busy} setBusy={setBusy} done={done} />
        <LogoSlot orgId={orgId} dark current={b?.logo_dark ?? null} other={b?.logo ?? null} label={t('brand.logoNight')} busy={busy} setBusy={setBusy} done={done} />
      </div>
      <p className="mt-3 text-xs font-semibold">{t('brand.name')}</p>
      <p className="mt-1 text-sm">{b?.name ?? ''}</p>
      <p className="mt-3 text-xs font-semibold">{t('brand.display')}</p>
      <div className="mt-1 flex flex-wrap gap-2">
        {DISPLAYS.map((d) => {
          const on = (b?.display ?? 'logo_name') === d.v;
          return (
            <button key={d.v} type="button" aria-pressed={on} disabled={busy || on || (d.v !== 'name' && !hasLogo)} onClick={() => saveDisplay(d.v)}
              className={`rounded-lg border px-3 py-1.5 text-xs font-semibold cursor-pointer disabled:cursor-default ${on ? 'border-blue-600 bg-blue-600 text-white' : 'border-slate-300 disabled:opacity-50 dark:border-slate-700'}`}>{t(d.k)}</button>
          );
        })}
      </div>
      {!hasLogo && <p className="mt-1 text-[11px] text-slate-500 dark:text-slate-400">{t('brand.displayNoLogo')}</p>}
      <NoticeBox msg={msg} variant="text" className="mt-2 !text-xs !font-normal" />
    </div>
  );
}
