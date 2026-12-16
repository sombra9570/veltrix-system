-- Chat, avisos, notificaciones push y señales en vivo
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tablas
-- ======================================================================

-- TABLE: announcement_reads
CREATE TABLE public.announcement_reads (
    announcement_id uuid NOT NULL,
    user_id uuid NOT NULL,
    read_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: chat_channels
CREATE TABLE public.chat_channels (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    kind text NOT NULL,
    branch_id uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT chat_channels_check CHECK (((kind = 'branch'::text) = (branch_id IS NOT NULL))),
    CONSTRAINT chat_channels_kind_check CHECK ((kind = ANY (ARRAY['announce'::text, 'branch'::text, 'direct'::text])))
);

-- TABLE: chat_members
CREATE TABLE public.chat_members (
    channel_id uuid NOT NULL,
    user_id uuid NOT NULL
);

-- TABLE: chat_messages
CREATE TABLE public.chat_messages (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    channel_id uuid NOT NULL,
    sender_id uuid NOT NULL,
    body text,
    photo_path text,
    client_id uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT chat_messages_body_check CHECK ((char_length(body) <= 2000)),
    CONSTRAINT chat_messages_check CHECK (((COALESCE(TRIM(BOTH FROM body), ''::text) <> ''::text) OR (photo_path IS NOT NULL)))
);

-- TABLE: chat_reads
CREATE TABLE public.chat_reads (
    channel_id uuid NOT NULL,
    user_id uuid NOT NULL,
    last_read_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: notifications
CREATE TABLE public.notifications (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid,
    user_id uuid NOT NULL,
    kind text NOT NULL,
    data jsonb DEFAULT '{}'::jsonb NOT NULL,
    read_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: platform_announcements
CREATE TABLE public.platform_announcements (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    title text NOT NULL,
    body text NOT NULL,
    org_id uuid,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    CONSTRAINT platform_announcements_body_check CHECK (((length(body) >= 1) AND (length(body) <= 1000))),
    CONSTRAINT platform_announcements_title_check CHECK (((length(title) >= 1) AND (length(title) <= 120)))
);

-- TABLE: push_log
CREATE TABLE public.push_log (
    request_id uuid NOT NULL,
    event text NOT NULL,
    ref text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: push_subscriptions
CREATE TABLE public.push_subscriptions (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    org_id uuid NOT NULL,
    endpoint text NOT NULL,
    p256dh text NOT NULL,
    auth text NOT NULL,
    lang text DEFAULT 'es'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- ======================================================================
-- Restricciones e índices
-- ======================================================================

-- CONSTRAINT: announcement_reads announcement_reads_pkey
ALTER TABLE ONLY public.announcement_reads
    ADD CONSTRAINT announcement_reads_pkey PRIMARY KEY (announcement_id, user_id);

-- CONSTRAINT: chat_channels chat_channels_pkey
ALTER TABLE ONLY public.chat_channels
    ADD CONSTRAINT chat_channels_pkey PRIMARY KEY (id);

-- CONSTRAINT: chat_members chat_members_pkey
ALTER TABLE ONLY public.chat_members
    ADD CONSTRAINT chat_members_pkey PRIMARY KEY (channel_id, user_id);

-- CONSTRAINT: chat_messages chat_messages_client_id_key
ALTER TABLE ONLY public.chat_messages
    ADD CONSTRAINT chat_messages_client_id_key UNIQUE (client_id);

-- CONSTRAINT: chat_messages chat_messages_pkey
ALTER TABLE ONLY public.chat_messages
    ADD CONSTRAINT chat_messages_pkey PRIMARY KEY (id);

-- CONSTRAINT: chat_reads chat_reads_pkey
ALTER TABLE ONLY public.chat_reads
    ADD CONSTRAINT chat_reads_pkey PRIMARY KEY (channel_id, user_id);

-- CONSTRAINT: notifications notifications_pkey
ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_pkey PRIMARY KEY (id);

-- CONSTRAINT: platform_announcements platform_announcements_pkey
ALTER TABLE ONLY public.platform_announcements
    ADD CONSTRAINT platform_announcements_pkey PRIMARY KEY (id);

-- CONSTRAINT: push_log push_log_pkey
ALTER TABLE ONLY public.push_log
    ADD CONSTRAINT push_log_pkey PRIMARY KEY (request_id, event, ref);

-- CONSTRAINT: push_subscriptions push_subscriptions_endpoint_key
ALTER TABLE ONLY public.push_subscriptions
    ADD CONSTRAINT push_subscriptions_endpoint_key UNIQUE (endpoint);

-- CONSTRAINT: push_subscriptions push_subscriptions_pkey
ALTER TABLE ONLY public.push_subscriptions
    ADD CONSTRAINT push_subscriptions_pkey PRIMARY KEY (id);

-- INDEX: chat_members_user_idx
CREATE INDEX chat_members_user_idx ON public.chat_members USING btree (user_id);

-- INDEX: chat_messages_channel_time
CREATE INDEX chat_messages_channel_time ON public.chat_messages USING btree (channel_id, created_at DESC);

-- INDEX: chat_messages_sender_idx
CREATE INDEX chat_messages_sender_idx ON public.chat_messages USING btree (sender_id);

-- INDEX: chat_reads_user_idx
CREATE INDEX chat_reads_user_idx ON public.chat_reads USING btree (user_id);

-- INDEX: fk_chat_messages_org_id
CREATE INDEX fk_chat_messages_org_id ON public.chat_messages USING btree (org_id);

-- INDEX: fk_platform_announcements_org_id
CREATE INDEX fk_platform_announcements_org_id ON public.platform_announcements USING btree (org_id);

-- INDEX: notifications_user
CREATE INDEX notifications_user ON public.notifications USING btree (user_id, created_at DESC);

-- INDEX: one_announce_per_org
CREATE UNIQUE INDEX one_announce_per_org ON public.chat_channels USING btree (org_id) WHERE (kind = 'announce'::text);

-- INDEX: one_channel_per_branch
CREATE UNIQUE INDEX one_channel_per_branch ON public.chat_channels USING btree (branch_id) WHERE (kind = 'branch'::text);

-- INDEX: push_log_created_idx
CREATE INDEX push_log_created_idx ON public.push_log USING btree (created_at);

-- INDEX: push_subscriptions_org_idx
CREATE INDEX push_subscriptions_org_idx ON public.push_subscriptions USING btree (org_id);

-- INDEX: push_subscriptions_user_idx
CREATE INDEX push_subscriptions_user_idx ON public.push_subscriptions USING btree (user_id);

-- FK CONSTRAINT: announcement_reads announcement_reads_announcement_id_fkey
ALTER TABLE ONLY public.announcement_reads
    ADD CONSTRAINT announcement_reads_announcement_id_fkey FOREIGN KEY (announcement_id) REFERENCES public.platform_announcements(id) ON DELETE CASCADE;

-- FK CONSTRAINT: chat_channels chat_channels_branch_id_fkey
ALTER TABLE ONLY public.chat_channels
    ADD CONSTRAINT chat_channels_branch_id_fkey FOREIGN KEY (branch_id) REFERENCES public.branches(id);

-- FK CONSTRAINT: chat_channels chat_channels_org_id_fkey
ALTER TABLE ONLY public.chat_channels
    ADD CONSTRAINT chat_channels_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: chat_members chat_members_channel_id_fkey
ALTER TABLE ONLY public.chat_members
    ADD CONSTRAINT chat_members_channel_id_fkey FOREIGN KEY (channel_id) REFERENCES public.chat_channels(id) ON DELETE CASCADE;

-- FK CONSTRAINT: chat_members chat_members_user_id_fkey
ALTER TABLE ONLY public.chat_members
    ADD CONSTRAINT chat_members_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: chat_messages chat_messages_channel_id_fkey
ALTER TABLE ONLY public.chat_messages
    ADD CONSTRAINT chat_messages_channel_id_fkey FOREIGN KEY (channel_id) REFERENCES public.chat_channels(id) ON DELETE CASCADE;

-- FK CONSTRAINT: chat_messages chat_messages_org_id_fkey
ALTER TABLE ONLY public.chat_messages
    ADD CONSTRAINT chat_messages_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: chat_messages chat_messages_sender_id_fkey
ALTER TABLE ONLY public.chat_messages
    ADD CONSTRAINT chat_messages_sender_id_fkey FOREIGN KEY (sender_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: chat_reads chat_reads_channel_id_fkey
ALTER TABLE ONLY public.chat_reads
    ADD CONSTRAINT chat_reads_channel_id_fkey FOREIGN KEY (channel_id) REFERENCES public.chat_channels(id) ON DELETE CASCADE;

-- FK CONSTRAINT: chat_reads chat_reads_user_id_fkey
ALTER TABLE ONLY public.chat_reads
    ADD CONSTRAINT chat_reads_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: notifications notifications_user_id_fkey
ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: platform_announcements platform_announcements_org_id_fkey
ALTER TABLE ONLY public.platform_announcements
    ADD CONSTRAINT platform_announcements_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- ======================================================================
-- Funciones
-- ======================================================================

-- FUNCTION: announcement_dismiss(uuid)
CREATE FUNCTION public.announcement_dismiss(p_id uuid) RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  insert into announcement_reads(announcement_id, user_id) values (p_id, auth.uid()) on conflict do nothing;
$$;

-- FUNCTION: can_access_chat_file(text, boolean)
CREATE FUNCTION public.can_access_chat_file(p_name text, p_write boolean) RETURNS boolean
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_channel uuid;
begin
  begin v_channel := split_part(p_name, '/', 2)::uuid; exception when others then return false; end;
  if split_part(p_name, '/', 1) <> coalesce(chat_org()::text, '-') then return false; end if;
  return case when p_write then can_post_channel(v_channel) else can_read_channel(v_channel) end;
end $$;

-- FUNCTION: can_post_channel(uuid)
CREATE FUNCTION public.can_post_channel(p_channel uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select can_read_channel(p_channel) and exists (
    select 1 from chat_channels c where c.id = p_channel
       and (c.kind <> 'announce' or is_org_owner(c.org_id)
            or exists (select 1 from memberships m where m.user_id = auth.uid() and m.org_id = c.org_id
                         and m.role in ('supervisor','manager') and m.is_active and m.deleted_at is null)));
$$;

-- FUNCTION: can_read_channel(uuid)
CREATE FUNCTION public.can_read_channel(p_channel uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists (
    select 1 from chat_channels c
     where c.id = p_channel and c.org_id = chat_org() and is_org_member(c.org_id)
       and case c.kind
             when 'announce' then true
             when 'branch'   then is_org_owner(c.org_id) or is_branch_member(c.branch_id)
             else exists (select 1 from chat_members m where m.channel_id = c.id and m.user_id = auth.uid())
           end);
$$;

-- FUNCTION: chat_channels_list()
CREATE FUNCTION public.chat_channels_list() RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid := chat_org(); b record;
begin
  if v_org is null or not is_org_member(v_org) then raise exception 'Sin permiso'; end if;
  insert into chat_channels (org_id, kind) values (v_org, 'announce') on conflict do nothing;
  for b in select id from branches where org_id = v_org and deleted_at is null and is_active loop
    insert into chat_channels (org_id, kind, branch_id) values (v_org, 'branch', b.id) on conflict do nothing;
  end loop;

  return (
    select coalesce(jsonb_agg(x order by (x->>'kind') = 'announce' desc, x->>'last_at' desc nulls last, x->>'name'), '[]'::jsonb) from (
      select jsonb_build_object(
        'id', c.id, 'kind', c.kind,
        'name', case c.kind
                  when 'branch' then (select name from branches where id = c.branch_id)
                  when 'direct' then (select p.full_name from chat_members m join profiles p on p.id = m.user_id
                                        where m.channel_id = c.id and m.user_id <> auth.uid() limit 1)
                end,
        'can_post', can_post_channel(c.id),
        'last_at', (select max(created_at) from chat_messages where channel_id = c.id),
        'last', (select coalesce(nullif(body, ''), '📷') from chat_messages where channel_id = c.id order by created_at desc limit 1),
        'unread', (select count(*) from chat_messages mm
                    where mm.channel_id = c.id and mm.sender_id <> auth.uid()
                      and mm.created_at > coalesce((select last_read_at from chat_reads r where r.channel_id = c.id and r.user_id = auth.uid()), '-infinity'))
      ) as x
        from chat_channels c where c.org_id = v_org and can_read_channel(c.id)) t);
end $$;

-- FUNCTION: chat_cleanup()
CREATE FUNCTION public.chat_cleanup() RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  delete from chat_messages m
   using organizations o join plans p on p.id = o.plan_id
   where m.org_id = o.id and m.created_at < now() - make_interval(days => coalesce(p.chat_retention_days, 30));
$$;

-- FUNCTION: chat_history(uuid, timestamp with time zone, integer)
CREATE FUNCTION public.chat_history(p_channel uuid, p_before timestamp with time zone DEFAULT NULL::timestamp with time zone, p_limit integer DEFAULT 50) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_read_channel(p_channel) then raise exception 'Sin permiso'; end if;
  return (
    select coalesce(jsonb_agg(x order by (x->>'at')::timestamptz), '[]'::jsonb) from (
      select jsonb_build_object('id', m.id, 'at', m.created_at, 'body', m.body, 'photo', m.photo_path,
                                'sender_id', m.sender_id, 'sender', p.full_name, 'client_id', m.client_id) as x
        from chat_messages m join profiles p on p.id = m.sender_id
       where m.channel_id = p_channel and (p_before is null or m.created_at < p_before)
       order by m.created_at desc limit least(greatest(coalesce(p_limit, 50), 1), 100)) t);
end $$;

-- FUNCTION: chat_mark_read(uuid)
CREATE FUNCTION public.chat_mark_read(p_channel uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not can_read_channel(p_channel) then return; end if;
  insert into chat_reads (channel_id, user_id, last_read_at) values (p_channel, auth.uid(), now())
  on conflict (channel_id, user_id) do update set last_read_at = now();
end $$;

-- FUNCTION: chat_open_direct(uuid)
CREATE FUNCTION public.chat_open_direct(p_user uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid := chat_org(); v_id uuid;
begin
  if v_org is null or p_user = auth.uid() then raise exception 'Sin permiso'; end if;
  if not exists (select 1 from profiles where id = p_user and org_id = v_org and is_active) then raise exception 'Persona inexistente'; end if;
  select c.id into v_id from chat_channels c
   where c.org_id = v_org and c.kind = 'direct'
     and exists (select 1 from chat_members where channel_id = c.id and user_id = auth.uid())
     and exists (select 1 from chat_members where channel_id = c.id and user_id = p_user);
  if v_id is null then
    insert into chat_channels (org_id, kind) values (v_org, 'direct') returning id into v_id;
    insert into chat_members (channel_id, user_id) values (v_id, auth.uid()), (v_id, p_user);
  end if;
  return v_id;
end $$;

-- FUNCTION: chat_org()
CREATE FUNCTION public.chat_org() RETURNS uuid
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select org_id from profiles where id = auth.uid() and is_active;
$$;

-- FUNCTION: chat_people()
CREATE FUNCTION public.chat_people() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.full_name, 'roles', r.roles) order by p.full_name), '[]'::jsonb)
    from profiles p
    join lateral (select array_agg(distinct m.role::text) as roles from memberships m
                   where m.user_id = p.id and m.is_active and m.deleted_at is null) r on true
   where p.org_id = chat_org() and p.is_active and p.id <> auth.uid() and r.roles is not null;
$$;

-- FUNCTION: chat_send(uuid, text, text, uuid)
CREATE FUNCTION public.chat_send(p_channel uuid, p_body text, p_photo_path text DEFAULT NULL::text, p_client_id uuid DEFAULT NULL::uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_id uuid; v_org uuid := chat_org();
begin
  if p_client_id is not null then
    select id into v_id from chat_messages where client_id = p_client_id;
    if v_id is not null then return v_id; end if;
  end if;
  if not can_post_channel(p_channel) then raise exception 'Sin permiso'; end if;
  if p_photo_path is not null and (split_part(p_photo_path, '/', 1) <> v_org::text or split_part(p_photo_path, '/', 2) <> p_channel::text) then
    raise exception 'Ruta inválida';
  end if;
  insert into chat_messages (org_id, channel_id, sender_id, body, photo_path, client_id)
  values (v_org, p_channel, auth.uid(), nullif(left(trim(coalesce(p_body, '')), 2000), ''), p_photo_path, p_client_id)
  returning id into v_id;
  insert into chat_reads (channel_id, user_id, last_read_at) values (p_channel, auth.uid(), now())
  on conflict (channel_id, user_id) do update set last_read_at = now();
  return v_id;
end $$;

-- FUNCTION: chat_unread_total()
CREATE FUNCTION public.chat_unread_total() RETURNS integer
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select count(*)::int from chat_messages mm join chat_channels c on c.id = mm.channel_id
   where c.org_id = chat_org() and mm.sender_id <> auth.uid() and can_read_channel(c.id)
     and mm.created_at > coalesce((select last_read_at from chat_reads r where r.channel_id = c.id and r.user_id = auth.uid()), now() - interval '30 days');
$$;

-- FUNCTION: live_ping()
CREATE FUNCTION public.live_ping() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r record; k text;
begin
  r := case when tg_op = 'DELETE' then old else new end;
  begin
    foreach k in array string_to_array(tg_argv[0], ',') loop
      perform realtime.send('{}'::jsonb, 'ping', 'org:' || r.org_id::text || ':' || k, false);
    end loop;
    if tg_argv[0] = 'req' then
      perform realtime.send(jsonb_build_object('s', r.status), 'ping', 'req:' || r.id::text, false);
    end if;
  exception when others then null; -- un aviso perdido nunca debe frenar una venta o un pedido
  end;
  return null;
end $$;

-- FUNCTION: live_ping_msg()
CREATE FUNCTION public.live_ping_msg() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  begin
    perform realtime.send('{}'::jsonb, 'ping', 'org:' || new.org_id::text || ':delivery', false);
    perform realtime.send('{}'::jsonb, 'ping', 'req:' || new.request_id::text, false);
  exception when others then null;
  end;
  return null;
end $$;

-- FUNCTION: live_ping_plat()
CREATE FUNCTION public.live_ping_plat() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  begin perform realtime.send('{}'::jsonb, 'ping', 'plat:' || new.to_id::text, false);
  exception when others then null; end;
  return null;
end $$;

-- FUNCTION: live_ping_req()
CREATE FUNCTION public.live_ping_req() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  begin
    perform realtime.send('{}'::jsonb, 'ping', 'org:' || new.org_id::text || ':' || tg_argv[0], false);
    perform realtime.send('{}'::jsonb, 'ping', 'req:' || new.id::text, false);
  exception when others then null;
  end;
  return null;
end $$;

-- FUNCTION: my_announcements()
CREATE FUNCTION public.my_announcements() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'title', a.title, 'body', a.body, 'created_at', a.created_at) order by a.created_at desc), '[]'::jsonb)
    from platform_announcements a
   where a.expires_at > now()
     and (a.org_id is null or a.org_id = (select org_id from profiles where id = auth.uid()))
     and not exists (select 1 from announcement_reads r where r.announcement_id = a.id and r.user_id = auth.uid());
$$;

-- FUNCTION: push_claim(uuid, text)
CREATE FUNCTION public.push_claim(p_request uuid, p_event text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare r delivery_requests%rowtype; v_comp uuid; v_ref text; v_msg uuid; v_n int; m record; v_ok boolean; v_subs jsonb := '[]'::jsonb; s record;
begin
  if p_event = 'driver' then return push_claim_driver(p_request); end if;
  if p_event = 'ready' then return push_claim_ready(p_request); end if;
  if p_event = 'notice' then return push_claim_notice(p_request); end if;
  select * into r from delivery_requests where id = p_request;
  if not found then return push_claim_table(p_request, p_event); end if;
  if p_event = 'new' then
    if r.status <> 'pending' or r.created_at < now() - interval '10 minutes' then return null; end if;
    v_ref := 'new';
  elsif p_event = 'msg' then
    select id into v_msg from store_order_messages where request_id = r.id and from_customer and created_at > now() - interval '3 minutes' order by created_at desc limit 1;
    if v_msg is null then return null; end if;
    v_ref := v_msg::text;
  elsif p_event = 'assigned' then
    if r.assigned_to is null or r.assigned_at is null or r.assigned_at < now() - interval '5 minutes' or r.fulfilled_at is not null then return null; end if;
    v_ref := r.assigned_at::text;
  else
    return null;
  end if;
  insert into push_log (request_id, event, ref) values (r.id, p_event, v_ref) on conflict do nothing;
  get diagnostics v_n = row_count;
  if v_n = 0 then return null; end if;
  delete from push_log where created_at < now() - interval '2 days';
  select company_id into v_comp from branches where id = r.branch_id;

  for m in select distinct on (mm.user_id) mm.user_id, mm.role::text as role from memberships mm
            where mm.org_id = r.org_id and mm.is_active and mm.deleted_at is null order by mm.user_id, mm.created_at
  loop
    if p_event = 'assigned' then
      v_ok := (m.user_id = r.assigned_to);
    else
      perform set_config('request.jwt.claim.sub', m.user_id::text, true);
      v_ok := store_perm('store.orders', v_comp) or store_perm('store.assign', v_comp) or (p_event = 'msg' and r.assigned_to = m.user_id);
    end if;
    if v_ok then
      for s in select endpoint, p256dh, auth, lang from push_subscriptions where user_id = m.user_id loop
        v_subs := v_subs || jsonb_build_object('endpoint', s.endpoint, 'p256dh', s.p256dh, 'auth', s.auth, 'lang', s.lang, 'role', m.role);
      end loop;
    end if;
  end loop;
  perform set_config('request.jwt.claim.sub', '', true);
  return jsonb_build_object('customer', r.customer_name, 'kind', r.kind, 'subs', v_subs);
end $$;

-- FUNCTION: push_claim_notice(uuid)
CREATE FUNCTION public.push_claim_notice(p_notice uuid) RETURNS jsonb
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

-- FUNCTION: push_drop(text)
CREATE FUNCTION public.push_drop(p_endpoint text) RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  delete from push_subscriptions where endpoint = p_endpoint;
$$;

-- FUNCTION: push_subscribe(text, text, text, text)
CREATE FUNCTION public.push_subscribe(p_endpoint text, p_p256dh text, p_auth text, p_lang text DEFAULT 'es'::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid;
begin
  if auth.uid() is null then raise exception 'AUTH_REQUIRED'; end if;
  if p_endpoint is null or p_endpoint !~ '^https://' or length(p_endpoint) > 1000
     or coalesce(length(p_p256dh), 0) not between 80 and 120 or coalesce(length(p_auth), 0) not between 16 and 40 then
    raise exception 'DATA_INVALID';
  end if;
  select m.org_id into v_org from memberships m where m.user_id = auth.uid() and m.is_active and m.deleted_at is null order by m.created_at limit 1;
  if v_org is null then raise exception 'PERM_DENIED'; end if;
  insert into push_subscriptions (user_id, org_id, endpoint, p256dh, auth, lang)
  values (auth.uid(), v_org, p_endpoint, p_p256dh, p_auth, left(coalesce(p_lang, 'es'), 5))
  on conflict (endpoint) do update set user_id = excluded.user_id, org_id = excluded.org_id, p256dh = excluded.p256dh, auth = excluded.auth, lang = excluded.lang;
  delete from push_subscriptions where user_id = auth.uid() and created_at < now() - interval '365 days';
end $$;

-- FUNCTION: push_unsubscribe(text)
CREATE FUNCTION public.push_unsubscribe(p_endpoint text) RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  delete from push_subscriptions where endpoint = p_endpoint and user_id = auth.uid();
$$;

-- ======================================================================
-- Triggers
-- ======================================================================

-- TRIGGER: chat_channels cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.chat_channels FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: chat_messages cuenta_solo_lectura
CREATE TRIGGER cuenta_solo_lectura AFTER INSERT OR DELETE OR UPDATE ON public.chat_messages FOR EACH ROW EXECUTE FUNCTION public.org_solo_lectura();

-- TRIGGER: chat_messages live_chat
CREATE TRIGGER live_chat AFTER INSERT ON public.chat_messages FOR EACH ROW EXECUTE FUNCTION public.live_ping('chat');

-- ======================================================================
-- Seguridad por fila (RLS)
-- ======================================================================

-- ROW SECURITY: announcement_reads
ALTER TABLE public.announcement_reads ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: chat_channels
ALTER TABLE public.chat_channels ENABLE ROW LEVEL SECURITY;

-- POLICY: chat_channels chat_channels_read
CREATE POLICY chat_channels_read ON public.chat_channels FOR SELECT TO authenticated USING (public.can_read_channel(id));

-- ROW SECURITY: chat_members
ALTER TABLE public.chat_members ENABLE ROW LEVEL SECURITY;

-- POLICY: chat_members chat_members_read
CREATE POLICY chat_members_read ON public.chat_members FOR SELECT TO authenticated USING (public.can_read_channel(channel_id));

-- ROW SECURITY: chat_messages
ALTER TABLE public.chat_messages ENABLE ROW LEVEL SECURITY;

-- POLICY: chat_messages chat_messages_read
CREATE POLICY chat_messages_read ON public.chat_messages FOR SELECT TO authenticated USING (public.can_read_channel(channel_id));

-- ROW SECURITY: chat_reads
ALTER TABLE public.chat_reads ENABLE ROW LEVEL SECURITY;

-- POLICY: chat_reads chat_reads_read
CREATE POLICY chat_reads_read ON public.chat_reads FOR SELECT TO authenticated USING ((user_id = ( SELECT auth.uid() AS uid)));

-- POLICY: notifications notif_read
CREATE POLICY notif_read ON public.notifications FOR SELECT TO authenticated USING ((user_id = ( SELECT auth.uid() AS uid)));

-- POLICY: notifications notif_update
CREATE POLICY notif_update ON public.notifications FOR UPDATE TO authenticated USING ((user_id = ( SELECT auth.uid() AS uid))) WITH CHECK ((user_id = ( SELECT auth.uid() AS uid)));

-- ROW SECURITY: notifications
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: platform_announcements
ALTER TABLE public.platform_announcements ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: push_log
ALTER TABLE public.push_log ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: push_subscriptions
ALTER TABLE public.push_subscriptions ENABLE ROW LEVEL SECURITY;

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: FUNCTION announcement_dismiss(p_id uuid)
REVOKE ALL ON FUNCTION public.announcement_dismiss(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.announcement_dismiss(p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.announcement_dismiss(p_id uuid) TO service_role;

-- ACL: FUNCTION can_access_chat_file(p_name text, p_write boolean)
REVOKE ALL ON FUNCTION public.can_access_chat_file(p_name text, p_write boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_access_chat_file(p_name text, p_write boolean) TO authenticated;
GRANT ALL ON FUNCTION public.can_access_chat_file(p_name text, p_write boolean) TO service_role;

-- ACL: FUNCTION can_post_channel(p_channel uuid)
REVOKE ALL ON FUNCTION public.can_post_channel(p_channel uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_post_channel(p_channel uuid) TO service_role;

-- ACL: FUNCTION can_read_channel(p_channel uuid)
REVOKE ALL ON FUNCTION public.can_read_channel(p_channel uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.can_read_channel(p_channel uuid) TO authenticated;
GRANT ALL ON FUNCTION public.can_read_channel(p_channel uuid) TO service_role;

-- ACL: FUNCTION chat_channels_list()
REVOKE ALL ON FUNCTION public.chat_channels_list() FROM PUBLIC;
GRANT ALL ON FUNCTION public.chat_channels_list() TO authenticated;
GRANT ALL ON FUNCTION public.chat_channels_list() TO service_role;

-- ACL: FUNCTION chat_cleanup()
REVOKE ALL ON FUNCTION public.chat_cleanup() FROM PUBLIC;
GRANT ALL ON FUNCTION public.chat_cleanup() TO service_role;

-- ACL: FUNCTION chat_history(p_channel uuid, p_before timestamp with time zone, p_limit integer)
REVOKE ALL ON FUNCTION public.chat_history(p_channel uuid, p_before timestamp with time zone, p_limit integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.chat_history(p_channel uuid, p_before timestamp with time zone, p_limit integer) TO authenticated;
GRANT ALL ON FUNCTION public.chat_history(p_channel uuid, p_before timestamp with time zone, p_limit integer) TO service_role;

-- ACL: FUNCTION chat_mark_read(p_channel uuid)
REVOKE ALL ON FUNCTION public.chat_mark_read(p_channel uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.chat_mark_read(p_channel uuid) TO authenticated;
GRANT ALL ON FUNCTION public.chat_mark_read(p_channel uuid) TO service_role;

-- ACL: FUNCTION chat_open_direct(p_user uuid)
REVOKE ALL ON FUNCTION public.chat_open_direct(p_user uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.chat_open_direct(p_user uuid) TO authenticated;
GRANT ALL ON FUNCTION public.chat_open_direct(p_user uuid) TO service_role;

-- ACL: FUNCTION chat_org()
REVOKE ALL ON FUNCTION public.chat_org() FROM PUBLIC;
GRANT ALL ON FUNCTION public.chat_org() TO authenticated;
GRANT ALL ON FUNCTION public.chat_org() TO service_role;

-- ACL: FUNCTION chat_people()
REVOKE ALL ON FUNCTION public.chat_people() FROM PUBLIC;
GRANT ALL ON FUNCTION public.chat_people() TO authenticated;
GRANT ALL ON FUNCTION public.chat_people() TO service_role;

-- ACL: FUNCTION chat_send(p_channel uuid, p_body text, p_photo_path text, p_client_id uuid)
REVOKE ALL ON FUNCTION public.chat_send(p_channel uuid, p_body text, p_photo_path text, p_client_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.chat_send(p_channel uuid, p_body text, p_photo_path text, p_client_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.chat_send(p_channel uuid, p_body text, p_photo_path text, p_client_id uuid) TO service_role;

-- ACL: FUNCTION chat_unread_total()
REVOKE ALL ON FUNCTION public.chat_unread_total() FROM PUBLIC;
GRANT ALL ON FUNCTION public.chat_unread_total() TO authenticated;
GRANT ALL ON FUNCTION public.chat_unread_total() TO service_role;

-- ACL: FUNCTION live_ping()
REVOKE ALL ON FUNCTION public.live_ping() FROM PUBLIC;
GRANT ALL ON FUNCTION public.live_ping() TO service_role;

-- ACL: FUNCTION live_ping_msg()
REVOKE ALL ON FUNCTION public.live_ping_msg() FROM PUBLIC;
GRANT ALL ON FUNCTION public.live_ping_msg() TO service_role;

-- ACL: FUNCTION live_ping_plat()
REVOKE ALL ON FUNCTION public.live_ping_plat() FROM PUBLIC;
GRANT ALL ON FUNCTION public.live_ping_plat() TO service_role;

-- ACL: FUNCTION live_ping_req()
REVOKE ALL ON FUNCTION public.live_ping_req() FROM PUBLIC;
GRANT ALL ON FUNCTION public.live_ping_req() TO service_role;

-- ACL: FUNCTION my_announcements()
REVOKE ALL ON FUNCTION public.my_announcements() FROM PUBLIC;
GRANT ALL ON FUNCTION public.my_announcements() TO authenticated;
GRANT ALL ON FUNCTION public.my_announcements() TO service_role;

-- ACL: FUNCTION push_claim(p_request uuid, p_event text)
REVOKE ALL ON FUNCTION public.push_claim(p_request uuid, p_event text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.push_claim(p_request uuid, p_event text) TO service_role;

-- ACL: FUNCTION push_claim_notice(p_notice uuid)
REVOKE ALL ON FUNCTION public.push_claim_notice(p_notice uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.push_claim_notice(p_notice uuid) TO service_role;

-- ACL: FUNCTION push_drop(p_endpoint text)
REVOKE ALL ON FUNCTION public.push_drop(p_endpoint text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.push_drop(p_endpoint text) TO service_role;

-- ACL: FUNCTION push_subscribe(p_endpoint text, p_p256dh text, p_auth text, p_lang text)
REVOKE ALL ON FUNCTION public.push_subscribe(p_endpoint text, p_p256dh text, p_auth text, p_lang text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.push_subscribe(p_endpoint text, p_p256dh text, p_auth text, p_lang text) TO service_role;
GRANT ALL ON FUNCTION public.push_subscribe(p_endpoint text, p_p256dh text, p_auth text, p_lang text) TO authenticated;

-- ACL: FUNCTION push_unsubscribe(p_endpoint text)
REVOKE ALL ON FUNCTION public.push_unsubscribe(p_endpoint text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.push_unsubscribe(p_endpoint text) TO service_role;
GRANT ALL ON FUNCTION public.push_unsubscribe(p_endpoint text) TO authenticated;

-- ACL: TABLE announcement_reads
GRANT ALL ON TABLE public.announcement_reads TO authenticated;
GRANT ALL ON TABLE public.announcement_reads TO service_role;

-- ACL: TABLE chat_channels
GRANT ALL ON TABLE public.chat_channels TO authenticated;
GRANT ALL ON TABLE public.chat_channels TO service_role;

-- ACL: TABLE chat_members
GRANT ALL ON TABLE public.chat_members TO authenticated;
GRANT ALL ON TABLE public.chat_members TO service_role;

-- ACL: TABLE chat_messages
GRANT ALL ON TABLE public.chat_messages TO authenticated;
GRANT ALL ON TABLE public.chat_messages TO service_role;

-- ACL: TABLE chat_reads
GRANT ALL ON TABLE public.chat_reads TO authenticated;
GRANT ALL ON TABLE public.chat_reads TO service_role;

-- ACL: TABLE notifications
GRANT ALL ON TABLE public.notifications TO service_role;
GRANT SELECT,INSERT,UPDATE ON TABLE public.notifications TO authenticated;

-- ACL: TABLE platform_announcements
GRANT ALL ON TABLE public.platform_announcements TO authenticated;
GRANT ALL ON TABLE public.platform_announcements TO service_role;

-- ACL: TABLE push_log
GRANT ALL ON TABLE public.push_log TO authenticated;
GRANT ALL ON TABLE public.push_log TO service_role;

-- ACL: TABLE push_subscriptions
GRANT ALL ON TABLE public.push_subscriptions TO authenticated;
GRANT ALL ON TABLE public.push_subscriptions TO service_role;
