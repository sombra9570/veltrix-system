-- Cada acción de cobro revisa su propio permiso: el superadmin siempre, el equipo si lo tiene
do $$
declare
  g text := E'  if not is_platform_admin() then raise exception ''Solo el superadmin''; end if;\n';
  f record; d text; n text;
begin
  for f in select * from (values
      ('public.org_account_state(uuid)', 'billing_view', ''),
      ('public.admin_collections()', 'billing_view', ''),
      ('public.admin_account_row(uuid)', 'billing_view', ''),
      ('public.admin_account(uuid)', 'billing_view', ''),
      ('public.admin_payment_proofs(text)', 'billing_proofs', ''),
      ('public.admin_decide_payment_proof(uuid,boolean,numeric,text)', 'billing_proofs', ''),
      ('public.admin_void_payment(uuid,text)', 'billing_void', ''),
      ('public.admin_send_reminder(uuid,text,text)', 'billing_remind', ''),
      ('public.admin_account_note_add(uuid,text,date,numeric)', 'billing_notes', ''),
      ('public.admin_account_note_done(uuid)', 'billing_notes', '')
    ) v(fn, perm, extra)
  loop
    d := pg_get_functiondef(f.fn::regprocedure);
    n := replace(d, g, format(E'  if not staff_can(%L) then raise exception ''PERM_DENIED''; end if;\n', f.perm) || f.extra);
    if f.fn like 'public.admin_decide_payment_proof%' then
      n := replace(n, 'v_until := admin_record_payment(', 'v_until := billing_record_payment(');
      assert n like '%billing_record_payment(%', 'decide sin cambio de llamada';
    end if;
    if f.fn like 'public.admin_void_payment%' then
      -- Anular devuelve la suscripción a como estaba: es un cobro y lo marca como tal para guard_org_update
      n := replace(n, E'  update organizations\n     set next_billing_date = v_new,', E'  perform set_config(''veltrix.billing'', ''on'', true);\n  update organizations\n     set next_billing_date = v_new,');
      n := replace(n, E'   where id = e.org_id;\n  return jsonb_build_object(', E'   where id = e.org_id;\n  perform set_config(''veltrix.billing'', ''off'', true);\n  return jsonb_build_object(');
      assert n like '%''veltrix.billing'', ''on''%' and n like '%''veltrix.billing'', ''off''%', 'void sin marca de cobro';
    end if;
    assert n <> d and n not like '%Solo el superadmin%', format('sin cambios: %s', f.fn);
    execute n;
  end loop;
end $$;
