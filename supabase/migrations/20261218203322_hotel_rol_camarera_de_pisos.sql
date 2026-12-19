-- Hotel: nuevo rol Camarera de pisos (limpieza de habitaciones). Va solo: un valor nuevo del enum
-- se puede usar recién después de confirmado, en la migración siguiente.
alter type public.app_role add value if not exists 'housekeeping';
