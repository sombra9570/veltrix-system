// Clientes de Supabase para las rutas del servidor (src/app/api). Cada ruta revisa antes que las claves existan.
import { createClient } from '@supabase/supabase-js';

/** Con la sesión de quien llama: la base aplica sus permisos y reglas de acceso */
export function comoUsuario(token: string) {
  return createClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { persistSession: false },
  });
}

/** Con la clave de servicio: solo después de comprobar quién llama y qué puede hacer */
export function conServicio() {
  return createClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, process.env.SUPABASE_SERVICE_ROLE_KEY!, { auth: { persistSession: false } });
}
