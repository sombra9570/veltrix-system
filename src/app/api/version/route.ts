// Versión publicada de la app (el commit de esta publicación). La app instalada la compara con la suya
// al abrirse: si hay una nueva, borra sus páginas guardadas y se recarga (pwa.tsx → VersionWatch).
export function GET() {
  return Response.json({ v: process.env.VERCEL_GIT_COMMIT_SHA ?? 'dev' }, { headers: { 'Cache-Control': 'no-store' } });
}
