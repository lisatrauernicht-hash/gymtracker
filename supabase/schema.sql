-- Strive: echte Verbindungen Coach <-> Kunde und Freunde
-- ---------------------------------------------------------------

-- PROFILE ---------------------------------------------------------
create table if not exists public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  name        text,
  role        text not null default 'user',
  friend_code text unique,
  stats       jsonb not null default '{}'::jsonb,
  pro_coach   boolean not null default false,
  updated_at  timestamptz not null default now()
);

create or replace function public.strive_gen_code(prefix text)
returns text language plpgsql volatile set search_path = '' as $$
declare a text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; c text; i int;
begin
  c := prefix;
  for i in 1..5 loop c := c || substr(a, 1 + floor(random()*32)::int, 1); end loop;
  return c;
end $$;

create or replace function public.strive_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
declare fc text; tries int := 0;
begin
  loop
    fc := public.strive_gen_code('FR-');
    exit when not exists (select 1 from public.profiles where friend_code = fc) or tries > 20;
    tries := tries + 1;
  end loop;
  insert into public.profiles (id, name, role, friend_code)
  values (new.id,
          coalesce(new.raw_user_meta_data->>'name', split_part(new.email,'@',1)),
          case when new.raw_user_meta_data->>'role' = 'coach' then 'coach' else 'user' end,
          fc)
  on conflict (id) do nothing;
  return new;
end $$;

create trigger strive_on_auth_user_created
  after insert on auth.users for each row execute function public.strive_new_user();

-- vorhandene Konten nachtragen
insert into public.profiles (id, name, role, friend_code)
select u.id,
       coalesce(u.raw_user_meta_data->>'name', split_part(u.email,'@',1)),
       case when u.raw_user_meta_data->>'role' = 'coach' then 'coach' else 'user' end,
       public.strive_gen_code('FR-')
from auth.users u
on conflict (id) do nothing;

-- KUNDENAKTEN / VERBINDUNGSCODES ------------------------------------
create table if not exists public.client_links (
  id          uuid primary key default gen_random_uuid(),
  coach_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  local_id    text not null,
  code        text not null unique,
  client_id   uuid references auth.users(id) on delete set null,
  client_name text,
  coach_name  text,
  shared      jsonb not null default '{}'::jsonb,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (coach_id, local_id)
);
create index if not exists client_links_client_idx on public.client_links(client_id);

-- Rolle des aktuellen Nutzers in einer Verbindung: 'coach', 'client' oder null
create or replace function public.strive_link_role(p_link uuid)
returns text language sql stable security definer set search_path = '' as $$
  select case when l.coach_id = (select auth.uid()) then 'coach'
              when l.client_id = (select auth.uid()) then 'client' end
  from public.client_links l where l.id = p_link
$$;

create or replace function public.strive_is_pro_coach()
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select pro_coach from public.profiles where id = (select auth.uid())), false)
$$;

-- CHAT ------------------------------------------------------------
create table if not exists public.messages (
  id         uuid primary key default gen_random_uuid(),
  link_id    uuid not null references public.client_links(id) on delete cascade,
  sender_id  uuid not null default auth.uid() references auth.users(id) on delete cascade,
  from_role  text not null check (from_role in ('coach','client')),
  body       text not null check (char_length(body) between 1 and 4000),
  created_at timestamptz not null default now(),
  read_at    timestamptz
);
create index if not exists messages_link_idx on public.messages(link_id, created_at);
create index if not exists messages_sender_idx on public.messages(sender_id);

-- INBODY-WERTE ----------------------------------------------------
create table if not exists public.inbody_entries (
  id          uuid primary key default gen_random_uuid(),
  link_id     uuid not null references public.client_links(id) on delete cascade,
  sender_id   uuid not null default auth.uid() references auth.users(id) on delete cascade,
  entry_date  date not null default current_date,
  weight      numeric not null,
  muscle      numeric,
  fat         numeric,
  created_at  timestamptz not null default now()
);
create index if not exists inbody_link_idx on public.inbody_entries(link_id);
create index if not exists inbody_sender_idx on public.inbody_entries(sender_id);

-- PRO-ANFRAGEN ----------------------------------------------------
create table if not exists public.pro_requests (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name       text,
  payload    jsonb not null default '{}'::jsonb,
  status     text not null default 'offen' check (status in ('offen','erledigt')),
  created_at timestamptz not null default now()
);
create index if not exists pro_requests_user_idx on public.pro_requests(user_id);

-- FREUNDE ---------------------------------------------------------
create table if not exists public.friendships (
  user_id    uuid not null references auth.users(id) on delete cascade,
  friend_id  uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, friend_id),
  check (user_id <> friend_id)
);
create index if not exists friendships_friend_idx on public.friendships(friend_id);

-- ZEILENSCHUTZ (RLS) ----------------------------------------------
alter table public.profiles       enable row level security;
alter table public.client_links   enable row level security;
alter table public.messages       enable row level security;
alter table public.inbody_entries enable row level security;
alter table public.pro_requests   enable row level security;
alter table public.friendships    enable row level security;

-- Schutz: angemeldete Nutzer duerfen nur bestimmte Spalten aendern
create or replace function public.strive_guard_update()
returns trigger language plpgsql set search_path = '' as $$
begin
  if current_user not in ('authenticated','anon') then return new; end if;
  if tg_table_name = 'profiles' then
    if new.id <> old.id or new.pro_coach is distinct from old.pro_coach or new.friend_code is distinct from old.friend_code then
      raise exception 'not allowed'; end if;
  elsif tg_table_name = 'client_links' then
    if new.id <> old.id or new.coach_id <> old.coach_id or new.client_id is distinct from old.client_id or new.created_at <> old.created_at then
      raise exception 'not allowed'; end if;
  elsif tg_table_name = 'messages' then
    if new.id <> old.id or new.link_id <> old.link_id or new.sender_id <> old.sender_id or new.from_role <> old.from_role
       or new.body <> old.body or new.created_at <> old.created_at then
      raise exception 'not allowed'; end if;
  elsif tg_table_name = 'pro_requests' then
    if new.id <> old.id or new.user_id <> old.user_id or new.payload <> old.payload or new.name is distinct from old.name
       or new.created_at <> old.created_at then
      raise exception 'not allowed'; end if;
  end if;
  return new;
end $$;
create trigger strive_guard before update on public.profiles     for each row execute function public.strive_guard_update();
create trigger strive_guard before update on public.client_links for each row execute function public.strive_guard_update();
create trigger strive_guard before update on public.messages     for each row execute function public.strive_guard_update();
create trigger strive_guard before update on public.pro_requests for each row execute function public.strive_guard_update();

grant select, update on public.profiles to authenticated;
grant select, insert, update, delete on public.client_links to authenticated;
grant select, insert, update, delete on public.messages to authenticated;
grant select, insert, delete on public.inbody_entries to authenticated;
grant select, insert, update on public.pro_requests to authenticated;
grant select on public.friendships to authenticated;

-- Profile: man sieht sich selbst und seine Freunde
create policy profiles_select on public.profiles for select to authenticated
  using (id = (select auth.uid())
         or exists (select 1 from public.friendships f
                    where f.user_id = (select auth.uid()) and f.friend_id = profiles.id));
create policy profiles_update on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

-- Kundenakten: Coach und verbundener Kunde
create policy links_select on public.client_links for select to authenticated
  using (coach_id = (select auth.uid()) or client_id = (select auth.uid()));
create policy links_insert on public.client_links for insert to authenticated
  with check (coach_id = (select auth.uid()) and client_id is null);
create policy links_update on public.client_links for update to authenticated
  using (coach_id = (select auth.uid())) with check (coach_id = (select auth.uid()));
create policy links_delete on public.client_links for delete to authenticated
  using (coach_id = (select auth.uid()));

-- Chat
create policy messages_select on public.messages for select to authenticated
  using (public.strive_link_role(link_id) is not null);
create policy messages_insert on public.messages for insert to authenticated
  with check (sender_id = (select auth.uid()) and from_role = public.strive_link_role(link_id));
create policy messages_update on public.messages for update to authenticated
  using (public.strive_link_role(link_id) is not null and from_role <> public.strive_link_role(link_id))
  with check (public.strive_link_role(link_id) is not null);
create policy messages_delete on public.messages for delete to authenticated
  using (sender_id = (select auth.uid()));

-- InBody
create policy inbody_select on public.inbody_entries for select to authenticated
  using (public.strive_link_role(link_id) is not null);
create policy inbody_insert on public.inbody_entries for insert to authenticated
  with check (sender_id = (select auth.uid()) and public.strive_link_role(link_id) is not null);
create policy inbody_delete on public.inbody_entries for delete to authenticated
  using (sender_id = (select auth.uid()) or public.strive_link_role(link_id) = 'coach');

-- PRO-Anfragen: eigene sehen, PRO-Coach sieht alle
create policy pro_select on public.pro_requests for select to authenticated
  using (user_id = (select auth.uid()) or public.strive_is_pro_coach());
create policy pro_insert on public.pro_requests for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy pro_update on public.pro_requests for update to authenticated
  using (public.strive_is_pro_coach()) with check (public.strive_is_pro_coach());

-- Freunde: eigene Verbindungen sehen (Anlegen/Loeschen nur per Funktion)
create policy friendships_select on public.friendships for select to authenticated
  using (user_id = (select auth.uid()));

-- FUNKTIONEN ------------------------------------------------------
-- Kunde loest Code ein
create or replace function public.strive_claim_code(p_code text)
returns json language plpgsql security definer set search_path = '' as $$
declare l public.client_links; me uuid := auth.uid();
begin
  if me is null then return json_build_object('error','auth'); end if;
  select * into l from public.client_links where upper(code) = upper(trim(p_code));
  if not found then return json_build_object('error','notfound'); end if;
  if l.client_id is not null and l.client_id <> me then return json_build_object('error','taken'); end if;
  update public.client_links set client_id = me, updated_at = now() where id = l.id;
  return json_build_object('id', l.id);
end $$;

-- Kunde trennt sich vom Coach
create or replace function public.strive_leave_coach(p_link uuid)
returns void language sql security definer set search_path = '' as $$
  update public.client_links set client_id = null, updated_at = now()
  where id = p_link and client_id = (select auth.uid())
$$;

-- Freund per Code hinzufuegen (beidseitig)
create or replace function public.strive_add_friend(p_code text)
returns json language plpgsql security definer set search_path = '' as $$
declare f uuid; fname text; me uuid := auth.uid();
begin
  if me is null then return json_build_object('error','auth'); end if;
  select id, name into f, fname from public.profiles where upper(friend_code) = upper(trim(p_code));
  if f is null then return json_build_object('error','notfound'); end if;
  if f = me then return json_build_object('error','self'); end if;
  insert into public.friendships(user_id, friend_id) values (me, f), (f, me) on conflict do nothing;
  return json_build_object('id', f, 'name', fname);
end $$;

-- Freund entfernen (beidseitig)
create or replace function public.strive_remove_friend(p_friend uuid)
returns void language sql security definer set search_path = '' as $$
  delete from public.friendships
  where (user_id = (select auth.uid()) and friend_id = p_friend)
     or (user_id = p_friend and friend_id = (select auth.uid()))
$$;

grant execute on function public.strive_claim_code(text), public.strive_leave_coach(uuid),
  public.strive_add_friend(text), public.strive_remove_friend(uuid),
  public.strive_link_role(uuid), public.strive_is_pro_coach() to authenticated;
