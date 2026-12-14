// Archivos privados del enlace del cliente de una orden de taller (su firma o la foto de un punto de la inspección):
// el servidor los firma por pocos minutos y solo para quien tiene el enlace de esa orden.
import { conServicio } from '../../../../lib/supabase-servidor';

const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
const UUID = /^[0-9a-f-]{36}$/;

export async function GET(request: Request) {
  if (!url || !serviceKey) return Response.json({ error: 'No disponible' }, { status: 503 });
  const q = new URL(request.url).searchParams;
  const token = q.get('token') ?? '';
  const inspection = q.get('inspeccion');
  if (!UUID.test(token) || (inspection !== null && !UUID.test(inspection))) return Response.json({ error: 'Datos inválidos' }, { status: 400 });
  const admin = conServicio();
  const { data: path, error } = await admin.rpc('wo_public_file', { p_token: token, p_inspection: inspection });
  if (error || !path) return Response.json({ error: 'No disponible' }, { status: 404 });
  const { data, error: e2 } = await admin.storage.from('sale-files').createSignedUrl(path as string, 300);
  if (e2 || !data) return Response.json({ error: 'No disponible' }, { status: 404 });
  return Response.json({ url: data.signedUrl }, { headers: { 'Cache-Control': 'no-store' } });
}
