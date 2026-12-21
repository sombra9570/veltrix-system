'use client';
// Gimnasio y academia: el cliente firma el consentimiento de la empresa (y, en gimnasio, la ficha de salud) en el equipo
// de recepción, con su nombre y su firma dibujada; también la impresión del consentimiento firmado y del carnet con QR.
import { useEffect, useRef, useState, type PointerEvent } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import type { Translate } from '../../_nucleo/datos/errores';
import { mbError, HEALTH_QUESTIONS, type Consent, type Kind } from './tipos';

const esc = (s: string | number | null | undefined) =>
  String(s ?? '').replace(/[&<>"]/g, (ch) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[ch] as string));

/** Firma dibujada con el dedo o el mouse; devuelve la imagen PNG (o null si está vacía) */
function SignaturePad({ onChange, label }: { onChange: (png: string | null) => void; label: string }) {
  const ref = useRef<HTMLCanvasElement>(null);
  const drawing = useRef(false);
  const dirty = useRef(false);
  const { t } = useT();

  useEffect(() => {
    const c = ref.current;
    const g = c?.getContext('2d');
    if (!c || !g) return;
    g.fillStyle = '#ffffff'; g.fillRect(0, 0, c.width, c.height);
    g.strokeStyle = '#0f172a'; g.lineWidth = 2.5; g.lineCap = 'round'; g.lineJoin = 'round';
  }, []);

  const point = (e: PointerEvent<HTMLCanvasElement>) => {
    const c = ref.current as HTMLCanvasElement;
    const r = c.getBoundingClientRect();
    return { x: ((e.clientX - r.left) * c.width) / r.width, y: ((e.clientY - r.top) * c.height) / r.height };
  };
  const down = (e: PointerEvent<HTMLCanvasElement>) => {
    const g = ref.current?.getContext('2d');
    if (!g) return;
    e.currentTarget.setPointerCapture(e.pointerId);
    drawing.current = true;
    const p = point(e);
    g.beginPath(); g.moveTo(p.x, p.y);
  };
  const move = (e: PointerEvent<HTMLCanvasElement>) => {
    const g = ref.current?.getContext('2d');
    if (!g || !drawing.current) return;
    const p = point(e);
    g.lineTo(p.x, p.y); g.stroke();
    dirty.current = true;
  };
  const up = () => {
    if (!drawing.current) return;
    drawing.current = false;
    onChange(dirty.current ? (ref.current as HTMLCanvasElement).toDataURL('image/png') : null);
  };
  const clear = () => {
    const c = ref.current;
    const g = c?.getContext('2d');
    if (!c || !g) return;
    g.fillStyle = '#ffffff'; g.fillRect(0, 0, c.width, c.height);
    dirty.current = false;
    onChange(null);
  };

  return (
    <div className="space-y-1">
      <div className="flex items-center justify-between">
        <span className={ui.label}>{label}</span>
        <button type="button" onClick={clear} className={`text-xs ${ui.muted} hover:underline`}>{t('mb.signatureClear')}</button>
      </div>
      <canvas ref={ref} width={600} height={200} aria-label={label} onPointerDown={down} onPointerMove={move} onPointerUp={up} onPointerLeave={up}
        className="h-40 w-full touch-none rounded-xl border border-slate-300 bg-white dark:border-slate-700" />
    </div>
  );
}

export function ConsentForm({ membershipId, kind, text, defaultName, birthDate, onDone, onCancel, flash }: {
  membershipId: string; kind: Kind; text: string; defaultName: string; birthDate: string | null;
  onDone: () => void; onCancel: () => void; flash: (ok: boolean, text: string) => void;
}) {
  const { t } = useT();
  const [signer, setSigner] = useState(defaultName);
  const [health, setHealth] = useState<Record<string, boolean>>({});
  const [note, setNote] = useState('');
  const [birth, setBirth] = useState(birthDate ?? '');
  const [signature, setSignature] = useState<string | null>(null);
  const [accept, setAccept] = useState(false);
  const [busy, setBusy] = useState(false);

  const save = async () => {
    if (!signature) return flash(false, t('mb.e.signature'));
    setBusy(true);
    try {
      await rpc('mb_consent_sign', {
        p_membership: membershipId, p_signer: signer.trim(), p_health: kind === 'gym' ? health : {}, p_health_note: note.trim() || null,
        p_signature: signature, p_birth: birth || null,
      });
      flash(true, t('mb.consentSigned'));
      onDone();
    } catch (e) { flash(false, mbError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  return (
    <div className="space-y-3 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
      <p className="max-h-56 overflow-y-auto whitespace-pre-line rounded-lg bg-slate-50 p-3 text-sm dark:bg-slate-900">{text}</p>
      {kind === 'gym' && (
        <div className="space-y-1">
          <p className="text-sm font-bold">{t('mb.healthTitle')}</p>
          {HEALTH_QUESTIONS.map((q) => (
            <label key={q} className="flex items-start gap-2 text-sm">
              <input type="checkbox" className="mt-0.5" checked={!!health[q]} onChange={(e) => setHealth({ ...health, [q]: e.target.checked })} />
              {t(`mb.health.${q}` as DictKey)}
            </label>
          ))}
          <input value={note} maxLength={500} placeholder={t('mb.healthNote')} aria-label={t('mb.healthNote')} onChange={(e) => setNote(e.target.value)} className={ui.input} />
        </div>
      )}
      <div className="grid grid-cols-2 gap-2">
        <div className="col-span-2 sm:col-span-1"><label className={ui.label}>{t('mb.signerName')}</label><input value={signer} maxLength={120} onChange={(e) => setSigner(e.target.value)} className={ui.input} /></div>
        <div className="col-span-2 sm:col-span-1"><label className={ui.label}>{t('mb.birthDate')}</label><input type="date" value={birth} onChange={(e) => setBirth(e.target.value)} className={ui.input} /></div>
      </div>
      <SignaturePad label={t('mb.signature')} onChange={setSignature} />
      <label className="flex items-start gap-2 text-sm"><input type="checkbox" className="mt-0.5" checked={accept} onChange={(e) => setAccept(e.target.checked)} /> {t('mb.consentAccept')}</label>
      <div className="flex gap-2">
        <button type="button" disabled={busy || !accept || !signature || signer.trim().length < 3} onClick={() => void save()} className={`${ui.btnPrimary} flex-1`}>
          {busy ? t('common.wait') : t('mb.consentSign')}
        </button>
        <button type="button" onClick={onCancel} className={ui.btnGhost}>{t('prod.cancel')}</button>
      </div>
    </div>
  );
}

/** Imprime el último consentimiento firmado, con sus respuestas de salud y la firma */
export async function printConsent(membershipId: string, t: Translate, flash: (ok: boolean, text: string) => void) {
  try {
    const c = await rpc<Consent | null>('mb_consent_get', { p_membership: membershipId });
    if (!c) return flash(false, t('mb.e.consent'));
    const w = window.open('', '_blank', 'width=800,height=900');
    if (!w) return;
    const answers = HEALTH_QUESTIONS.filter((q) => q in c.health)
      .map((q) => `<li>${esc(t(`mb.health.${q}` as DictKey))}: <b>${c.health[q] ? esc(t('mb.yes')) : esc(t('mb.no'))}</b></li>`).join('');
    w.document.write(`<html><head><title>${esc(t('mb.consent'))}</title></head>
      <body style="font-family:system-ui,sans-serif;padding:32px;max-width:720px;margin:auto">
      <h2>${esc(c.company)}</h2><h3>${esc(t('mb.consent'))}</h3>
      <p style="white-space:pre-line">${esc(c.text)}</p>
      ${answers ? `<h4>${esc(t('mb.healthTitle'))}</h4><ul>${answers}</ul>` : ''}
      ${c.health_note ? `<p>${esc(c.health_note)}</p>` : ''}
      <p>${esc(c.customer)}${c.doc ? ` · ${esc(t('mb.doc'))} ${esc(c.doc)}` : ''}</p>
      <img src="${esc(c.signature)}" alt="" style="height:120px;border-bottom:1px solid #000">
      <p>${esc(c.signer)} · ${esc(new Date(c.signed_at).toLocaleString())}</p>
      </body></html>`);
    w.document.close(); w.print();
  } catch (e) { flash(false, mbError((e as Error).message, t)); }
}

type CardData = { code: string; name: string; doc: string | null; company: string; plan: string; ends_on: string };

/** Emite (o vuelve a emitir) el carnet con su código QR y lo abre para imprimir */
export async function printCard(membershipId: string, renew: boolean, t: Translate, flash: (ok: boolean, text: string) => void) {
  try {
    const c = await rpc<CardData>('mb_card_issue', { p_membership: membershipId, p_new: renew });
    const Q = await import('qrcode');
    const qr = await Q.toDataURL(c.code, { width: 360, margin: 1, errorCorrectionLevel: 'M' });
    const w = window.open('', '_blank', 'width=500,height=400');
    if (!w) return;
    w.document.write(`<html><head><title>${esc(t('mb.card'))}</title></head>
      <body style="font-family:system-ui,sans-serif;margin:0;padding:16px">
      <div style="width:340px;border:1px solid #cbd5e1;border-radius:14px;padding:14px;display:flex;gap:12px;align-items:center">
        <img src="${qr}" alt="" style="width:120px;height:120px">
        <div><div style="font-weight:800">${esc(c.company)}</div><div style="font-size:18px;font-weight:700;margin-top:6px">${esc(c.name)}</div>
        ${c.doc ? `<div style="font-size:12px">${esc(t('mb.doc'))} ${esc(c.doc)}</div>` : ''}
        <div style="font-size:12px;margin-top:6px">${esc(c.code)}</div></div>
      </div></body></html>`);
    w.document.close(); w.print();
  } catch (e) { flash(false, mbError((e as Error).message, t)); }
}
