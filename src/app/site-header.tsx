'use client';
import { useState } from 'react';
import Link from 'next/link';
import { useLanguage, COUNTRIES, LANGUAGES, CountryCode, LangCode } from './language-selector';
import { NAV, ACCIONES, PIE } from './portada/textos';
import { useT, countryName } from './i18n';
import { ThemeToggle } from './theme';
import { InstallAppButton } from './pwa';
import { IconClose, IconMenu } from './icons';
import { useDelNavegador } from '../lib/hooks';

// Estilos compartidos por las pantallas públicas (inicio, ingresar, registro)
export const ui = {
  card: 'bg-white border border-slate-200 shadow-sm dark:bg-slate-900/80 dark:border-slate-800 dark:shadow-none',
  input:
    'w-full rounded-xl border border-slate-300 bg-white px-3.5 py-2.5 text-sm text-blue-900 placeholder:text-slate-400 focus:outline-none focus:ring-2 focus:ring-blue-500 dark:border-slate-700 dark:bg-slate-950 dark:text-white dark:placeholder:text-slate-500',
  label: 'block text-xs font-semibold text-slate-600 dark:text-slate-400 mb-1',
  muted: 'text-slate-500 dark:text-slate-400',
  // Botones: alto mínimo cómodo para el dedo en celular (44 px) y más compacto en pantalla grande
  btnPrimary:
    'inline-flex min-h-11 items-center justify-center gap-2 rounded-xl bg-blue-600 px-5 py-2.5 text-sm font-bold text-white hover:bg-blue-500 disabled:opacity-50 transition cursor-pointer sm:min-h-10',
  btnGhost:
    'inline-flex min-h-11 items-center justify-center gap-2 rounded-xl border border-slate-300 bg-white px-5 py-2.5 text-sm font-semibold text-slate-700 hover:border-slate-400 disabled:opacity-50 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-200 dark:hover:border-slate-500 transition cursor-pointer sm:min-h-10',
  btnDanger:
    'inline-flex min-h-11 items-center justify-center gap-2 rounded-xl bg-red-600 px-5 py-2.5 text-sm font-bold text-white hover:bg-red-500 disabled:opacity-50 transition cursor-pointer sm:min-h-10',
  btnOk:
    'inline-flex min-h-11 items-center justify-center gap-2 rounded-xl bg-emerald-600 px-5 py-2.5 text-sm font-bold text-white hover:bg-emerald-500 disabled:opacity-50 transition cursor-pointer sm:min-h-10',
  // Títulos
  title: 'text-xl font-extrabold sm:text-2xl',
  subtitle: 'text-sm text-slate-500 dark:text-slate-400',
};

const selectCls =
  'h-9 rounded-lg border border-slate-300 bg-white px-2 text-xs font-semibold text-slate-700 cursor-pointer focus:outline-none focus:ring-2 focus:ring-blue-500 dark:border-slate-700 dark:bg-slate-900 dark:text-slate-200';

/** Idioma principal de un país (por su locale). Si no lo tenemos, inglés. */
export function langForCountry(code: CountryCode): LangCode {
  const loc = COUNTRIES.find((c) => c.code === code)?.locale ?? 'en';
  const base = loc.split('-')[0] as LangCode;
  return LANGUAGES.some((l) => l.code === base) ? base : 'en';
}

/** Al elegir país también cambia el idioma; el selector de idioma queda para quien prefiera otro. */
export function useCountryChange() {
  const { setCountryByCode, setLanguage } = useLanguage();
  return (code: CountryCode) => {
    setCountryByCode(code);
    setLanguage(langForCountry(code));
  };
}

export function RegionSelectors({ stacked = false }: { stacked?: boolean }) {
  const { lang, setLanguage, country } = useLanguage();
  const { t } = useT();
  const changeCountry = useCountryChange();
  const sorted = [...COUNTRIES]
    .map((c) => ({ ...c, label: countryName(lang, c.code, c.name) }))
    .sort((a, b) => a.label.localeCompare(b.label, lang));
  return (
    <div className={stacked ? 'grid grid-cols-2 gap-2' : 'flex items-center gap-2'}>
      <select
        aria-label={t('common.country')}
        value={country.code}
        onChange={(e) => changeCountry(e.target.value as CountryCode)}
        className={`${selectCls} ${stacked ? 'h-11 w-full' : 'max-w-[11rem]'}`}
      >
        {sorted.map((c) => (
          <option key={c.code} value={c.code}>
            {c.flag} {c.label}
          </option>
        ))}
      </select>
      <select
        aria-label={t('common.language')}
        value={lang}
        onChange={(e) => setLanguage(e.target.value as LangCode)}
        className={`${selectCls} ${stacked ? 'h-11 w-full' : 'hidden sm:block'}`}
      >
        {LANGUAGES.map((l) => (
          <option key={l.code} value={l.code}>
            {l.flag} {l.name}
          </option>
        ))}
      </select>
    </div>
  );
}

export function Logo() {
  return (
    <Link href="/" className="flex items-center gap-2 text-xl font-extrabold tracking-tight text-blue-900 dark:text-white">
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src="/veltrix-v.png" alt="" width={36} height={36} className="h-9 w-9 object-contain" />
      <span>Veltrix <span className="text-blue-600 dark:text-blue-500">System</span></span>
    </Link>
  );
}

/** Marca de Veltrix para las pantallas internas (menú, consolas): logo y nombre, en tamaño ajustable */
export function BrandMark({ size = 28, className = '' }: { size?: number; className?: string }) {
  return (
    <span className={`inline-flex items-center gap-2 font-extrabold tracking-tight text-blue-900 dark:text-white ${className}`}>
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src="/veltrix-v.png" alt="" width={size} height={size} style={{ width: size, height: size }} className="object-contain" />
      <span>Veltrix <span className="text-blue-600 dark:text-blue-500">System</span></span>
    </span>
  );
}

/** Cabecera de la web pública: marca, secciones de la portada, tema, Iniciar sesión y Probar gratis (solo español). */
export function SiteHeader({ showAuthButtons = true }: { showAuthButtons?: boolean }) {
  const [open, setOpen] = useState(false);
  const link = 'rounded-lg px-2.5 py-2 text-sm font-semibold text-slate-600 hover:text-blue-700 dark:text-slate-300 dark:hover:text-blue-400 transition';
  return (
    <header className="safe-top sticky top-0 z-30 border-b border-slate-200 bg-white dark:border-slate-800/80 dark:bg-slate-950">
      <div className="mx-auto flex max-w-7xl 2xl:max-w-[1440px] items-center justify-between gap-3 px-4 py-3">
        <Logo />

        {/* Secciones de la portada: a la vista en pantalla ancha; en las demás, dentro del menú */}
        <nav aria-label="Secciones" className="hidden items-center gap-1 xl:flex">
          {NAV.map((n) => <Link key={n.id} href={`/#${n.id}`} className={link}>{n.label}</Link>)}
        </nav>

        <div className="flex items-center gap-2">
          <ThemeToggle />
          {showAuthButtons && (
            <div className="hidden items-center gap-2 desk:flex">
              <Link href="/ingresar" className={`${ui.btnGhost} !py-2`}>{ACCIONES.iniciarSesion}</Link>
              <Link href="/registro" className={`${ui.btnPrimary} !py-2`}>{ACCIONES.probar}</Link>
            </div>
          )}
          <button
            type="button"
            onClick={() => setOpen((v) => !v)}
            aria-label={ACCIONES.menu}
            aria-expanded={open}
            className="grid h-10 w-10 cursor-pointer place-items-center rounded-lg border border-slate-300 text-lg xl:hidden dark:border-slate-700"
          >
            {open ? <IconClose /> : <IconMenu />}
          </button>
        </div>
      </div>

      {open && (
        <div className="border-t border-slate-200 px-4 pb-4 pt-2 xl:hidden dark:border-slate-800">
          <div className="mx-auto flex max-w-md flex-col gap-1">
            {NAV.map((n) => <Link key={n.id} href={`/#${n.id}`} onClick={() => setOpen(false)} className={`${link} py-2.5`}>{n.label}</Link>)}
            {showAuthButtons && (
              <div className="mt-2 grid grid-cols-2 gap-2 desk:hidden">
                <Link href="/ingresar" onClick={() => setOpen(false)} className={ui.btnGhost}>{ACCIONES.iniciarSesion}</Link>
                <Link href="/registro" onClick={() => setOpen(false)} className={ui.btnPrimary}>{ACCIONES.probar}</Link>
              </div>
            )}
          </div>
        </div>
      )}
    </header>
  );
}

/** Pie de la web pública: marca, legales, contacto e instalar la app (solo aparece si el navegador lo permite). */
export function SiteFooter() {
  // El año se calcula en el navegador: con cacheComponents no se puede leer la fecha al prerenderizar
  const year = useDelNavegador(() => new Date().getFullYear(), 2026);
  return (
    <footer className="mt-auto border-t border-slate-200 px-4 pt-8 pb-[calc(1.5rem+env(safe-area-inset-bottom))] text-center text-xs text-slate-500 dark:border-slate-800 dark:text-slate-400">
      <p className="font-bold text-blue-900 dark:text-white">Veltrix System <span className="font-normal text-slate-500 dark:text-slate-400">— {PIE.marca}</span></p>
      <nav aria-label="Legales" className="mt-3 flex flex-wrap justify-center gap-x-4 gap-y-1 font-semibold">
        {PIE.legales.map((l) => <Link key={l.href} href={l.href} className="hover:underline">{l.label}</Link>)}
        <a href={`mailto:${PIE.contacto}`} className="hover:underline">{PIE.contacto}</a>
      </nav>
      <div className="mt-3 flex justify-center"><InstallAppButton className={`${ui.btnGhost} !min-h-9 !py-1.5 !text-xs`} /></div>
      <p className="mt-3">{PIE.derechos(year)}</p>
    </footer>
  );
}

/** Campo de contraseña con botón de ojito para mostrar u ocultar lo que se escribe */
export function PasswordInput({
  value, onChange, autoComplete = 'current-password', placeholder, required = false, className = '',
}: {
  value: string;
  onChange: (v: string) => void;
  autoComplete?: string;
  placeholder?: string;
  required?: boolean;
  className?: string;
}) {
  const { t } = useT();
  const [show, setShow] = useState(false);
  const label = show ? t('common.hidePassword') : t('common.showPassword');
  return (
    <div className="relative">
      <input
        type={show ? 'text' : 'password'}
        value={value}
        onChange={(e) => onChange(e.target.value)}
        autoComplete={autoComplete}
        placeholder={placeholder}
        required={required}
        autoCapitalize="none"
        autoCorrect="off"
        spellCheck={false}
        className={`${ui.input} pe-12 ${className}`}
      />
      <button
        type="button"
        onClick={() => setShow((v) => !v)}
        aria-label={label}
        title={label}
        aria-pressed={show}
        className="absolute inset-y-0 end-0 grid w-12 cursor-pointer place-items-center text-slate-500 hover:text-slate-800 dark:text-slate-400 dark:hover:text-white"
      >
        {show ? (
          <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden>
            <path d="M3 3l18 18" />
            <path d="M10.6 10.6a2 2 0 0 0 2.8 2.8" />
            <path d="M9.9 5.1A10.4 10.4 0 0 1 12 5c6.5 0 10 7 10 7a17.6 17.6 0 0 1-3.2 4.2M6.6 6.6C3.9 8.4 2 12 2 12s3.5 7 10 7a9.7 9.7 0 0 0 5.4-1.6" />
          </svg>
        ) : (
          <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden>
            <path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z" />
            <circle cx="12" cy="12" r="3" />
          </svg>
        )}
      </button>
    </div>
  );
}
