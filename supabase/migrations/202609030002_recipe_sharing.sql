-- Secure recipe sharing through revocable, unguessable UUID links.
--
-- The public preview deliberately exposes only recipe content and the author's
-- public profile. Email addresses and other Auth data are never returned.

create or replace function public.create_recipe_share(p_recipe_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  current_user_id uuid := auth.uid();
  existing_share_id uuid;
  new_share_id uuid;
begin
  if current_user_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if not exists (
    select 1
    from public.recipes
    where id = p_recipe_id
      and author_id = current_user_id
  ) then
    raise exception 'Only the recipe author can share it' using errcode = '42501';
  end if;

  select id
  into existing_share_id
  from public.recipe_shares
  where recipe_id = p_recipe_id
    and created_by = current_user_id
    and revoked_at is null
    and (expires_at is null or expires_at > now())
  order by created_at desc
  limit 1;

  if existing_share_id is not null then
    return existing_share_id;
  end if;

  insert into public.recipe_shares (recipe_id, created_by)
  values (p_recipe_id, current_user_id)
  returning id into new_share_id;

  return new_share_id;
end;
$$;

create or replace function public.get_recipe_share(p_share_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'share_id', share.id,
    'recipe', jsonb_build_object(
      'id', recipe.id,
      'author_id', recipe.author_id,
      'title', recipe.title,
      'summary', recipe.summary,
      'source', recipe.source,
      'tags', recipe.tags,
      'prep_time_minutes', recipe.prep_time_minutes,
      'servings', recipe.servings,
      'ingredients', recipe.ingredients,
      'instructions', recipe.instructions,
      'image_path', recipe.image_path,
      'created_at', recipe.created_at,
      'updated_at', recipe.updated_at
    ),
    'author', jsonb_build_object(
      'id', profile.id,
      'display_name', profile.display_name,
      'avatar_provider', profile.avatar_provider,
      'avatar_style', profile.avatar_style,
      'avatar_preset', profile.avatar_preset,
      'avatar_seed', profile.avatar_seed,
      'avatar_hair', profile.avatar_hair,
      'avatar_eyes', profile.avatar_eyes,
      'avatar_eyebrows', profile.avatar_eyebrows,
      'avatar_mouth', profile.avatar_mouth,
      'avatar_nose', profile.avatar_nose,
      'avatar_head', profile.avatar_head,
      'avatar_glasses', profile.avatar_glasses,
      'avatar_earrings', profile.avatar_earrings,
      'avatar_beard', profile.avatar_beard,
      'avatar_freckles', profile.avatar_freckles,
      'avatar_hair_accessory', profile.avatar_hair_accessory
    )
  )
  from public.recipe_shares as share
  join public.recipes as recipe on recipe.id = share.recipe_id
  join public.profiles as profile on profile.id = recipe.author_id
  where share.id = p_share_id
    and share.revoked_at is null
    and (share.expires_at is null or share.expires_at > now());
$$;

create or replace function public.save_shared_recipe(p_share_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  current_user_id uuid := auth.uid();
  shared_recipe_id uuid;
begin
  if current_user_id is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select recipe_id
  into shared_recipe_id
  from public.recipe_shares
  where id = p_share_id
    and revoked_at is null
    and (expires_at is null or expires_at > now());

  if shared_recipe_id is null then
    raise exception 'Share link is invalid or expired' using errcode = '22023';
  end if;

  insert into public.recipe_saves (user_id, recipe_id)
  values (current_user_id, shared_recipe_id)
  on conflict (user_id, recipe_id) do nothing;

  return shared_recipe_id;
end;
$$;

revoke all on function public.create_recipe_share(uuid) from public;
revoke all on function public.get_recipe_share(uuid) from public;
revoke all on function public.save_shared_recipe(uuid) from public;

grant execute on function public.create_recipe_share(uuid) to authenticated;
grant execute on function public.get_recipe_share(uuid) to anon, authenticated;
grant execute on function public.save_shared_recipe(uuid) to authenticated;
