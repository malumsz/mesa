-- Reserve attempts before contacting the provider; failures may still consume compute.
create table if not exists public.recipe_cover_attempts (
    id bigint generated always as identity primary key,
    user_id uuid not null references auth.users(id) on delete cascade,
    created_at timestamptz not null default now()
);
create index if not exists recipe_cover_attempts_created_at_user_id_idx
    on public.recipe_cover_attempts (created_at, user_id);
alter table public.recipe_cover_attempts enable row level security;
revoke all on public.recipe_cover_attempts from anon, authenticated;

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
    if (select count(*) from public.recipe_cover_attempts where user_id = current_user_id) >= 3 then
        return 'user_limit';
    end if;
    insert into public.recipe_cover_attempts(user_id) values (current_user_id);
    return 'reserved';
end;
$$;
revoke all on function public.reserve_recipe_cover() from public, anon;
grant execute on function public.reserve_recipe_cover() to authenticated;
