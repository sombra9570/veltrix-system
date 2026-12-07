import type { Notice } from '../datos/notice';

/** Colores de estado de Veltrix (claro y oscuro). Única definición: todas las pantallas usan estos. */
export const TONE = {
  /** Caja de éxito */
  ok: 'border-emerald-300 bg-emerald-50 text-emerald-700 dark:border-emerald-500/30 dark:bg-emerald-500/10 dark:text-emerald-300',
  /** Caja de error o alerta */
  error: 'border-red-300 bg-red-50 text-red-700 dark:border-red-500/30 dark:bg-red-500/10 dark:text-red-400',
  /** Caja de advertencia (algo que revisar, no un fallo) */
  warn: 'border-amber-300 bg-amber-50 text-amber-800 dark:border-amber-500/30 dark:bg-amber-500/10 dark:text-amber-300',
  /** Solo texto, sin caja */
  okText: 'text-emerald-600 dark:text-emerald-400',
  errorText: 'text-red-600 dark:text-red-400',
} as const;

/**
 * Aviso de una pantalla (el que devuelve useNotice).
 * - box (por defecto): caja de color, para avisos de la pantalla.
 * - text: solo texto de color, para avisos dentro de una tarjeta o formulario.
 */
export function NoticeBox({ msg, variant = 'box', icon = false, warn = false, className = '', onClick }: {
  msg: Notice | null;
  variant?: 'box' | 'text';
  /** Un aviso que no es éxito se muestra como advertencia (ámbar) en vez de error */
  warn?: boolean;
  /** Antepone ✅ o ⚠️ */
  icon?: boolean;
  className?: string;
  onClick?: () => void;
}) {
  if (!msg) return null;
  const tone = variant === 'box'
    ? `rounded-xl border p-3 text-sm font-semibold ${msg.ok ? TONE.ok : warn ? TONE.warn : TONE.error}`
    : `text-sm font-semibold ${msg.ok ? TONE.okText : TONE.errorText}`;
  return (
    <p role={msg.ok ? 'status' : 'alert'} onClick={onClick} className={`${tone} ${className}`.trim()}>
      {icon ? `${msg.ok ? '✅' : '⚠️'} ` : ''}{msg.text}
    </p>
  );
}
