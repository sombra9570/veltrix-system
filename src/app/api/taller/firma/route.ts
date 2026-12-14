// Firma por pocos minutos la firma del cliente de una orden de taller, para su enlace (seguimiento e impresión).
// La firma está en el bucket privado: solo se entrega a quien tiene el enlace de esa orden.
import { conServicio } from '../../../../lib/supabase-servidor';

const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY;

export async function GET(request: Request) {
  if (!url || !serviceKey) return Response.json({ error: 'No disponible' }, { status: 503 });
  const token = new URL(request.url).searchParams.get('token') ?? '';
  if (!/^[0-9a-f-]{36}$/.test(token)) return Response.json({ error: 'Datos inválidos' }, { status: 400 });
  const admin = conServicio();
  const { data: path, error } = await admin.rpc('wo_public_signature', { p_token: token });
  if (error || !path) return Response.json({ error: 'No disponible' }, { status: 404 });
  const { data, error: e2 } = await admin.storage.from('sale-files').createSignedUrl(path as string, 300);
  if (e2 || !data) return Response.json({ error: 'No disponible' }, { status: 404 });
  return Response.json({ url: data.signedUrl }, { headers: { 'Cache-Control': 'no-store' } });
}
