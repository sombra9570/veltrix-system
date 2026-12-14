'use client';
// Enlace de una pantalla para la TV del local (pedidos listos en restaurante, tablero del taller):
// se muestra seleccionado, con botón para copiarlo y otro para abrirlo. Igual en todos los rubros.
import { useState } from 'react';
import { copyText, publicUrl } from '../../../copy';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import { IconCheck, EN_LINEA } from '../../../icons';
import { Sheet } from './sheet';

export function ScreenLinkSheet({ path, onClose }: { path: string; onClose: () => void }) {
  const { t } = useT();
  const [copied, setCopied] = useState<'ok' | 'no' | null>(null);
  const url = publicUrl(path);
  return (
    <Sheet onClose={onClose} label={t('pos.close')}>
      <div className="space-y-3">
        <h2 className="text-lg font-extrabold">📺 {t('scr.button')}</h2>
        <p className={`text-sm ${ui.muted}`}>{t('scr.hintTv')}</p>
        {/* Al tocarlo queda todo seleccionado, por si el navegador no deja copiar con el botón */}
        <input readOnly value={url} onFocus={(e) => e.currentTarget.select()} aria-label={t('scr.button')}
          className="w-full rounded-xl border border-slate-200 bg-transparent p-3 font-mono text-sm dark:border-slate-800" />
        <div className="grid grid-cols-2 gap-2">
          <button type="button" onClick={async () => { setCopied(await copyText(url) ? 'ok' : 'no'); setTimeout(() => setCopied(null), 3000); }}
            className={copied === 'ok' ? `${ui.btnPrimary} !bg-emerald-600` : ui.btnGhost}>{copied === 'ok' ? <><IconCheck className={EN_LINEA} /> {t('sh.copied')}</> : t('sh.copy')}</button>
          <a href={path} target="_blank" rel="noreferrer" className={`${ui.btnPrimary} text-center`}>{t('scr.open')}</a>
        </div>
        {copied === 'no' && <p className="text-sm font-semibold text-amber-700 dark:text-amber-300">{t('sh.copyManual')}</p>}
      </div>
    </Sheet>
  );
}
