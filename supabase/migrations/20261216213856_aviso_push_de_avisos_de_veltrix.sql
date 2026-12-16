-- Aviso push de un aviso de Veltrix: una sola vez y solo recién creado, a los dispositivos de su destinatario.
create or replace function public.push_claim_notice(p_notice uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare n platform_notices%rowtype; v_subs jsonb := '[]'::jsonb; s record;
begin
  update platform_notices set pushed_at = now()
   where id = p_notice and pushed_at is null and created_at > now() - interval '10 minutes'
  returning * into n;
  if not found then return null; end if;
  for s in select endpoint, p256dh, auth, lang from push_subscriptions where user_id = n.user_id loop
    v_subs := v_subs || jsonb_build_object('endpoint', s.endpoint, 'p256dh', s.p256dh, 'auth', s.auth, 'lang', s.lang,
                                           'role', 'owner', 'url', '/dashboard/owner/plan');
  end loop;
  return jsonb_build_object('title', n.title, 'body', n.body, 'subs', v_subs);
end $$;

-- Solo el servidor de avisos push la usa
revoke all on function public.push_claim_notice(uuid) from public, anon, authenticated;

-- push_claim reparte el aviso de Veltrix a su función, como los demás tipos
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.push_claim'::regproc);
  n := replace(d, $x$  if p_event = 'ready' then return push_claim_ready(p_request); end if;
$x$, $x$  if p_event = 'ready' then return push_claim_ready(p_request); end if;
  if p_event = 'notice' then return push_claim_notice(p_request); end if;
$x$);
  assert n <> d, 'push_claim'; execute n;
end $mig$;
