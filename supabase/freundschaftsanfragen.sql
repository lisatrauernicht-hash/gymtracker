-- Strive: Freundschaftsanfragen
-- Wer einen Freundescode eingibt, verschickt nur eine Anfrage.
-- Die Verbindung entsteht erst, wenn der andere sie annimmt.
-- ---------------------------------------------------------------

create table if not exists public.friend_requests (
  from_id    uuid not null references auth.users(id) on delete cascade,
  to_id      uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (from_id, to_id),
  check (from_id <> to_id)
);
create index if not exists friend_requests_to_idx on public.friend_requests(to_id);

alter table public.friend_requests enable row level security;
grant select on public.friend_requests to authenticated;

-- eigene Anfragen (gesendet und empfangen) sehen; Anlegen/Loeschen nur per Funktion
drop policy if exists friend_requests_select on public.friend_requests;
create policy friend_requests_select on public.friend_requests for select to authenticated
  using (from_id = (select auth.uid()) or to_id = (select auth.uid()));

-- Freundescode eingeben: Anfrage verschicken (statt sofort verbinden).
-- Hat der andere mich schon angefragt, sind wir sofort verbunden.
create or replace function public.strive_add_friend(p_code text)
returns json language plpgsql security definer set search_path = '' as $$
declare f uuid; fname text; me uuid := auth.uid();
begin
  if me is null then return json_build_object('error','auth'); end if;
  select id, name into f, fname from public.profiles where upper(friend_code) = upper(trim(p_code));
  if f is null then return json_build_object('error','notfound'); end if;
  if f = me then return json_build_object('error','self'); end if;
  if exists (select 1 from public.friendships where user_id = me and friend_id = f) then
    return json_build_object('id', f, 'name', fname, 'status', 'already');
  end if;
  if exists (select 1 from public.friend_requests where from_id = f and to_id = me) then
    delete from public.friend_requests where (from_id = f and to_id = me) or (from_id = me and to_id = f);
    insert into public.friendships(user_id, friend_id) values (me, f), (f, me) on conflict do nothing;
    return json_build_object('id', f, 'name', fname, 'status', 'friends');
  end if;
  insert into public.friend_requests(from_id, to_id) values (me, f) on conflict do nothing;
  return json_build_object('id', f, 'name', fname, 'status', 'requested');
end $$;

-- offene Anfragen mit Namen (eingehend und ausgehend)
create or replace function public.strive_friend_requests()
returns json language sql stable security definer set search_path = '' as $$
  select json_build_object(
    'incoming', coalesce((select json_agg(json_build_object('id', r.from_id, 'name', p.name, 'at', r.created_at) order by r.created_at desc)
                 from public.friend_requests r left join public.profiles p on p.id = r.from_id
                 where r.to_id = (select auth.uid())), '[]'::json),
    'outgoing', coalesce((select json_agg(json_build_object('id', r.to_id, 'name', p.name, 'at', r.created_at) order by r.created_at desc)
                 from public.friend_requests r left join public.profiles p on p.id = r.to_id
                 where r.from_id = (select auth.uid())), '[]'::json))
$$;

-- Anfrage annehmen oder ablehnen
create or replace function public.strive_answer_friend(p_from uuid, p_accept boolean)
returns boolean language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  if me is null then return false; end if;
  delete from public.friend_requests where from_id = p_from and to_id = me;
  if not found then return false; end if;
  if p_accept then
    delete from public.friend_requests where from_id = me and to_id = p_from;
    insert into public.friendships(user_id, friend_id) values (me, p_from), (p_from, me) on conflict do nothing;
  end if;
  return true;
end $$;

-- eigene Anfrage zurueckziehen
create or replace function public.strive_cancel_friend_request(p_to uuid)
returns void language sql security definer set search_path = '' as $$
  delete from public.friend_requests where from_id = (select auth.uid()) and to_id = p_to
$$;

revoke execute on function public.strive_friend_requests(), public.strive_answer_friend(uuid, boolean),
  public.strive_cancel_friend_request(uuid) from public, anon;
grant execute on function public.strive_friend_requests(), public.strive_answer_friend(uuid, boolean),
  public.strive_cancel_friend_request(uuid), public.strive_add_friend(text) to authenticated;
