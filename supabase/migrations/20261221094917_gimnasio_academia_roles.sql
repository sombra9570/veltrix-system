-- Gimnasio y academia: roles nuevos Instructor (gimnasio) y Docente (academia). Van solos: un valor nuevo del enum
-- se puede usar recién después de confirmado, en la migración siguiente.
alter type public.app_role add value if not exists 'instructor';
alter type public.app_role add value if not exists 'teacher';
