// Corre en el servidor. Avisa a la campana de la plataforma cada falla de una página o ruta del servidor
// (report_app_error en la base, con la clave de servicio, que nunca sale del servidor).
import type { Instrumentation } from 'next';

export const onRequestError: Instrumentation.onRequestError = async (err, request, context) => {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !key) return;
  const e = err instanceof Error ? err : null;
  const digest = typeof err === 'object' && err !== null && 'digest' in err ? String((err as { digest: unknown }).digest) : '';
  const detalle = [
    `${context.routeType} ${context.routePath} (${request.method})`,
    digest && `digest ${digest}`,
    e?.stack,
  ].filter(Boolean).join('\n');
  try {
    await fetch(`${url}/rest/v1/rpc/report_app_error`, {
      method: 'POST',
      headers: { apikey: key, Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        p_source: 'servidor',
        p_message: (e?.message || String(err) || 'Error sin mensaje').slice(0, 500),
        p_detail: detalle.slice(0, 4000),
        p_path: request.path.split('?')[0],
        p_release: process.env.VERCEL_GIT_COMMIT_SHA ?? 'dev',
      }),
      signal: AbortSignal.timeout(3000),
    });
  } catch { /* el aviso de errores nunca frena la respuesta */ }
};
