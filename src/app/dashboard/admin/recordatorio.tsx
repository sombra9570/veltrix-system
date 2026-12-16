'use client';
import { useState } from 'react';
import { rpc } from '../../../lib/supabase';
import { pushNotify } from '../../push-client';
import { IconClose } from '../../icons';
import type { ReminderDraft } from './clientes-panel';

// Recordatorio interno: llega al dueño en la campana de Veltrix y como notificación push si la activó.
// Queda en el historial de la cuenta y en la bandeja de cobros como último recordatorio.
export function RecordatorioModal({ draft, onDraft, onSent }: {
  draft: ReminderDraft; onDraft: (d: ReminderDraft | null) => void; onSent: () => void;
}) {
  const [sending, setSending] = useState(false);
  const [msg, setMsg] = useState('');

  const send = async () => {
    setSending(true);
    setMsg('');
    try {
      const r = await rpc<{ sent: number; ids: string[] }>('admin_send_reminder', { p_org: draft.org_id, p_title: draft.title, p_body: draft.body });
      (r?.ids ?? []).forEach((id) => pushNotify(id, 'notice'));
      onDraft(null);
      onSent();
    } catch (e) {
      const m = e instanceof Error ? e.message : '';
      setMsg(m.includes('REMINDER_NO_OWNER') ? '⚠️ La cuenta no tiene dueño activo.'
        : m.includes('REMINDER_TEXT_REQUIRED') ? '⚠️ Escriba el título y el mensaje.'
        : m.includes('PERM_DENIED') ? '⚠️ No tienes permiso para esto.'
        : '⚠️ No se pudo enviar el recordatorio. Intente nuevamente.');
    } finally {
      setSending(false);
    }
  };

  return (
    <div className="fixed inset-x-0 top-0 z-50 h-dvh">
      <div className="absolute inset-0 bg-black/60" onClick={() => onDraft(null)} />
      <div className="absolute inset-x-0 bottom-0 mx-auto max-h-[90dvh] max-w-xl space-y-3 overflow-y-auto rounded-t-3xl bg-white dark:bg-slate-900 p-5 pb-[calc(1.25rem+env(safe-area-inset-bottom))] text-slate-900 dark:text-white sm:bottom-auto sm:top-1/2 sm:-translate-y-1/2 sm:rounded-3xl">
        <div className="flex items-center justify-between">
          <h2 className="font-bold">🔔 Recordatorio a {draft.name}</h2>
          <button type="button" onClick={() => onDraft(null)} className="h-9 w-9 rounded-lg border border-slate-300 dark:border-slate-700 cursor-pointer"><IconClose /></button>
        </div>
        <p className="text-xs text-slate-400">Le llega al dueño de la cuenta en la campana de Veltrix, y como notificación si la activó en su equipo.</p>
        <input value={draft.title} maxLength={150} onChange={(e) => onDraft({ ...draft, title: e.target.value })} aria-label="Título" className="w-full rounded-xl border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-3 py-2.5 text-sm" />
        <textarea rows={7} value={draft.body} maxLength={2000} onChange={(e) => onDraft({ ...draft, body: e.target.value })} aria-label="Mensaje" className="w-full rounded-xl border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-3 py-2.5 text-sm" />
        {msg && <p className="text-sm font-semibold text-amber-300">{msg}</p>}
        <button type="button" disabled={sending} onClick={send} className="w-full rounded-xl bg-blue-600 py-3 font-bold text-white cursor-pointer disabled:opacity-50">
          {sending ? 'Enviando…' : 'Enviar recordatorio'}
        </button>
      </div>
    </div>
  );
}
