update public.plans set max_users = 3, updated_at = now() where code = 'basic' and max_users = 2;
update public.plans set max_users = 7, updated_at = now() where code = 'starter' and max_users = 6;
