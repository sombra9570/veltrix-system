-- Núcleo: esquema y extensiones
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tipos
-- ======================================================================

-- SCHEMA: public
CREATE SCHEMA public;

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: SCHEMA public
GRANT USAGE ON SCHEMA public TO postgres;
GRANT USAGE ON SCHEMA public TO anon;
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT USAGE ON SCHEMA public TO service_role;

-- ======================================================================
-- Comentarios
-- ======================================================================

-- COMMENT: SCHEMA public
COMMENT ON SCHEMA public IS 'standard public schema';
