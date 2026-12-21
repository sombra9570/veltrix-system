'use client';
// Gimnasio: pantalla de ingreso por cédula (permiso "Pantalla de ingreso por cédula"). Va en el equipo de la entrada:
// el cliente registrado escribe su número y pasa solo si tiene un plan activo y pagado. A quien no pasa no se le
// muestra ningún dato, solo el motivo. La pantalla se limpia sola para el siguiente.
import { useEffect, useRef, useState } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { mbError } from './tipos';

type KioskResult = { ok: boolean; again?: boolean; reason?: string; first_name?: string; plan?: string; ends_on?: string; sessions_left?: number | null };

export function Ingreso({ branchId, soloLectura }: { branchId: string; soloLectura: boolean }) {
  const { t } = useT();
  const [doc, setDoc] = useState('');
  const [busy, setBusy] = useState(false);
  const [res, setRes] = useState<KioskResult | null>(null);
  const [err, setErr] = useState('');
  const input = useRef<HTMLInputElement>(null);

  // Después de cada resultado, la pantalla vuelve a quedar lista para el siguiente cliente
  useEffect(() => {
    if (!res && !err) return;
    const id = window.setTimeout(() => { setRes(null); setErr(''); setDoc(''); input.current?.focus(); }, 6000);
    return () => window.clearTimeout(id);
  }, [res, err]);

  const submit = async () => {
    if (!doc.trim() || busy) return;
    setBusy(true); setRes(null); setErr('');
    try { setRes(await rpc<KioskResult>('mb_kiosk', { p_branch: branchId, p_doc: doc })); }
    catch (e) { setErr(mbError((e as Error).message, t)); }
    finally { setBusy(false); setDoc(''); input.current?.focus(); }
  };

  return (
    <Card className="mx-auto max-w-xl space-y-5 text-center">
      <div>
        <p className="text-4xl">🪪</p>
        <h2 className="text-xl font-extrabold">{t('mb.kiosk.title')}</h2>
        <p className={`text-sm ${ui.muted}`}>{t('mb.kiosk.hint')}</p>
        <p className={`text-xs ${ui.muted}`}>{t('mb.kiosk.cardHint')}</p>
      </div>
      <form onSubmit={(e) => { e.preventDefault(); void submit(); }} className="space-y-3">
        <input ref={input} autoFocus inputMode="text" autoComplete="off" value={doc} maxLength={24} disabled={soloLectura}
          onChange={(e) => setDoc(e.target.value)} aria-label={t('mb.doc')} placeholder={t('mb.doc')}
          className={`${ui.input} !py-4 text-center text-2xl font-bold tracking-widest`} />
        <button type="submit" disabled={busy || !doc.trim() || soloLectura} className={`${ui.btnPrimary} w-full !py-4 text-lg`}>
          {busy ? t('common.wait') : t('mb.kiosk.enter')}
        </button>
      </form>
      {res?.ok && (
        <div className="rounded-2xl bg-emerald-500/15 p-5 text-emerald-800 dark:text-emerald-200" role="status">
          <p className="text-5xl">✅</p>
          <p className="text-2xl font-extrabold">{t('mb.kiosk.welcome', { name: res.first_name ?? '' })}</p>
          <p className="text-sm">{res.plan} · {t('mb.endsOn', { date: res.ends_on ?? '' })}
            {res.sessions_left != null && <> · {t('mb.sessionsLeft', { n: res.sessions_left })}</>}</p>
          {res.again && <p className="text-xs">{t('mb.kiosk.again')}</p>}
        </div>
      )}
      {(res && !res.ok) || err ? (
        <div className="rounded-2xl bg-red-500/15 p-5 text-red-800 dark:text-red-200" role="alert">
          <p className="text-5xl">⛔</p>
          <p className="text-xl font-extrabold">{t('mb.kiosk.denied')}</p>
          <p className="text-sm">{err || mbError(res?.reason ?? '', t)}</p>
          <p className="text-xs">{t('mb.kiosk.askDesk')}</p>
        </div>
      ) : null}
    </Card>
  );
}
