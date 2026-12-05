-- Personas por plan (aprobado por Diego): Básico 1–3 · Startup 4–7 · Empresa 8–15 · Enterprise 16–30 · Enterprise Plus 31–50
update public.plans set max_users = 3, updated_at = now() where code = 'basic' and max_users = 2;
update public.plans set max_users = 7, updated_at = now() where code = 'starter' and max_users = 6;
