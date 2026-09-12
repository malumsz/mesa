-- Raise per-user daily cover attempts from 3 to 10; shared cap remains 100.
create or replace function public.reserve_recipe_cover()
returns text language plpgsql security definer set search_path = '' as $$
declare
    day_start timestamptz := date_trunc('day', now() at time zone 'UTC') at time zone 'UTC';
    current_user_id uuid := (select auth.uid());
begin
    if current_user_id is null then
        raise exception 'authentication required' using errcode = '28000';
    end if;
    -- One transaction lock makes reservations atomic across all server instances.
    perform pg_advisory_xact_lock(79110311001);
    delete from public.recipe_cover_attempts where created_at < day_start;
    if (select count(*) from public.recipe_cover_attempts) >= 100 then
        return 'daily_limit';
    end if;
    if (select count(*) from public.recipe_cover_attempts where user_id = current_user_id) >= 10 then
        return 'user_limit';
    end if;
    insert into public.recipe_cover_attempts(user_id) values (current_user_id);
    return 'reserved';
end;
$$;
revoke all on function public.reserve_recipe_cover() from public, anon;
grant execute on function public.reserve_recipe_cover() to authenticated;
