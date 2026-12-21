'use client';
// Belleza: ficha del cliente. Preferencias y alergias (permiso "Notas del cliente"), fórmulas de color por visita
// ("Fórmulas"), fotos de antes y después ("Fotos"), historial de citas, paquetes con sus sesiones y su venta ("Vender
// paquetes"), venta de tarjetas de regalo ("Vender tarjetas de regalo") y el consentimiento con la ficha de salud
// firmado en el equipo ("Firmar el consentimiento"). Cada parte aparece solo con su permiso (la base lo vuelve a revisar).
import { useCallback, useEffect, useState, type ReactNode } from 'react';
import { rpc } from '../../../../lib/supabase';
import { useT } from '../../../i18n';
import type { DictKey } from '../../../i18n/es';
import { ui } from '../../../site-header';
import { Card } from '../../_nucleo/interfaz/shell';
import { Loading } from '../../_nucleo/interfaz/fit';
import { parseAmount, whatsappLink } from '../../_nucleo/datos/format';
import { PhotoPicker } from '../../_nucleo/interfaz/photo-picker';
import { SignaturePad } from '../../_nucleo/interfaz/firma';
import { escHtml, openPrintWindow, writePrintWindow } from '../../_nucleo/interfaz/imprimir';
import { customerFileUrl, uploadCustomerFile } from '../../_nucleo/clientes/archivos';
import { CobroEnCaja } from '../../_nucleo/ventas/cobro-en-caja';
import { HEALTH_QUESTIONS, slError, statusTone, type ClientFile, type Consent, type ScreenProps, type Setup } from './tipos';

const Section = ({ title, children }: { title: string; children: ReactNode }) => (
  <Card className="space-y-2"><h3 className="font-bold">{title}</h3>{children}</Card>
);

export function Ficha({ customerId, branch, setup, onClose, onChanged, flash, fmt, soloLectura }: ScreenProps & {
  customerId: string; setup: Setup; onClose: () => void;
}) {
  const { t } = useT();
  const p = branch.perms;
  const edit = !soloLectura;
  const [c, setC] = useState<ClientFile | null>(null);
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);
  const [notes, setNotes] = useState<{ preferences: string; allergies: string } | null>(null);
  const [formula, setFormula] = useState<{ formula: string; note: string } | null>(null);
  const [photo, setPhoto] = useState<{ kind: 'before' | 'after'; file: File | null } | null>(null);
  const [sellPack, setSellPack] = useState('');
  const [giftForm, setGiftForm] = useState<{ amount: string; to: string } | null>(null);
  const [lastGift, setLastGift] = useState<{ code: string; order_id: string; amount: number } | null>(null);
  const [signing, setSigning] = useState(false);

  const load = useCallback(() => {
    rpc<ClientFile>('sl_client', { p_branch: branch.id, p_customer: customerId })
      .then((x) => { setC(x); setErr(''); })
      .catch((e) => setErr(slError((e as Error).message, t)));
  }, [branch.id, customerId, t]);
  useEffect(() => { load(); }, [load]);

  const run = async (fn: () => Promise<unknown>, ok: string, after?: () => void) => {
    setBusy(true);
    try { await fn(); flash(true, ok); after?.(); load(); onChanged(); }
    catch (e) { flash(false, slError((e as Error).message, t)); }
    finally { setBusy(false); }
  };

  const addPhoto = async () => {
    if (!c || !photo?.file) return;
    setBusy(true);
    try {
      const path = await uploadCustomerFile(c.org_id, c.customer.id, photo.file, `salon-${photo.kind}`);
      await rpc('sl_photo_add', { p_branch: branch.id, p_customer: c.customer.id, p_appointment: null, p_kind: photo.kind, p_path: path });
      flash(true, t('sl.photoSaved')); setPhoto(null); load();
    } catch (e) { flash(false, slError((e as Error).message, t)); }
    finally { setBusy(false); }
  };
  const viewPhoto = async (path: string) => {
    const url = await customerFileUrl(path);
    if (url) window.open(url, '_blank', 'noopener'); else flash(false, t('err.generic'));
  };
  const printConsent = async () => {
    const w = openPrintWindow(800, 900);
    if (!w) return;
    try {
      const k = await rpc<Consent | null>('sl_consent_get', { p_branch: branch.id, p_customer: customerId });
      if (!k) { w.close(); return flash(false, t('sl.e.consent')); }
      const answers = HEALTH_QUESTIONS.filter((q) => q in k.health)
        .map((q) => `<li>${escHtml(t(`sl.health.${q}` as DictKey))}: <b>${escHtml(k.health[q] ? t('sl.yes') : t('sl.no'))}</b></li>`).join('');
      writePrintWindow(w, {
        title: t('sl.consent'),
        css: 'body{font-family:system-ui,sans-serif;padding:32px;max-width:720px;margin:auto} p.t{white-space:pre-line} img{height:120px;border-bottom:1px solid #000}',
        body: `<h2>${escHtml(k.company)}</h2><h3>${escHtml(t('sl.consent'))}</h3><p class="t">${escHtml(k.text)}</p>
          ${answers ? `<h4>${escHtml(t('sl.healthTitle'))}</h4><ul>${answers}</ul>` : ''}${k.health_note ? `<p>${escHtml(k.health_note)}</p>` : ''}
          <p>${escHtml(k.customer)}${k.doc ? ` · ${escHtml(k.doc)}` : ''}</p>
          <img src="${escHtml(k.signature)}" alt=""><p>${escHtml(k.signer)} · ${escHtml(new Date(k.signed_at).toLocaleString())}</p>`,
      });
    } catch (e) { w.close(); flash(false, slError((e as Error).message, t)); }
  };

  if (err) return <Card className="space-y-2"><p className="text-sm text-red-600 dark:text-red-400">{err}</p><button type="button" onClick={onClose} className={ui.btnGhost}>{t('common.back')}</button></Card>;
  if (!c) return <Loading />;
  const q = c.perms;

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-start justify-between gap-2">
        <div className="min-w-0">
          <button type="button" onClick={onClose} className={`${ui.btnGhost} mb-2 !py-1 text-sm`}>{t('common.back')}</button>
          <h2 className="text-lg font-extrabold">{c.customer.name}</h2>
          <p className={`text-sm ${ui.muted}`}>{[c.customer.phone, c.customer.doc].filter(Boolean).join(' · ')}</p>
        </div>
        {c.customer.phone && <a href={whatsappLink(c.customer.phone)} target="_blank" rel="noreferrer" className={`${ui.btnGhost} !py-1.5 text-sm`}>💬 {t('sl.whatsapp')}</a>}
      </div>

      {q['salon.client_notes'] && (
        <Section title={`📝 ${t('sl.notes')}`}>
          {notes ? (
            <div className="space-y-2">
              <div><label className={ui.label}>{t('sl.preferences')}</label><textarea rows={2} maxLength={1000} value={notes.preferences} onChange={(e) => setNotes({ ...notes, preferences: e.target.value })} className={ui.input} /></div>
              <div><label className={ui.label}>{t('sl.allergies')}</label><textarea rows={2} maxLength={1000} value={notes.allergies} onChange={(e) => setNotes({ ...notes, allergies: e.target.value })} className={ui.input} /></div>
              <div className="flex gap-2">
                <button type="button" disabled={busy} onClick={() => void run(() => rpc('sl_note_save', { p_branch: branch.id, p_customer: c.customer.id, p_preferences: notes.preferences.trim() || null, p_allergies: notes.allergies.trim() || null }), t('sl.saved'), () => setNotes(null))} className={`${ui.btnPrimary} flex-1`}>{t('prod.save')}</button>
                <button type="button" onClick={() => setNotes(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
              </div>
            </div>
          ) : (
            <>
              <p className="text-sm"><b>{t('sl.preferences')}:</b> {c.notes?.preferences || '—'}</p>
              <p className={`text-sm ${c.notes?.allergies ? 'text-amber-700 dark:text-amber-300' : ''}`}><b>{t('sl.allergies')}:</b> {c.notes?.allergies || '—'}</p>
              {edit && <button type="button" onClick={() => setNotes({ preferences: c.notes?.preferences ?? '', allergies: c.notes?.allergies ?? '' })} className={`${ui.btnGhost} !py-1 text-sm`}>{t('prod.edit')}</button>}
            </>
          )}
        </Section>
      )}

      {q['salon.consent'] && (
        <Section title={`✍️ ${t('sl.consent')}`}>
          <p className="text-sm">{c.consent ? t('sl.consentSignedOn', { date: new Date(c.consent.signed_at).toLocaleDateString(), name: c.consent.signer }) : t('sl.consentNone')}
            {c.consent?.health_flag ? ` · ⚠️ ${t('sl.healthFlag')}` : ''}</p>
          {signing && setup.settings.consent_text ? (
            <ConsentForm branchId={branch.id} customerId={c.customer.id} text={setup.settings.consent_text} defaultName={c.customer.name} flash={flash}
              onCancel={() => setSigning(false)} onDone={() => { setSigning(false); load(); onChanged(); }} />
          ) : (
            <div className="flex flex-wrap gap-2">
              {edit && setup.settings.consent_text && <button type="button" onClick={() => setSigning(true)} className={`${ui.btnPrimary} !py-1.5 text-sm`}>{t('sl.consentSign')}</button>}
              {!setup.settings.consent_text && <p className={`text-sm ${ui.muted}`}>{t('sl.consentNoText')}</p>}
              {c.consent && <button type="button" onClick={() => void printConsent()} className={`${ui.btnGhost} !py-1.5 text-sm`}>🖨️ {t('sl.print')}</button>}
            </div>
          )}
        </Section>
      )}

      {c.formulas && (
        <Section title={`🎨 ${t('sl.formulas')}`}>
          {c.formulas.length === 0 && <p className={`text-sm ${ui.muted}`}>{t('sl.noFormulas')}</p>}
          {c.formulas.map((f) => (
            <div key={f.id} className="flex items-start justify-between gap-2 text-sm">
              <span className="min-w-0"><span className="block whitespace-pre-line font-mono">{f.formula}</span>
                <span className={`block text-xs ${ui.muted}`}>{[new Date(f.created_at).toLocaleDateString(), f.staff, f.note].filter(Boolean).join(' · ')}</span></span>
              {edit && f.removable && <button type="button" disabled={busy} onClick={() => void run(() => rpc('sl_formula_remove', { p_id: f.id }), t('sl.removed'))} className={`${ui.btnGhost} !py-1 text-xs`}>{t('pos.removeItem')}</button>}
            </div>
          ))}
          {edit && (formula ? (
            <div className="space-y-2">
              <textarea rows={3} maxLength={1000} value={formula.formula} placeholder={t('sl.formulaHint')} aria-label={t('sl.formula')} onChange={(e) => setFormula({ ...formula, formula: e.target.value })} className={ui.input} />
              <input value={formula.note} maxLength={300} placeholder={t('sl.note')} aria-label={t('sl.note')} onChange={(e) => setFormula({ ...formula, note: e.target.value })} className={ui.input} />
              <div className="flex gap-2">
                <button type="button" disabled={busy || formula.formula.trim().length < 2} onClick={() => void run(() => rpc('sl_formula_add', { p_branch: branch.id, p_customer: c.customer.id, p_appointment: null, p_formula: formula.formula.trim(), p_note: formula.note.trim() || null }), t('sl.saved'), () => setFormula(null))} className={`${ui.btnPrimary} flex-1`}>{t('prod.save')}</button>
                <button type="button" onClick={() => setFormula(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
              </div>
            </div>
          ) : <button type="button" onClick={() => setFormula({ formula: '', note: '' })} className={`${ui.btnGhost} !py-1 text-sm`}>➕ {t('sl.formulaAdd')}</button>)}
        </Section>
      )}

      {c.photos && (
        <Section title={`📷 ${t('sl.photos')}`}>
          {c.photos.length === 0 && <p className={`text-sm ${ui.muted}`}>{t('sl.noPhotos')}</p>}
          {c.photos.map((ph) => (
            <div key={ph.id} className="flex items-center justify-between gap-2 text-sm">
              <span>{t(ph.kind === 'before' ? 'sl.before' : 'sl.after')} · {new Date(ph.created_at).toLocaleDateString()}</span>
              <span className="flex gap-2">
                <button type="button" onClick={() => void viewPhoto(ph.path)} className={`${ui.btnGhost} !py-1 text-xs`}>{t('sl.view')}</button>
                {edit && <button type="button" disabled={busy} onClick={() => void run(() => rpc('sl_photo_remove', { p_id: ph.id }), t('sl.removed'))} className={`${ui.btnGhost} !py-1 text-xs`}>{t('pos.removeItem')}</button>}
              </span>
            </div>
          ))}
          {edit && (photo ? (
            <div className="space-y-2">
              <select value={photo.kind} aria-label={t('sl.photos')} onChange={(e) => setPhoto({ ...photo, kind: e.target.value as 'before' | 'after' })} className={ui.input}>
                <option value="before">{t('sl.before')}</option><option value="after">{t('sl.after')}</option>
              </select>
              <PhotoPicker value={photo.file} onChange={(file) => setPhoto({ ...photo, file })} />
              <div className="flex gap-2">
                <button type="button" disabled={busy || !photo.file} onClick={() => void addPhoto()} className={`${ui.btnPrimary} flex-1`}>{busy ? t('common.wait') : t('prod.save')}</button>
                <button type="button" onClick={() => setPhoto(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
              </div>
            </div>
          ) : <button type="button" onClick={() => setPhoto({ kind: 'before', file: null })} className={`${ui.btnGhost} !py-1 text-sm`}>➕ {t('sl.photoAdd')}</button>)}
        </Section>
      )}

      {(c.packages.length > 0 || q['salon.packages']) && (
        <Section title={`🎟️ ${t('sl.packages')}`}>
          {c.packages.length === 0 && <p className={`text-sm ${ui.muted}`}>{t('sl.noPackages')}</p>}
          {c.packages.map((k) => (
            <div key={k.id} className="space-y-2 text-sm">
              <p><b>{k.name}</b> · {k.service} · {t('sl.sessionsOf', { n: k.sessions_left, total: k.sessions_total })} · {t('sl.until', { date: k.expires_on })}
                {Number(k.balance) > 0.004 ? ` · ${t('sl.balanceDue', { amount: fmt(k.balance) })}` : ''}</p>
              {edit && q['salon.packages'] && Number(k.balance) > 0.004 && (
                <CobroEnCaja errorText={slError} max={Number(k.balance)} suggested={Number(k.balance)} disabled={busy} fmt={fmt} flash={flash} onDone={() => { load(); onChanged(); }}
                  onPay={(method, amount, uuid) => rpc('sl_pay', { p_order: k.order_id, p_method: method, p_amount: amount, p_uuid: uuid })} />
              )}
            </div>
          ))}
          {edit && q['salon.packages'] && setup.packages.length > 0 && (
            <div className="flex gap-2">
              <select value={sellPack} aria-label={t('sl.sellPackage')} onChange={(e) => setSellPack(e.target.value)} className={`${ui.input} min-w-0 flex-1`}>
                <option value="">{t('sl.sellPackage')}</option>
                {setup.packages.map((k) => <option key={k.id} value={k.id}>{k.name} · {fmt(k.price)}</option>)}
              </select>
              <button type="button" disabled={busy || !sellPack} onClick={() => void run(() => rpc('sl_package_sell', { p_package: sellPack, p_customer: c.customer.id, p_name: null, p_phone: null }), t('sl.packageSold'), () => setSellPack(''))} className={ui.btnPrimary}>{t('sl.sell')}</button>
            </div>
          )}
        </Section>
      )}

      {q['salon.gift_cards'] && edit && (
        <Section title={`🎁 ${t('sl.giftCards')}`}>
          {lastGift && (
            <div className="space-y-2 rounded-xl border border-emerald-500/40 p-3 text-sm">
              <p>{t('sl.giftSold', { code: lastGift.code })}</p>
              <CobroEnCaja errorText={slError} max={lastGift.amount} suggested={lastGift.amount} disabled={busy} fmt={fmt} flash={flash} onDone={() => setLastGift(null)}
                onPay={(method, amount, uuid) => rpc('sl_pay', { p_order: lastGift.order_id, p_method: method, p_amount: amount, p_uuid: uuid })} />
            </div>
          )}
          {giftForm ? (
            <div className="space-y-2">
              <div className="grid grid-cols-2 gap-2">
                <div><label className={ui.label}>{t('sl.amount')}</label><input inputMode="decimal" value={giftForm.amount} onChange={(e) => setGiftForm({ ...giftForm, amount: e.target.value })} className={ui.input} /></div>
                <div><label className={ui.label}>{t('sl.giftTo')}</label><input value={giftForm.to} maxLength={80} onChange={(e) => setGiftForm({ ...giftForm, to: e.target.value })} className={ui.input} /></div>
              </div>
              <div className="flex gap-2">
                <button type="button" disabled={busy} className={`${ui.btnPrimary} flex-1`} onClick={() => {
                  const n = parseAmount(giftForm.amount || '');
                  if (Number.isNaN(n) || n <= 0) return flash(false, t('cash.invalidAmount'));
                  void run(async () => {
                    const r = await rpc<{ code: string; order_id: string }>('sl_gift_card_sell', { p_branch: branch.id, p_amount: n, p_customer: c.customer.id, p_name: null, p_phone: null, p_to_name: giftForm.to.trim() || null });
                    setLastGift({ code: r.code, order_id: r.order_id, amount: n });
                  }, t('sl.giftCreated'), () => setGiftForm(null));
                }}>{t('sl.sell')}</button>
                <button type="button" onClick={() => setGiftForm(null)} className={ui.btnGhost}>{t('prod.cancel')}</button>
              </div>
            </div>
          ) : <button type="button" onClick={() => setGiftForm({ amount: '', to: '' })} className={`${ui.btnGhost} !py-1 text-sm`}>➕ {t('sl.giftSell')}</button>}
        </Section>
      )}

      <Section title={`🕘 ${t('sl.history')}`}>
        {c.history.length === 0 ? <p className={`text-sm ${ui.muted}`}>{t('sl.noHistory')}</p> : c.history.map((h) => (
          <div key={h.id} className="flex items-center justify-between gap-2 text-sm">
            <span className="min-w-0">{new Date(h.starts_at).toLocaleDateString()} · {h.services ?? '—'}</span>
            <span className="flex shrink-0 items-center gap-2">
              {h.total != null && <span>{fmt(h.total)}</span>}
              <span className={`rounded-full px-2 py-0.5 text-xs ${statusTone[h.status]}`}>{t(`sl.st.${h.status}` as DictKey)}</span>
            </span>
          </div>
        ))}
      </Section>
    </div>
  );
}

/** El cliente firma el consentimiento y la ficha de salud en el equipo, con su nombre y su firma dibujada */
function ConsentForm({ branchId, customerId, text, defaultName, flash, onDone, onCancel }: {
  branchId: string; customerId: string; text: string; defaultName: string; flash: (ok: boolean, text: string) => void; onDone: () => void; onCancel: () => void;
}) {
  const { t } = useT();
  const [signer, setSigner] = useState(defaultName);
  const [health, setHealth] = useState<Record<string, boolean>>({});
  const [note, setNote] = useState('');
  const [signature, setSignature] = useState<string | null>(null);
  const [accept, setAccept] = useState(false);
  const [busy, setBusy] = useState(false);
  const save = async () => {
    if (!signature) return flash(false, t('sl.e.signature'));
    setBusy(true);
    try {
      await rpc('sl_consent_sign', { p_branch: branchId, p_customer: customerId, p_signer: signer.trim(), p_health: health, p_health_note: note.trim() || null, p_signature: signature });
      flash(true, t('sl.consentSigned'));
      onDone();
    } catch (e) { flash(false, slError((e as Error).message, t)); }
    finally { setBusy(false); }
  };
  return (
    <div className="space-y-3 rounded-xl border border-slate-200 p-3 dark:border-slate-800">
      <p className="max-h-56 overflow-y-auto whitespace-pre-line rounded-lg bg-slate-50 p-3 text-sm dark:bg-slate-900">{text}</p>
      <div className="space-y-1">
        <p className="text-sm font-bold">{t('sl.healthTitle')}</p>
        {HEALTH_QUESTIONS.map((x) => (
          <label key={x} className="flex items-start gap-2 text-sm">
            <input type="checkbox" className="mt-0.5" checked={!!health[x]} onChange={(e) => setHealth({ ...health, [x]: e.target.checked })} />
            {t(`sl.health.${x}` as DictKey)}
          </label>
        ))}
        <input value={note} maxLength={500} placeholder={t('sl.healthNote')} aria-label={t('sl.healthNote')} onChange={(e) => setNote(e.target.value)} className={ui.input} />
      </div>
      <div><label className={ui.label}>{t('sl.signerName')}</label><input value={signer} maxLength={120} onChange={(e) => setSigner(e.target.value)} className={ui.input} /></div>
      <SignaturePad label={t('sl.signature')} clearLabel={t('sl.signatureClear')} onChange={setSignature} />
      <label className="flex items-start gap-2 text-sm"><input type="checkbox" className="mt-0.5" checked={accept} onChange={(e) => setAccept(e.target.checked)} /> {t('sl.consentAccept')}</label>
      <div className="flex gap-2">
        <button type="button" disabled={busy || !accept || !signature || signer.trim().length < 3} onClick={() => void save()} className={`${ui.btnPrimary} flex-1`}>{busy ? t('common.wait') : t('sl.consentSign')}</button>
        <button type="button" onClick={onCancel} className={ui.btnGhost}>{t('prod.cancel')}</button>
      </div>
    </div>
  );
}
