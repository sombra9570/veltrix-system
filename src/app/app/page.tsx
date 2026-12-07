'use client';
import { useEffect } from 'react';
import { useRouter } from 'next/navigation';
import { useVeltrixAuth, homeForRole } from '../auth-system';
import { Spinner } from '../spinner';

// Enlace de instalación / entrada de la app: directo al panel de cada rol, o a ingresar.
export default function AppEntry() {
  const router = useRouter();
  const { loaded, session } = useVeltrixAuth();
  useEffect(() => { router.prefetch('/ingresar'); }, [router]);
  useEffect(() => {
    if (!loaded) return;
    router.replace(session ? homeForRole(session.role, session.userId) : '/ingresar');
  }, [loaded, session, router]);
  return <div className="grid min-h-dvh place-items-center bg-slate-50 dark:bg-slate-950"><Spinner /></div>;
}
