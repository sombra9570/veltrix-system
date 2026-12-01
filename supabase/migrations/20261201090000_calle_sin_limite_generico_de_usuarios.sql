-- Cobranza en calle se rige solo por sus cupos (cobradores contratados, supervisores, gerente); el límite genérico de "usuarios del plan" no aplica.
do $$ declare d text; begin
  d := pg_get_functiondef('public.enforce_plan_limits'::regproc);
  d := replace(d, 'if l.max_users is not null and l.used_users >= l.max_users', 'if l.max_users is not null and l.used_users >= l.max_users and not street_org(new.org_id)');
  execute d;
  d := pg_get_functiondef('public.enforce_worker_slots'::regproc);
  d := replace(d, E'  if not found or l.max_users is null then return new; end if;', E'  if not found or l.max_users is null or street_org(new.org_id) then return new; end if;');
  execute d;
end $$;
