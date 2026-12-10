-- Strive: gemeinsam trainieren (Freunde trainieren synchron denselben Plan)
-- Aufbauend auf schema.sql (profiles, friendships)
-- ---------------------------------------------------------------

-- Gemeinsame Trainings: der Plan des Gastgebers wird fuer alle mitgeschickt
create table if not exists public.group_sessions (
  id         uuid primary key default gen_random_uuid(),
  host_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  host_name  text,
  title      text not null,
  plan       jsonb not null default '{}'::jsonb,
  status     text not null default 'live' check (status in ('live','done')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists group_sessions_host_idx on public.group_sessions(host_id, status);

-- Teilnehmer: jeder pflegt nur seine eigene Zeile (Saetze pro Uebung, letzter Satz)
create table if not exists public.group_members (
  session_id uuid not null references public.group_sessions(id) on delete cascade,
  user_id    uuid not null references auth.users(id) on delete cascade,
  name       text,
  state      text not null default 'invited' check (state in ('invited','joined','done','left','declined')),
  joined_at  timestamptz,
  done       jsonb not null default '[]'::jsonb,
  last       text,
  last_at    timestamptz,
  updated_at timestamptz not null default now(),
  primary key (session_id, user_id)
);
create index if not exists group_members_user_idx on public.group_members(user_id, state);

-- Rolle im gemeinsamen Training: 'host', 'member' oder null
create or replace function public.strive_group_access(p_session uuid)
returns text language sql stable security definer set search_path = '' as $$
  select case when s.host_id = (select auth.uid()) then 'host'
              when exists (select 1 from public.group_members m
                           where m.session_id = s.id and m.user_id = (select auth.uid())) then 'member' end
  from public.group_sessions s where s.id = p_session
$$;

alter table public.group_sessions enable row level security;
alter table public.group_members  enable row level security;

grant select, update on public.group_sessions to authenticated;
grant select, update on public.group_members  to authenticated;

-- Sichtbar fuer Gastgeber, Teilnehmer und (solange es laeuft) Freunde des Gastgebers
create policy group_sessions_select on public.group_sessions for select to authenticated
  using (host_id = (select auth.uid())
         or public.strive_group_access(id) is not null
         or (status = 'live' and exists (select 1 from public.friendships f
                                         where f.user_id = (select auth.uid()) and f.friend_id = group_sessions.host_id)));
create policy group_sessions_update on public.group_sessions for update to authenticated
  using (host_id = (select auth.uid())) with check (host_id = (select auth.uid()));

create policy group_members_select on public.group_members for select to authenticated
  using (public.strive_group_access(session_id) is not null);
create policy group_members_update on public.group_members for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- Schutz: feste Spalten duerfen nicht veraendert werden
create or replace function public.strive_group_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  if current_user not in ('authenticated','anon') then return new; end if;
  if tg_table_name = 'group_sessions' then
    if new.id <> old.id or new.host_id <> old.host_id or new.created_at <> old.created_at then
      raise exception 'not allowed'; end if;
  elsif tg_table_name = 'group_members' then
    if new.session_id <> old.session_id or new.user_id <> old.user_id
       or new.joined_at is distinct from old.joined_at or new.state = 'invited' then
      raise exception 'not allowed'; end if;
  end if;
  return new;
end $$;
create trigger strive_group_guard before update on public.group_sessions for each row execute function public.strive_group_guard();
create trigger strive_group_guard before update on public.group_members  for each row execute function public.strive_group_guard();

-- Gemeinsames Training starten (aeltere eigene laufende werden beendet)
create or replace function public.strive_group_start(p_title text, p_plan jsonb, p_name text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); sid uuid;
begin
  if me is null then raise exception 'auth'; end if;
  update public.group_sessions set status = 'done', updated_at = now() where host_id = me and status = 'live';
  insert into public.group_sessions(host_id, host_name, title, plan)
  values (me, left(p_name, 80), left(p_title, 120), coalesce(p_plan, '{}'::jsonb))
  returning id into sid;
  insert into public.group_members(session_id, user_id, name, state, joined_at)
  values (sid, me, left(p_name, 80), 'joined', now());
  return sid;
end $$;

-- Freunde einladen (nur Gastgeber, nur eigene Freunde)
create or replace function public.strive_group_invite(p_session uuid, p_friends uuid[])
returns int language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); n int := 0;
begin
  if not exists (select 1 from public.group_sessions where id = p_session and host_id = me and status = 'live') then
    return 0; end if;
  insert into public.group_members(session_id, user_id, name, state)
  select p_session, f.friend_id, p.name, 'invited'
  from public.friendships f join public.profiles p on p.id = f.friend_id
  where f.user_id = me and f.friend_id = any(p_friends)
  on conflict (session_id, user_id) do update
    set state = 'invited', updated_at = now()
    where public.group_members.state in ('declined','left');
  get diagnostics n = row_count;
  return n;
end $$;

-- Mitmachen: Einladung annehmen oder bei einem Freund einsteigen
create or replace function public.strive_group_join(p_session uuid, p_name text)
returns json language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); s public.group_sessions;
begin
  if me is null then return json_build_object('error','auth'); end if;
  select * into s from public.group_sessions where id = p_session;
  if not found or s.status <> 'live' then return json_build_object('error','ended'); end if;
  if exists (select 1 from public.group_members where session_id = p_session and user_id = me) then
    update public.group_members
      set state = 'joined', name = coalesce(left(p_name, 80), name),
          joined_at = case when state = 'joined' then joined_at else now() end, updated_at = now()
      where session_id = p_session and user_id = me and state <> 'done';
  elsif exists (select 1 from public.friendships where user_id = me and friend_id = s.host_id) then
    insert into public.group_members(session_id, user_id, name, state, joined_at)
    values (p_session, me, left(p_name, 80), 'joined', now());
  else
    return json_build_object('error','notfriend');
  end if;
  update public.group_sessions set updated_at = now() where id = p_session;
  return json_build_object('id', s.id, 'title', s.title, 'plan', s.plan, 'host_name', s.host_name, 'host_id', s.host_id);
end $$;

revoke execute on function public.strive_group_access(uuid), public.strive_group_start(text, jsonb, text),
  public.strive_group_invite(uuid, uuid[]), public.strive_group_join(uuid, text),
  public.strive_group_guard() from public, anon;
grant execute on function public.strive_group_access(uuid), public.strive_group_start(text, jsonb, text),
  public.strive_group_invite(uuid, uuid[]), public.strive_group_join(uuid, text) to authenticated;

-- Privatsphaere: "Zeigen, wenn ich trainiere" (Einstellungen). Unsichtbare laufende Trainings
-- sehen nur Gastgeber und Eingeladene.
alter table public.group_sessions add column if not exists visible boolean not null default true;

alter policy group_sessions_select on public.group_sessions
  using (host_id = (select auth.uid())
         or public.strive_group_access(id) is not null
         or (status = 'live' and visible and exists (select 1 from public.friendships f
                                         where f.user_id = (select auth.uid()) and f.friend_id = group_sessions.host_id)));

create or replace function public.strive_group_start(p_title text, p_plan jsonb, p_name text, p_visible boolean)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); sid uuid;
begin
  if me is null then raise exception 'auth'; end if;
  update public.group_sessions set status = 'done', updated_at = now() where host_id = me and status = 'live';
  insert into public.group_sessions(host_id, host_name, title, plan, visible)
  values (me, left(p_name, 80), left(p_title, 120), coalesce(p_plan, '{}'::jsonb), coalesce(p_visible, true))
  returning id into sid;
  insert into public.group_members(session_id, user_id, name, state, joined_at)
  values (sid, me, left(p_name, 80), 'joined', now());
  return sid;
end $$;
revoke execute on function public.strive_group_start(text, jsonb, text, boolean) from public, anon;
grant execute on function public.strive_group_start(text, jsonb, text, boolean) to authenticated;

-- Beitrittsanfrage: "Mitmachen" ohne Einladung wird zur Anfrage, der Gastgeber nimmt an oder lehnt ab
alter table public.group_members drop constraint if exists group_members_state_check;
alter table public.group_members add constraint group_members_state_check
  check (state in ('invited','requested','joined','done','left','declined'));

create or replace function public.strive_group_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  if current_user not in ('authenticated','anon') then return new; end if;
  if tg_table_name = 'group_sessions' then
    if new.id <> old.id or new.host_id <> old.host_id or new.created_at <> old.created_at then
      raise exception 'not allowed'; end if;
  elsif tg_table_name = 'group_members' then
    if new.session_id <> old.session_id or new.user_id <> old.user_id
       or new.joined_at is distinct from old.joined_at
       or (new.state <> old.state and new.state in ('invited','requested','joined')) then
      raise exception 'not allowed'; end if;
  end if;
  return new;
end $$;

create or replace function public.strive_group_join(p_session uuid, p_name text)
returns json language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); s public.group_sessions; m public.group_members; st text;
begin
  if me is null then return json_build_object('error','auth'); end if;
  select * into s from public.group_sessions where id = p_session;
  if not found or s.status <> 'live' then return json_build_object('error','ended'); end if;
  select * into m from public.group_members where session_id = p_session and user_id = me;
  if found then
    if m.state = 'done' then return json_build_object('error','ended'); end if;
    if m.state in ('invited','joined') then st := 'joined'; else st := 'requested'; end if;
    update public.group_members
      set state = st, name = coalesce(left(p_name, 80), name),
          joined_at = case when st = 'joined' then coalesce(case when state = 'joined' then joined_at end, now()) else joined_at end,
          updated_at = now()
      where session_id = p_session and user_id = me;
  elsif exists (select 1 from public.friendships where user_id = me and friend_id = s.host_id) then
    st := 'requested';
    insert into public.group_members(session_id, user_id, name, state)
    values (p_session, me, left(p_name, 80), 'requested');
  else
    return json_build_object('error','notfriend');
  end if;
  update public.group_sessions set updated_at = now() where id = p_session;
  if st = 'requested' then
    return json_build_object('id', s.id, 'requested', true, 'host_name', s.host_name, 'title', s.title);
  end if;
  return json_build_object('id', s.id, 'title', s.title, 'plan', s.plan, 'host_name', s.host_name, 'host_id', s.host_id);
end $$;

create or replace function public.strive_group_answer(p_session uuid, p_user uuid, p_accept boolean)
returns boolean language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  if not exists (select 1 from public.group_sessions where id = p_session and host_id = me and status = 'live') then
    return false; end if;
  update public.group_members
    set state = case when p_accept then 'joined' else 'declined' end,
        joined_at = case when p_accept then now() else joined_at end, updated_at = now()
    where session_id = p_session and user_id = p_user and state = 'requested';
  return found;
end $$;
revoke execute on function public.strive_group_answer(uuid, uuid, boolean) from public, anon;
grant execute on function public.strive_group_answer(uuid, uuid, boolean) to authenticated;

-- Einladung zuruecknehmen (nur Gastgeber, nur solange noch nicht angenommen)
create or replace function public.strive_group_uninvite(p_session uuid, p_user uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  if not exists (select 1 from public.group_sessions where id = p_session and host_id = me) then
    return false; end if;
  delete from public.group_members where session_id = p_session and user_id = p_user and state = 'invited';
  if not found then return false; end if;
  update public.group_sessions set updated_at = now() where id = p_session;
  return true;
end $$;
revoke execute on function public.strive_group_uninvite(uuid, uuid) from public, anon;
grant execute on function public.strive_group_uninvite(uuid, uuid) to authenticated;
