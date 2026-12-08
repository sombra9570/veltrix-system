// Reiniciar los datos de un negocio de demostración (solo superadmin, solo negocios marcados como demo).
// Borra el negocio demo con el mismo procedimiento de limpieza de la plataforma (base de datos y archivos) y lo vuelve a crear con sus datos de ejemplo.
// Nunca toca empresas de clientes: si el negocio no está marcado como demo, no hace nada.
import { createClient } from '@supabase/supabase-js';
import { listAll, removeFiles, buckets } from '../../../../lib/purge-files';

const url = process.env.NEXT_PUBLIC_SUPABASE_URL!;
const anonKey = process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!;
const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY!;

function fail(status: number, error: string) { return Response.json({ error }, { status }); }

type Body = { niche?: string; label?: string; kind?: string; modules?: string[] };

export async function POST(request: Request) {
  if (!url || !anonKey || !serviceKey) return fail(500, 'Faltan las claves de Supabase');
  const token = (request.headers.get('authorization') ?? '').replace(/^Bearer\s+/i, '');
  if (!token) return fail(401, 'Sesión no válida');
  let body: Body;
  try { body = await request.json(); } catch { return fail(400, 'Datos inválidos'); }
  if (!body.niche || !body.label || !body.kind || !Array.isArray(body.modules)) return fail(400, 'Rubro inválido');

  const asUser = createClient(url, anonKey, { global: { headers: { Authorization: `Bearer ${token}` } }, auth: { persistSession: false } });
  const { data: isAdmin } = await asUser.rpc('is_platform_admin');
  const { data: me } = await asUser.auth.getUser(token);
  const actor = me?.user?.id;
  if (!isAdmin || !actor) return fail(403, 'Solo el superadmin');
  const admin = createClient(url, serviceKey, { auth: { persistSession: false } });
  const log = (org: string | null, name: string | null, ok: boolean, detail = '') =>
    admin.rpc('purge_log_add', { p_actor: actor, p_org: org, p_name: name, p_action: 'demo_reset', p_ok: ok, p_detail: detail });

  const { data: org } = await admin.from('organizations').select('id, name, is_demo').eq('is_demo', true).eq('demo_niche', body.niche).is('deleted_at', null).maybeSingle();
  if (org) {
    if (!org.is_demo) return fail(400, 'No es un negocio de demostración');
    // El superadmin no puede estar dentro del negocio que se borra
    const { error: eErr } = await asUser.rpc('admin_demo_exit');
    if (eErr) { await log(org.id, org.name, false, eErr.message); return fail(400, eErr.message); }
    const { data: res, error: pErr } = await admin.rpc('admin_purge_org', { p_org: org.id, p_confirm: org.name, p_actor: actor });
    if (pErr) { await log(org.id, org.name, false, pErr.message); return fail(400, `DB: ${pErr.message}`); }
    let removed = 0;
    for (const b of await buckets(admin)) {
      try { const list = await listAll(admin, b, org.id); await removeFiles(admin, b, list); removed += list.length; } catch { /* un archivo suelto no frena el reinicio */ }
    }
    await log(org.id, org.name, true, `registros ${(res as { rows?: number } | null)?.rows ?? 0}, archivos ${removed}`);
  }
  const { error: cErr } = await asUser.rpc('admin_demo_create', { p_niche: body.niche, p_label: body.label, p_kind: body.kind, p_modules: body.modules });
  if (cErr) return fail(400, cErr.message);
  return Response.json({ ok: true });
}
