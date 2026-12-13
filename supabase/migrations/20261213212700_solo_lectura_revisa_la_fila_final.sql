-- La regla de solo lectura se revisa sobre la fila ya completa, sin depender del orden alfabético de los triggers.
-- Antes: el trigger se llamaba zz_cuenta_solo_lectura y era BEFORE, así que solo funcionaba si corría después de los
-- triggers que completan org_id desde la sucursal (fill_scope_from_branch). Ahora es AFTER: PostgreSQL siempre ejecuta los
-- AFTER cuando todos los BEFORE ya terminaron, así que ve el org_id final. Si la cuenta está vencida, la escritura se anula.
-- En un cambio revisa la organización de antes y la de después (no se puede sacar una fila de una cuenta vencida).
-- Mismas tablas (76), mismo mensaje, mismas excepciones (procesos de la base, rol de servicio, administrador de la plataforma).

create or replace function public.org_solo_lectura()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_rol text := coalesce(nullif(current_setting('request.jwt.claim.role', true), ''),
                         nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role');
  v_antes uuid;
  v_despues uuid;
begin
  if v_rol is null or v_rol = 'service_role' then
    return null;
  end if;
  if tg_op in ('UPDATE', 'DELETE') then v_antes := old.org_id; end if;
  if tg_op in ('INSERT', 'UPDATE') then v_despues := new.org_id; end if;
  if (v_antes is not null and not org_writable(v_antes)) or (v_despues is not null and not org_writable(v_despues)) then
    if not is_platform_admin() then
      raise exception 'Cuenta suspendida: solo lectura';
    end if;
  end if;
  return null;
end;
$function$;

revoke all on function public.org_solo_lectura() from public, anon, authenticated;

do $tablas$
declare t regclass; n int := 0;
begin
  for t in select tgrelid::regclass from pg_trigger where tgname = 'zz_cuenta_solo_lectura' loop
    execute format('drop trigger zz_cuenta_solo_lectura on %s', t);
    execute format('create trigger cuenta_solo_lectura after insert or update or delete on %s
                    for each row execute function public.org_solo_lectura()', t);
    n := n + 1;
  end loop;
  if n <> 76 then raise exception 'Se esperaban 76 tablas y hay %', n; end if;
end $tablas$;
