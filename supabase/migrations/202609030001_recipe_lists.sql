-- User-owned recipe lists and their many-to-many recipe membership.

create table if not exists public.recipe_lists (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  name text not null check (char_length(trim(name)) between 1 and 80),
  icon_name text not null default 'folder.fill',
  color_hex text not null default '#F58A1F' check (color_hex ~ '^#[0-9A-Fa-f]{6}$'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.recipe_list_items (
  list_id uuid not null references public.recipe_lists(id) on delete cascade,
  recipe_id uuid not null references public.recipes(id) on delete cascade,
  added_at timestamptz not null default now(),
  primary key (list_id, recipe_id)
);

create unique index if not exists recipe_lists_owner_name_idx
on public.recipe_lists (owner_id, lower(trim(name)));

create index if not exists recipe_list_items_recipe_id_idx
on public.recipe_list_items (recipe_id);

drop trigger if exists recipe_lists_set_updated_at on public.recipe_lists;
create trigger recipe_lists_set_updated_at
before update on public.recipe_lists
for each row execute function public.set_updated_at();

alter table public.recipe_lists enable row level security;
alter table public.recipe_list_items enable row level security;

revoke all on table public.recipe_lists from anon, authenticated;
revoke all on table public.recipe_list_items from anon, authenticated;

grant select, insert, update, delete on table public.recipe_lists to authenticated;
grant select, insert, delete on table public.recipe_list_items to authenticated;

create policy "Users can view their own lists"
on public.recipe_lists for select to authenticated
using (owner_id = (select auth.uid()));

create policy "Users can create their own lists"
on public.recipe_lists for insert to authenticated
with check (owner_id = (select auth.uid()));

create policy "Users can update their own lists"
on public.recipe_lists for update to authenticated
using (owner_id = (select auth.uid()))
with check (owner_id = (select auth.uid()));

create policy "Users can delete their own lists"
on public.recipe_lists for delete to authenticated
using (owner_id = (select auth.uid()));

create policy "Users can view items in their own lists"
on public.recipe_list_items for select to authenticated
using (
  exists (
    select 1 from public.recipe_lists
    where recipe_lists.id = recipe_list_items.list_id
      and recipe_lists.owner_id = (select auth.uid())
  )
);

create policy "Users can add accessible recipes to their own lists"
on public.recipe_list_items for insert to authenticated
with check (
  exists (
    select 1 from public.recipe_lists
    where recipe_lists.id = recipe_list_items.list_id
      and recipe_lists.owner_id = (select auth.uid())
  )
  and exists (
    select 1 from public.recipes
    where recipes.id = recipe_list_items.recipe_id
      and (
        recipes.author_id = (select auth.uid())
        or exists (
          select 1 from public.recipe_saves
          where recipe_saves.recipe_id = recipes.id
            and recipe_saves.user_id = (select auth.uid())
        )
      )
  )
);

create policy "Users can remove items from their own lists"
on public.recipe_list_items for delete to authenticated
using (
  exists (
    select 1 from public.recipe_lists
    where recipe_lists.id = recipe_list_items.list_id
      and recipe_lists.owner_id = (select auth.uid())
  )
);
