-- Strive: Gym Buddies und Gym Date
-- Neue Leute in der Naehe zum Trainieren finden (ab 18, freiwillig, nur ungefaehrer Standort).
-- Profile sind nur fuer den Besitzer direkt lesbar. Andere sehen Profile nur ueber
-- strive_buddy_nearby (Umkreis bis 100 km) oder strive_buddy_people (nur verbundene Personen).
-- ---------------------------------------------------------------

create table if not exists public.buddy_profiles (
  user_id     uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  name        text not null default '' check (char_length(name) <= 80),
  avatar      text check (avatar is null or char_length(avatar) <= 400000),
  age         int  not null check (age between 18 and 120),
  gender      text check (gender in ('female','male','other')),
  about       text not null default '' check (char_length(about) <= 300),
  gym         text not null default '' check (char_length(gym) <= 120),
  tags        text[] not null default '{}',
  times       text not null default '' check (char_length(times) <= 120),
  visible     boolean not null default true,
  status      text not null default 'available' check (status in ('available','open')),
  open_at     timestamptz,
  open_place  text check (open_place is null or char_length(open_place) <= 120),
  open_note   text check (open_note is null or char_length(open_note) <= 200),
  lat         double precision check (lat between -90 and 90),
  lng         double precision check (lng between -180 and 180),
  updated_at  timestamptz not null default now()
);

create table if not exists public.date_profiles (
  user_id     uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  name        text not null default '' check (char_length(name) <= 80),
  avatar      text check (avatar is null or char_length(avatar) <= 400000),
  age         int  not null check (age between 18 and 120),
  gender      text not null check (gender in ('female','male','other')),
  seek        text not null default 'all' check (seek in ('female','male','all')),
  age_min     int  not null default 18 check (age_min between 18 and 120),
  age_max     int  not null default 99 check (age_max between 18 and 120),
  about       text not null default '' check (char_length(about) <= 300),
  gym         text not null default '' check (char_length(gym) <= 120),
  tags        text[] not null default '{}',
  visible     boolean not null default true,
  lat         double precision check (lat between -90 and 90),
  lng         double precision check (lng between -180 and 180),
  updated_at  timestamptz not null default now()
);

create table if not exists public.buddy_blocks (
  blocker_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  blocked_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

create table if not exists public.buddy_requests (
  id          uuid primary key default gen_random_uuid(),
  from_id     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  to_id       uuid not null references auth.users(id) on delete cascade,
  kind        text not null check (kind in ('buddy','date')),
  status      text not null default 'pending' check (status in ('pending','accepted','declined')),
  note        text check (note is null or char_length(note) <= 200),
  created_at  timestamptz not null default now(),
  answered_at timestamptz,
  unique (from_id, to_id, kind),
  check (from_id <> to_id)
);
create index if not exists buddy_requests_to_idx on public.buddy_requests(to_id);

create table if not exists public.buddy_messages (
  id           uuid primary key default gen_random_uuid(),
  sender_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  receiver_id  uuid not null references auth.users(id) on delete cascade,
  kind         text not null check (kind in ('buddy','date')),
  body         text not null check (char_length(body) between 1 and 4000),
  created_at   timestamptz not null default now(),
  delivered_at timestamptz,
  read_at      timestamptz,
  check (sender_id <> receiver_id)
);
create index if not exists buddy_messages_sender_idx on public.buddy_messages(sender_id, created_at);
create index if not exists buddy_messages_receiver_idx on public.buddy_messages(receiver_id, created_at);

create table if not exists public.buddy_reports (
  id          uuid primary key default gen_random_uuid(),
  reporter_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  reported_id uuid not null references auth.users(id) on delete cascade,
  kind        text not null default 'buddy' check (kind in ('buddy','date')),
  reason      text not null check (char_length(reason) between 1 and 60),
  note        text check (note is null or char_length(note) <= 1000),
  created_at  timestamptz not null default now()
);

-- Hilfsfunktionen
create or replace function public.strive_buddy_blocked(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.buddy_blocks
                 where (blocker_id = a and blocked_id = b) or (blocker_id = b and blocked_id = a))
$$;
create or replace function public.strive_buddy_connected(a uuid, b uuid, k text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.buddy_requests
                 where kind = k and status = 'accepted'
                   and ((from_id = a and to_id = b) or (from_id = b and to_id = a)))
$$;
create or replace function public.strive_buddy_visible_to(target uuid, k text)
returns boolean language sql stable security definer set search_path = '' as $$
  select case when k = 'date'
    then exists (select 1 from public.date_profiles where user_id = target and visible)
    else exists (select 1 from public.buddy_profiles where user_id = target and visible) end
$$;

-- RLS
alter table public.buddy_profiles enable row level security;
alter table public.date_profiles  enable row level security;
alter table public.buddy_blocks   enable row level security;
alter table public.buddy_requests enable row level security;
alter table public.buddy_messages enable row level security;
alter table public.buddy_reports  enable row level security;

grant select, insert, update, delete on public.buddy_profiles to authenticated;
grant select, insert, update, delete on public.date_profiles  to authenticated;
grant select, insert, delete on public.buddy_blocks to authenticated;
grant select, insert, delete on public.buddy_requests to authenticated;
grant update (status, answered_at) on public.buddy_requests to authenticated;
grant select, insert, delete on public.buddy_messages to authenticated;
grant update (delivered_at, read_at) on public.buddy_messages to authenticated;
grant insert on public.buddy_reports to authenticated;

drop policy if exists buddy_profiles_own on public.buddy_profiles;
create policy buddy_profiles_own on public.buddy_profiles for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
drop policy if exists date_profiles_own on public.date_profiles;
create policy date_profiles_own on public.date_profiles for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

drop policy if exists buddy_blocks_own on public.buddy_blocks;
create policy buddy_blocks_own on public.buddy_blocks for all to authenticated
  using (blocker_id = (select auth.uid())) with check (blocker_id = (select auth.uid()));

drop policy if exists buddy_requests_select on public.buddy_requests;
create policy buddy_requests_select on public.buddy_requests for select to authenticated
  using (from_id = (select auth.uid()) or to_id = (select auth.uid()));
drop policy if exists buddy_requests_insert on public.buddy_requests;
create policy buddy_requests_insert on public.buddy_requests for insert to authenticated
  with check (from_id = (select auth.uid()) and status = 'pending'
              and not public.strive_buddy_blocked(from_id, to_id)
              and public.strive_buddy_visible_to(to_id, kind)
              and public.strive_buddy_visible_to(from_id, kind));
drop policy if exists buddy_requests_update on public.buddy_requests;
create policy buddy_requests_update on public.buddy_requests for update to authenticated
  using (to_id = (select auth.uid())) with check (to_id = (select auth.uid()));
drop policy if exists buddy_requests_delete on public.buddy_requests;
create policy buddy_requests_delete on public.buddy_requests for delete to authenticated
  using (from_id = (select auth.uid()) or to_id = (select auth.uid()));

drop policy if exists buddy_messages_select on public.buddy_messages;
create policy buddy_messages_select on public.buddy_messages for select to authenticated
  using (sender_id = (select auth.uid()) or receiver_id = (select auth.uid()));
drop policy if exists buddy_messages_insert on public.buddy_messages;
create policy buddy_messages_insert on public.buddy_messages for insert to authenticated
  with check (sender_id = (select auth.uid())
              and public.strive_buddy_connected(sender_id, receiver_id, kind)
              and not public.strive_buddy_blocked(sender_id, receiver_id));
drop policy if exists buddy_messages_update on public.buddy_messages;
create policy buddy_messages_update on public.buddy_messages for update to authenticated
  using (receiver_id = (select auth.uid())) with check (receiver_id = (select auth.uid()));
drop policy if exists buddy_messages_delete on public.buddy_messages;
create policy buddy_messages_delete on public.buddy_messages for delete to authenticated
  using (sender_id = (select auth.uid()));

drop policy if exists buddy_reports_insert on public.buddy_reports;
create policy buddy_reports_insert on public.buddy_reports for insert to authenticated
  with check (reporter_id = (select auth.uid()));

-- Leute im Umkreis (hoechstens 100 km). Nur sichtbare, nicht blockierte Personen.
-- Standort wird nur auf 2 Nachkommastellen (ca. 1 km) herausgegeben.
create or replace function public.strive_buddy_nearby(p_kind text, p_lat double precision, p_lng double precision, p_km double precision)
returns json language plpgsql stable security definer set search_path = '' as $$
declare me uuid := auth.uid(); km double precision := least(greatest(coalesce(p_km, 50), 1), 100);
        mine public.date_profiles%rowtype; res json;
begin
  if me is null then return '[]'::json; end if;
  if p_kind = 'date' then
    select * into mine from public.date_profiles where user_id = me and visible;
    if not found then return '[]'::json; end if;
    select coalesce(json_agg(x), '[]'::json) into res from (
      select d.user_id as id, d.name, d.avatar, d.age, d.about, d.gym, d.tags,
             round(d.lat::numeric, 2)::float8 as lat, round(d.lng::numeric, 2)::float8 as lng
      from public.date_profiles d
      where d.visible and d.user_id <> me and d.lat is not null
        and not public.strive_buddy_blocked(me, d.user_id)
        and (mine.seek = 'all' or mine.seek = d.gender)
        and (d.seek = 'all' or d.seek = mine.gender)
        and d.age between mine.age_min and mine.age_max
        and mine.age between d.age_min and d.age_max
        and 6371 * 2 * asin(sqrt(power(sin(radians(d.lat - p_lat) / 2), 2)
              + cos(radians(p_lat)) * cos(radians(d.lat)) * power(sin(radians(d.lng - p_lng) / 2), 2))) <= km
      limit 300) x;
  else
    if not exists (select 1 from public.buddy_profiles where user_id = me) then return '[]'::json; end if;
    select coalesce(json_agg(x), '[]'::json) into res from (
      select b.user_id as id, b.name, b.avatar, b.age, b.about, b.gym, b.tags, b.times, b.status,
             case when b.status = 'open' and b.open_at > now() - interval '3 hours' then b.open_at end as open_at,
             case when b.status = 'open' then b.open_place end as open_place,
             case when b.status = 'open' then b.open_note end as open_note,
             round(b.lat::numeric, 2)::float8 as lat, round(b.lng::numeric, 2)::float8 as lng
      from public.buddy_profiles b
      where b.visible and b.user_id <> me and b.lat is not null
        and not public.strive_buddy_blocked(me, b.user_id)
        and 6371 * 2 * asin(sqrt(power(sin(radians(b.lat - p_lat) / 2), 2)
              + cos(radians(p_lat)) * cos(radians(b.lat)) * power(sin(radians(b.lng - p_lng) / 2), 2))) <= km
      limit 300) x;
  end if;
  return res;
end $$;

-- Profile von Personen, mit denen man eine Anfrage oder Verbindung hat (fuer Anfragen und Chats)
create or replace function public.strive_buddy_people(p_kind text)
returns json language sql stable security definer set search_path = '' as $$
  select coalesce(json_agg(x), '[]'::json) from (
    select distinct on (o.uid) o.uid as id,
      coalesce(case when p_kind = 'date' then d.name else b.name end, p.name, '') as name,
      case when p_kind = 'date' then d.avatar else b.avatar end as avatar,
      case when p_kind = 'date' then d.age else b.age end as age,
      case when p_kind = 'date' then d.about else b.about end as about,
      case when p_kind = 'date' then d.gym else b.gym end as gym,
      case when p_kind = 'date' then d.tags else b.tags end as tags,
      b.times
    from (select case when r.from_id = (select auth.uid()) then r.to_id else r.from_id end as uid
          from public.buddy_requests r
          where r.kind = p_kind and (r.from_id = (select auth.uid()) or r.to_id = (select auth.uid()))) o
    left join public.buddy_profiles b on b.user_id = o.uid
    left join public.date_profiles d on d.user_id = o.uid
    left join public.profiles p on p.id = o.uid
    where not public.strive_buddy_blocked((select auth.uid()), o.uid)
  ) x
$$;

-- Buddy zu "Meine Freunde": nutzt die normale Freundschaftsanfrage (andere Seite muss bestaetigen)
create or replace function public.strive_buddy_befriend(p_to uuid)
returns json language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  if me is null then return json_build_object('error','auth'); end if;
  if not (public.strive_buddy_connected(me, p_to, 'buddy') or public.strive_buddy_connected(me, p_to, 'date')) then
    return json_build_object('error','notconnected'); end if;
  if public.strive_buddy_blocked(me, p_to) then return json_build_object('error','blocked'); end if;
  if exists (select 1 from public.friendships where user_id = me and friend_id = p_to) then
    return json_build_object('status','already'); end if;
  if exists (select 1 from public.friend_requests where from_id = p_to and to_id = me) then
    delete from public.friend_requests where (from_id = p_to and to_id = me) or (from_id = me and to_id = p_to);
    insert into public.friendships(user_id, friend_id) values (me, p_to), (p_to, me) on conflict do nothing;
    return json_build_object('status','friends');
  end if;
  insert into public.friend_requests(from_id, to_id) values (me, p_to) on conflict do nothing;
  return json_build_object('status','requested');
end $$;

revoke execute on function public.strive_buddy_blocked(uuid,uuid), public.strive_buddy_connected(uuid,uuid,text),
  public.strive_buddy_visible_to(uuid,text) from public, anon;
grant execute on function public.strive_buddy_blocked(uuid,uuid), public.strive_buddy_connected(uuid,uuid,text),
  public.strive_buddy_visible_to(uuid,text) to authenticated;
revoke execute on function public.strive_buddy_nearby(text,double precision,double precision,double precision),
  public.strive_buddy_people(text), public.strive_buddy_befriend(uuid) from public, anon;
grant execute on function public.strive_buddy_nearby(text,double precision,double precision,double precision),
  public.strive_buddy_people(text), public.strive_buddy_befriend(uuid) to authenticated;

-- Gym Buddies: Alter ist freiwillig (nur Haekchen 18+), Geburtsdatum nur bei Gym Date
alter table public.buddy_profiles alter column age drop not null;
