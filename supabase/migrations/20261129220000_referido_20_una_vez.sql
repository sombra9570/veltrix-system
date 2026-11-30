do $$ declare d text; begin
  d := pg_get_functiondef('public.reward_referrer'::regproc);
  d := replace(d,
$a$      select count(*) + 1 into v_n from referral_rewards where referrer_org = v_ref and kind <> 'none';
      -- Solo descuentos: 15 %, 20 % y 30 % (del 4.º en adelante también 30 %). Sin usuarios ni roles de regalo.
      v_pct := case v_n when 1 then 15 when 2 then 20 else 30 end;
      update organizations set referral_credit_pct = greatest(referral_credit_pct, v_pct) where id = v_ref;
      insert into referral_rewards (referrer_org, referred_org, kind, value) values (v_ref, new.org_id, 'discount', v_pct)
      on conflict (referred_org) do nothing;$a$,
$b$      -- Premio único: 20 % una sola vez; los siguientes invitados ya no dan beneficio.
      if exists (select 1 from referral_rewards where referrer_org = v_ref and kind <> 'none') then
        insert into referral_rewards (referrer_org, referred_org, kind, value) values (v_ref, new.org_id, 'none', 0)
        on conflict (referred_org) do nothing;
      else
        update organizations set referral_credit_pct = greatest(referral_credit_pct, 20) where id = v_ref;
        insert into referral_rewards (referrer_org, referred_org, kind, value) values (v_ref, new.org_id, 'discount', 20)
        on conflict (referred_org) do nothing;
      end if;$b$);
  assert d like '%Premio único%', 'reward_referrer no cambió';
  execute d;
  d := pg_get_functiondef('public.my_referrals'::regproc);
  d := replace(d, $c$case when exists (select 1 from organizations where id = p_org and street_collectors is not null) then (case when v_n = 0 then 20 else 0 end) when v_n = 0 then 15 when v_n = 1 then 20 when v_n = 2 then 30 else 0 end$c$, $e$case when v_n = 0 then 20 else 0 end$e$);
  assert d like '%case when v_n = 0 then 20 else 0 end,%', 'my_referrals no cambió';
  execute d;
end $$;
