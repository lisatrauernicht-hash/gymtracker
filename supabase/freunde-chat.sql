-- Strive: Haken "zugestellt" im Coach-Chat und eigener Chat zwischen Freunden
-- ---------------------------------------------------------------

-- Coach-Chat: Zeitpunkt, an dem die Nachricht auf dem Geraet der anderen Seite angekommen ist
alter table public.messages add column if not exists delivered_at timestamptz;

-- Freunde-Chat
create table if not exists public.friend_messages (
  id           uuid primary key default gen_random_uuid(),
  sender_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  receiver_id  uuid not null references auth.users(id) on delete cascade,
  body         text not null check (char_length(body) between 1 and 4000),
  created_at   timestamptz not null default now(),
  delivered_at timestamptz,
  read_at      timestamptz,
  check (sender_id <> receiver_id)
);
create index if not exists friend_messages_sender_idx on public.friend_messages(sender_id, created_at);
create index if not exists friend_messages_receiver_idx on public.friend_messages(receiver_id, created_at);

alter table public.friend_messages enable row level security;
grant select, insert, delete on public.friend_messages to authenticated;
-- Empfaenger darf nur "zugestellt" und "gelesen" setzen
grant update (delivered_at, read_at) on public.friend_messages to authenticated;

drop policy if exists friend_messages_select on public.friend_messages;
create policy friend_messages_select on public.friend_messages for select to authenticated
  using (sender_id = (select auth.uid()) or receiver_id = (select auth.uid()));
drop policy if exists friend_messages_insert on public.friend_messages;
create policy friend_messages_insert on public.friend_messages for insert to authenticated
  with check (sender_id = (select auth.uid())
              and exists (select 1 from public.friendships f
                          where f.user_id = (select auth.uid()) and f.friend_id = receiver_id));
drop policy if exists friend_messages_update on public.friend_messages;
create policy friend_messages_update on public.friend_messages for update to authenticated
  using (receiver_id = (select auth.uid())) with check (receiver_id = (select auth.uid()));
drop policy if exists friend_messages_delete on public.friend_messages;
create policy friend_messages_delete on public.friend_messages for delete to authenticated
  using (sender_id = (select auth.uid()));
