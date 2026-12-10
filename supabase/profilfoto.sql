-- Strive: Profilfoto (klein, als data:image-Text im Profil)
alter table public.profiles add column if not exists avatar text;
alter table public.profiles drop constraint if exists profiles_avatar_size;
alter table public.profiles add constraint profiles_avatar_size
  check (avatar is null or (length(avatar) < 120000 and avatar like 'data:image/%'));

-- Fotos der verbundenen Coach-/Kunden-Partner (nur Foto, keine Statistik)
create or replace function public.strive_link_avatars()
returns table (user_id uuid, avatar text, is_coach boolean)
language sql stable security definer set search_path = '' as $$
  select p.id, p.avatar, (p.id = l.coach_id)
  from public.client_links l
  join public.profiles p
    on p.id = case when l.coach_id = (select auth.uid()) then l.client_id else l.coach_id end
  where (l.coach_id = (select auth.uid()) or l.client_id = (select auth.uid()))
    and l.client_id is not null and p.avatar is not null;
$$;
revoke all on function public.strive_link_avatars() from public, anon;
grant execute on function public.strive_link_avatars() to authenticated;
