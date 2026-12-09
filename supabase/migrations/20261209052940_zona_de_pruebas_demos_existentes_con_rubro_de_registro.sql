-- Demos ya creadas: registran su rubro como una cuenta real
update organizations set onboarding = jsonb_build_object('categories', jsonb_build_array(demo_niche), 'sells', coalesce((select business_type from companies c where c.org_id = organizations.id and c.deleted_at is null order by created_at limit 1), 'services'))
 where is_demo and deleted_at is null and (onboarding is null or onboarding = '{}'::jsonb);
