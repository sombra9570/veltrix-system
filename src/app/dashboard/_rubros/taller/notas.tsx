'use client';
// Notas internas de la orden: lo que el equipo de trabajo se anota entre sí (qué se probó, qué falta, qué pidió el cliente).
// No se borran ni se editan (queda quién y cuándo), solo las ve el personal: nunca salen en el enlace del cliente ni en la orden impresa.
// Agregar una nota = permiso workshop.notes (wo_note_add). Sirve a todo rubro con órdenes.
import { useState } from 'react';
import { Card } from '../../_nucleo/interfaz/shell';
import { ui } from '../../../site-header';
import { useT } from '../../../i18n';
import type { Call, Detail, Perms } from './tipos';

export function InternalNotes({ d, perms, busy, call }: { d: Detail; perms: Perms; busy: boolean; call: Call }) {
  const { t, lang } = useT();
  const [text, setText] = useState('');
  if (!perms.notes && d.notes.length === 0) return null;
  const add = async () => {
    if (await call('wo_note_add', { p_wo: d.id, p_body: text }, t('note.added'))) setText('');
  };
  return (
    <Card className="space-y-2">
      <h3 className="font-bold">🔒 {t('note.title')}</h3>
      <p className={`text-xs ${ui.muted}`}>{t('note.hint')}</p>
      {d.notes.length > 0 && (
        <ul className="space-y-1.5">
          {d.notes.map((n) => (
            <li key={n.id} className="rounded-xl bg-amber-50 p-2.5 text-sm dark:bg-amber-500/10">
              <p className="whitespace-pre-wrap break-words">{n.body}</p>
              <p className={`mt-1 text-[11px] ${ui.muted}`}>{n.by ?? '—'} · {new Date(n.at).toLocaleString(lang, { dateStyle: 'short', timeStyle: 'short' })}</p>
            </li>
          ))}
        </ul>
      )}
      {perms.notes && (
        <div className="space-y-2">
          <textarea rows={2} maxLength={1000} value={text} onChange={(e) => setText(e.target.value)} placeholder={t('note.ph')}
            aria-label={t('note.title')} className={ui.input} />
          <button type="button" disabled={busy || !text.trim()} onClick={add} className={`${ui.btnPrimary} w-full`}>{t('note.add')}</button>
        </div>
      )}
    </Card>
  );
}
