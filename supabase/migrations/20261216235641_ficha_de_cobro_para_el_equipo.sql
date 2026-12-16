-- Ficha de la cuenta: el equipo ve solo los datos de cobro, no la operación de la empresa (planes, módulos, empresas, equipo).
-- El historial muestra también lo que hizo el equipo de la plataforma.
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.admin_account(uuid)'::regprocedure);
  n := replace(d, 'declare v_row jsonb; v_last uuid;', 'declare v_row jsonb; v_last uuid; v_out jsonb;');
  n := replace(n, E'  return jsonb_build_object(\n    ''account'', v_row,', E'  v_out := jsonb_build_object(\n    ''account'', v_row,');
  n := replace(n, E'  );\nend $function$',
    E'  );\n  if not is_platform_admin() then\n    v_out := v_out || jsonb_build_object(''plans'', ''[]''::jsonb, ''modules'', ''[]''::jsonb, ''companies'', ''[]''::jsonb, ''team'', ''[]''::jsonb);\n  end if;\n  return v_out;\nend $function$');
  n := replace(n, 'exists (select 1 from platform_admins pa where pa.user_id = a.actor_id)',
    'exists (select 1 from platform_admins pa where pa.user_id = a.actor_id union all select 1 from platform_staff ps where ps.user_id = a.actor_id)');
  assert n like '%v_out := v_out ||%' and n like '%return v_out;%' and n like '%platform_staff ps%' and n not like '%return jsonb_build_object(%', 'admin_account sin cambios';
  execute n;
end $$;
