'use client';
import { useSyncExternalStore } from 'react';
import { useT } from './i18n';

export type Theme = 'light' | 'dark';

// El tema vive en la clase "dark" de la página: todos los botones de tema ven el mismo, al instante
const watchTheme = (cb: () => void) => {
  const mo = new MutationObserver(cb);
  mo.observe(document.documentElement, { attributes: true, attributeFilter: ['class'] });
  return () => mo.disconnect();
};
const readTheme = (): Theme => (document.documentElement.classList.contains('dark') ? 'dark' : 'light');

export function useTheme() {
  const theme = useSyncExternalStore(watchTheme, readTheme, () => 'light' as Theme);

  const setTheme = (t: Theme) => {
    document.documentElement.classList.toggle('dark', t === 'dark');
    try { localStorage.setItem('veltrix_theme', t); } catch {}
    // La barra del teléfono / navegador toma el mismo color que la app
    document.querySelectorAll('meta[name="theme-color"]').forEach((m) =>
      m.setAttribute('content', t === 'dark' ? '#020617' : '#ffffff'),
    );
  };

  return { theme, setTheme, toggle: () => setTheme(theme === 'dark' ? 'light' : 'dark') };
}

export function ThemeToggle() {
  const { theme, toggle } = useTheme();
  const { t } = useT();
  const label = theme === 'dark' ? t('common.themeToLight') : t('common.themeToDark');
  return (
    <button
      type="button"
      onClick={toggle}
      title={label}
      aria-label={label}
      className="h-9 w-9 grid place-items-center rounded-lg border border-slate-300 bg-white text-base hover:border-slate-400 dark:border-slate-700 dark:bg-slate-900 dark:hover:border-slate-500 transition cursor-pointer"
    >
      {theme === 'dark' ? '☀️' : '🌙'}
    </button>
  );
}
