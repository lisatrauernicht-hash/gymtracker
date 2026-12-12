-- Strive: mehrere Profilfotos (Gym Buddies / Gym Date) und Storys (Meine Freunde, Gym Buddies, Gym Date)
alter table public.buddy_profiles add column if not exists photos jsonb not null default '[]'::jsonb;
alter table public.date_profiles  add column if not exists photos jsonb not null default '[]'::jsonb;
alter table public.buddy_profiles drop constraint if exists buddy_profiles_photos_size;
alter table public.buddy_profiles add constraint buddy_profiles_photos_size check (jsonb_typeof(photos) = 'array' and jsonb_array_length(photos) <= 6 and pg_column_size(photos) <= 1500000);
alter table public.date_profiles drop constraint if exists date_profiles_photos_size;
alter table public.date_profiles add constraint date_profiles_photos_size check (jsonb_typeof(photos) = 'array' and jsonb_array_length(photos) <= 6 and pg_column_size(photos) <= 1500000);

create table if not exists public.stories (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  area       text not null check (area in ('friends','buddy','date')),
  image      text not null check (char_length(image) <= 700000),
  caption    text check (caption is null or char_length(caption) <= 200),
  created_at timestamptz not null default now()
);
create index if not exists stories_user_idx on public.stories(user_id, area, created_at desc);
alter table public.stories enable row level security;
grant select, insert, delete on public.stories to authenticated;
drop policy if exists stories_own on public.stories;
create policy stories_own on public.stories for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- Darf ich die Storys dieser Person in diesem Bereich sehen?
create or replace function public.strive_story_allowed(me uuid, other uuid, p_area text)
returns boolean language sql stable security definer set search_path = '' as $$
  select me is not null and other is not null and (other = me or (
    not public.strive_buddy_blocked(me, other) and (
      (p_area = 'friends' and exists (select 1 from public.friendships where user_id = me and friend_id = other))
      or (p_area = 'buddy' and exists (select 1 from public.buddy_profiles where user_id = me)
          and (exists (select 1 from public.buddy_profiles where user_id = other and visible) or public.strive_buddy_connected(me, other, 'buddy')))
      or (p_area = 'date' and exists (select 1 from public.date_profiles where user_id = me and visible)
          and (exists (select 1 from public.date_profiles where user_id = other and visible) or public.strive_buddy_connected(me, other, 'date')))
    )))
$$;

-- Wer hat aktive Storys (letzte 24 Stunden)? Nur Zaehler, ohne Bilder.
create or replace function public.strive_story_index(p_area text, p_ids uuid[])
returns json language sql stable security definer set search_path = '' as $$
  select coalesce(json_agg(x), '[]'::json) from (
    select s.user_id as id, count(*) as n, max(s.created_at) as last
    from public.stories s
    where s.area = p_area and s.created_at > now() - interval '24 hours'
      and s.user_id = any(p_ids[1:300])
      and public.strive_story_allowed((select auth.uid()), s.user_id, p_area)
    group by s.user_id) x
$$;

-- Storys einer Person ansehen
create or replace function public.strive_stories(p_area text, p_user uuid)
returns json language sql stable security definer set search_path = '' as $$
  select coalesce(json_agg(x order by x.created_at), '[]'::json) from (
    select s.id, s.image, s.caption, s.created_at from public.stories s
    where s.area = p_area and s.user_id = p_user and s.created_at > now() - interval '24 hours'
      and public.strive_story_allowed((select auth.uid()), p_user, p_area)) x
$$;

revoke execute on function public.strive_story_allowed(uuid,uuid,text), public.strive_story_index(text,uuid[]), public.strive_stories(text,uuid) from public, anon;
grant execute on function public.strive_story_allowed(uuid,uuid,text), public.strive_story_index(text,uuid[]), public.strive_stories(text,uuid) to authenticated;

-- Fotos in Umkreis- und Personen-Abfrage mitliefern
create or replace function public.strive_buddy_nearby(p_kind text, p_lat double precision, p_lng double precision, p_km double precision)
returns json language plpgsql stable security definer set search_path = '' as $$
declare me uuid := auth.uid(); km double precision := case when p_km >= 1000 then 25000 else least(greatest(coalesce(p_km, 50), 1), 100) end;
        mine public.date_profiles%rowtype; res json;
begin
  if me is null then return '[]'::json; end if;
  if p_kind = 'date' then
    select * into mine from public.date_profiles where user_id = me and visible;
    if not found then return '[]'::json; end if;
    select coalesce(json_agg(x), '[]'::json) into res from (
      select d.user_id as id, d.name, d.avatar, jsonb_array_length(d.photos) as np, d.age, d.about, d.gym, d.tags,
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
      order by 6371 * 2 * asin(sqrt(power(sin(radians(d.lat - p_lat) / 2), 2)
              + cos(radians(p_lat)) * cos(radians(d.lat)) * power(sin(radians(d.lng - p_lng) / 2), 2)))
      limit 300) x;
  else
    if not exists (select 1 from public.buddy_profiles where user_id = me) then return '[]'::json; end if;
    select coalesce(json_agg(x), '[]'::json) into res from (
      select b.user_id as id, b.name, b.avatar, jsonb_array_length(b.photos) as np, b.age, b.about, b.gym, b.tags, b.times, b.status,
             case when b.status = 'open' and b.open_at > now() - interval '3 hours' then b.open_at end as open_at,
             case when b.status = 'open' then b.open_place end as open_place,
             case when b.status = 'open' then b.open_note end as open_note,
             round(b.lat::numeric, 2)::float8 as lat, round(b.lng::numeric, 2)::float8 as lng
      from public.buddy_profiles b
      where b.visible and b.user_id <> me and b.lat is not null
        and not public.strive_buddy_blocked(me, b.user_id)
        and 6371 * 2 * asin(sqrt(power(sin(radians(b.lat - p_lat) / 2), 2)
              + cos(radians(p_lat)) * cos(radians(b.lat)) * power(sin(radians(b.lng - p_lng) / 2), 2))) <= km
      order by 6371 * 2 * asin(sqrt(power(sin(radians(b.lat - p_lat) / 2), 2)
              + cos(radians(p_lat)) * cos(radians(b.lat)) * power(sin(radians(b.lng - p_lng) / 2), 2)))
      limit 300) x;
  end if;
  return res;
end $$;

create or replace function public.strive_buddy_people(p_kind text)
returns json language sql stable security definer set search_path = '' as $$
  select coalesce(json_agg(x), '[]'::json) from (
    select distinct on (o.uid) o.uid as id,
      coalesce(case when p_kind = 'date' then d.name else b.name end, p.name, '') as name,
      case when p_kind = 'date' then d.avatar else b.avatar end as avatar,
      coalesce(jsonb_array_length(case when p_kind = 'date' then d.photos else b.photos end), 0) as np,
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

-- Weitere Fotos einer Person erst beim Ansehen des Profils laden
create or replace function public.strive_buddy_photos(p_kind text, p_user uuid)
returns json language sql stable security definer set search_path = '' as $$
  select case when public.strive_story_allowed((select auth.uid()), p_user, p_kind) then
    (case when p_kind = 'date'
      then (select d.photos::json from public.date_profiles d where d.user_id = p_user)
      else (select b.photos::json from public.buddy_profiles b where b.user_id = p_user) end)
  end
$$;
revoke execute on function public.strive_buddy_photos(text,uuid) from public, anon;
grant execute on function public.strive_buddy_photos(text,uuid) to authenticated;
