// Corre en el navegador antes de que la app sea interactiva.
// Vigila las fallas que ninguna pantalla atrapó y las avisa a la campana de la plataforma (src/lib/avisar-error.ts).
try {
  void import('./lib/avisar-error').then((m) => m.vigilarPantalla()).catch(() => undefined);
} catch { /* el aviso de errores nunca frena la app */ }
