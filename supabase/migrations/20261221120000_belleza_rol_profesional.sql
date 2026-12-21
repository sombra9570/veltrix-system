-- Belleza: rol Profesional (estilista, barbero, manicurista, cosmetóloga) en lugar de Técnico.
-- Va en su propia migración porque un valor nuevo de un enum no se puede usar en la misma transacción que lo crea.
alter type public.app_role add value if not exists 'professional';
