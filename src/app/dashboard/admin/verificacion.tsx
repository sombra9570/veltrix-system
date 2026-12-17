'use client';
// Verificación en dos pasos del superadmin y del equipo de la plataforma.
// La base exige una sesión verificada (aal2) en cada acción de la plataforma; aquí se vincula la aplicación
// de autenticación (Google Authenticator, Microsoft Authenticator, 1Password…) y se escribe su código al ingresar.
import { useCallback, useRef, useState } from 'react';
import { supabase } from '../../../lib/supabase';
import { useVeltrixAuth } from '../../auth-system';
import { useLoadOnOpen } from '../../../lib/hooks';
import { Spinner } from '../../spinner';

type Factor = { id: string; friendly_name?: string; created_at: string };

const card = 'rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-slate-900/70 p-4';
const input = 'w-full rounded-lg border border-slate-300 dark:border-slate-700 bg-slate-50 dark:bg-slate-950 px-3 py-2 text-center text-lg font-bold tracking-[0.4em] text-blue-900 dark:text-white outline-none focus:border-sky-500';
const btn = 'rounded-lg bg-sky-600 px-4 py-2 text-sm font-bold text-white hover:bg-sky-500 disabled:opacity-50 cursor-pointer';
const ghost = 'rounded-lg border border-slate-300 dark:border-slate-700 px-3 py-2 text-sm font-semibold hover:bg-slate-100 dark:hover:bg-slate-800 disabled:opacity-50 cursor-pointer';
const CODE_ERROR = 'El código no es válido o ya venció. Escribe el código que muestra ahora la aplicación.';
const digits = (v: string) => v.replace(/\D/g, '').slice(0, 6);

/** Código de 6 dígitos de la aplicación de autenticación */
function CodeForm({ busy, onSubmit, label }: { busy: boolean; onSubmit: (code: string) => void; label: string }) {
  const [code, setCode] = useState('');
  return (
    <form className="space-y-3" onSubmit={(e) => { e.preventDefault(); if (code.length === 6) onSubmit(code); }}>
      <input className={input} inputMode="numeric" autoComplete="one-time-code" autoFocus placeholder="000000" aria-label="Código de 6 dígitos"
        value={code} onChange={(e) => setCode(digits(e.target.value))} />
      <button type="submit" disabled={busy || code.length !== 6} className={`${btn} w-full`}>{busy ? 'Verificando…' : label}</button>
    </form>
  );
}

/** Vincula una aplicación de autenticación nueva: código QR o clave para escribir, y el primer código para confirmarla */
function VincularApp({ onDone, onCancel }: { onDone: () => void; onCancel?: () => void }) {
  const [enroll, setEnroll] = useState<{ id: string; qr: string; secret: string } | null>(null);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);

  const started = useRef(false);
  const start = useCallback(async () => {
    if (started.current) return; // una sola vinculación a la vez
    started.current = true;
    setError('');
    // Un intento anterior que no se confirmó se descarta antes de empezar otro
    const { data: list } = await supabase.auth.mfa.listFactors();
    for (const f of list?.all ?? []) if (f.factor_type === 'totp' && f.status === 'unverified') await supabase.auth.mfa.unenroll({ factorId: f.id });
    const n = (list?.totp.length ?? 0) + 1;
    const { data, error: err } = await supabase.auth.mfa.enroll({ factorType: 'totp', friendlyName: `Teléfono ${n}` });
    if (err || !data) { started.current = false; setError('No se pudo preparar la verificación. Vuelve a intentarlo en un momento.'); return; }
    setEnroll({ id: data.id, qr: data.totp.qr_code, secret: data.totp.secret });
  }, []);
  useLoadOnOpen(start);

  const confirm = async (code: string) => {
    if (!enroll) return;
    setBusy(true); setError('');
    const { error: err } = await supabase.auth.mfa.challengeAndVerify({ factorId: enroll.id, code });
    setBusy(false);
    if (err) setError(CODE_ERROR); else onDone();
  };

  return (
    <div className="space-y-3">
      <ol className="list-decimal space-y-1 ps-5 text-sm text-slate-500 dark:text-slate-400">
        <li>Abre en tu teléfono una aplicación de autenticación (Google Authenticator, Microsoft Authenticator u otra).</li>
        <li>Escanea este código QR, o escribe la clave que está debajo.</li>
        <li>Escribe el código de 6 dígitos que muestra la aplicación.</li>
      </ol>
      {enroll ? (
        <>
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src={enroll.qr} alt="Código QR para la aplicación de autenticación" width={180} height={180} className="mx-auto h-44 w-44 rounded-xl bg-white p-2" />
          <p className="break-all text-center font-mono text-xs text-slate-500 select-all">{enroll.secret}</p>
          <CodeForm busy={busy} onSubmit={confirm} label="Confirmar" />
        </>
      ) : !error && <div className="grid place-items-center py-6"><Spinner /></div>}
      {error && <p className="rounded-lg border border-red-500/30 bg-red-500/10 p-2 text-xs font-semibold text-red-400">⚠️ {error}</p>}
      {error && !enroll && <button type="button" className={`${ghost} w-full`} onClick={start}>Reintentar</button>}
      {onCancel && <button type="button" className={`${ghost} w-full`} onClick={onCancel}>Cancelar</button>}
    </div>
  );
}

/** Código al ingresar, con la aplicación ya vinculada */
function EscribirCodigo({ onDone }: { onDone: () => void }) {
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const verify = async (code: string) => {
    setBusy(true); setError('');
    const { data } = await supabase.auth.mfa.listFactors();
    // Con varios teléfonos vinculados, el código sirve con cualquiera de ellos
    let ok = false;
    for (const f of data?.totp ?? []) {
      const { error: err } = await supabase.auth.mfa.challengeAndVerify({ factorId: f.id, code });
      if (!err) { ok = true; break; }
    }
    setBusy(false);
    if (ok) onDone(); else setError(CODE_ERROR);
  };
  return (
    <div className="space-y-3">
      <p className="text-sm text-slate-500 dark:text-slate-400">Abre tu aplicación de autenticación y escribe el código de 6 dígitos de Veltrix.</p>
      <CodeForm busy={busy} onSubmit={verify} label="Ingresar" />
      {error && <p className="rounded-lg border border-red-500/30 bg-red-500/10 p-2 text-xs font-semibold text-red-400">⚠️ {error}</p>}
    </div>
  );
}

/** Puerta de la consola: el superadmin y el equipo entran solo después de la verificación en dos pasos */
export function VerificacionDosPasos({ children }: { children: React.ReactNode }) {
  const { loaded, session, logout, reload } = useVeltrixAuth();
  const [busy, setBusy] = useState(false);
  const mfa = loaded && (session?.role === 'superadmin' || session?.role === 'support') ? session.mfa : undefined;
  if (!mfa) return <>{children}</>;
  const done = async () => { setBusy(true); await reload(); setBusy(false); };
  return (
    <main className="grid min-h-dvh place-items-center bg-slate-50 dark:bg-slate-950 px-4 py-8 text-blue-900 dark:text-white">
      <div className={`w-full max-w-sm space-y-4 ${card}`}>
        <div>
          <p className="text-xs font-semibold uppercase tracking-wider text-purple-400">🔐 Verificación en dos pasos</p>
          <h1 className="mt-1 text-xl font-bold">{mfa === 'enroll' ? 'Vincula tu aplicación de autenticación' : 'Escribe tu código'}</h1>
          {mfa === 'enroll' && <p className="mt-1 text-sm text-slate-500 dark:text-slate-400">La consola de Veltrix pide tu contraseña y un código de tu teléfono. Se vincula una sola vez.</p>}
        </div>
        {busy ? <div className="grid place-items-center py-6"><Spinner /></div>
          : mfa === 'enroll' ? <VincularApp onDone={done} /> : <EscribirCodigo onDone={done} />}
        <button type="button" onClick={logout} className="w-full cursor-pointer text-center text-xs font-semibold text-red-400 hover:underline">Salir</button>
      </div>
    </main>
  );
}

/** Configuración › Seguridad: teléfonos vinculados a la verificación en dos pasos del superadmin */
export function SeguridadPanel() {
  const [factors, setFactors] = useState<Factor[]>([]);
  const [adding, setAdding] = useState(false);
  const [msg, setMsg] = useState('');
  const load = useCallback(async () => {
    const { data } = await supabase.auth.mfa.listFactors();
    setFactors((data?.totp ?? []).map((f) => ({ id: f.id, friendly_name: f.friendly_name, created_at: f.created_at })));
  }, []);
  useLoadOnOpen(load);

  const remove = async (f: Factor) => {
    if (!window.confirm(`¿Quitar ${f.friendly_name ?? 'este teléfono'}? Ya no servirá para ingresar a la consola.`)) return;
    const { error } = await supabase.auth.mfa.unenroll({ factorId: f.id });
    setMsg(error ? 'No se pudo quitar el teléfono.' : `${f.friendly_name ?? 'Teléfono'} quitado.`);
    await load();
  };

  return (
    <div className={`space-y-3 ${card}`}>
      <div>
        <h3 className="text-sm font-bold">🔐 Verificación en dos pasos</h3>
        <p className="text-xs text-slate-400">La consola pide tu contraseña y el código de uno de estos teléfonos. Vincula un segundo teléfono por si pierdes el primero.</p>
      </div>
      <ul className="divide-y divide-slate-200 dark:divide-slate-800">
        {factors.map((f) => (
          <li key={f.id} className="flex flex-wrap items-center justify-between gap-2 py-2 text-sm">
            <span><span className="font-semibold">📱 {f.friendly_name ?? 'Teléfono'}</span> <span className="text-xs text-slate-400">desde {new Date(f.created_at).toLocaleDateString('es-BO')}</span></span>
            {factors.length > 1 && <button type="button" className={ghost} onClick={() => remove(f)}>Quitar</button>}
          </li>
        ))}
      </ul>
      {adding
        ? <VincularApp onDone={async () => { setAdding(false); setMsg('Teléfono vinculado.'); await load(); }} onCancel={() => setAdding(false)} />
        : <button type="button" className={ghost} onClick={() => { setMsg(''); setAdding(true); }}>+ Vincular otro teléfono</button>}
      {msg && <p className="text-xs font-semibold text-emerald-400">{msg}</p>}
    </div>
  );
}
