-- Conocimiento de Veltrix IA: al verificar, «verificado por» quedaba vacío si quien verifica (el superadmin) no tiene perfil,
-- y la regla «verificada necesita quién y cuándo» rechazaba el guardado. Ahora usa su nombre o, si no tiene, «Veltrix».
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.admin_save_ai_knowledge(uuid,text,text,text,text,text,text,text,text,text,text,text,text)'::regprocedure);
  n := replace(d, $x$select coalesce(nullif(trim(full_name), ''), 'Veltrix') into v_name from profiles where id = auth.uid();$x$,
                  $x$v_name := coalesce((select nullif(trim(full_name), '') from profiles where id = auth.uid()), 'Veltrix');$x$);
  assert n <> d, 'nombre'; execute n;
end $mig$;
