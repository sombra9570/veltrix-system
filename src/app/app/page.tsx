'use client';
import { useEffect } from 'react';
import { useVeltrixAuth, homeForRole } from '../auth-system';
import { Spinner } from '../spinner';

// Enlace de instalación / entrada de la app: directo al panel de cada rol, o a ingresar.
export default function AppEntry() {
  const { loaded, session } = useVeltrixAuth();
  // Navegación de página completa: el service worker la sirve al instante desde la copia guardada.
  // (Con el enrutador de la app se pediría primero la pantalla a internet y con mala señal tardaba.)
  useEffect(() => {
    if (!loaded) return;
    window.location.replace(session ? homeForRole(session.role, session.userId) : '/ingresar');
  }, [loaded, session]);
  return <div className="grid min-h-dvh place-items-center bg-slate-50 dark:bg-slate-950"><Spinner /></div>;
}
