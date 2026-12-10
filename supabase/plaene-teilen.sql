-- Strive: Trainingsplaene unter Freunden teilen
-- Ein Freund schickt einen Trainingstag, der andere nimmt ihn an (Kopie landet in seinen Trainingsplaenen) oder lehnt ab.
-- ---------------------------------------------------------------
create table if not exists public.plan_shares (
  id         uuid primary key default gen_random_uuid(),
  from_id    uuid not null references auth.users(id) on delete cascade,
  to_id      uuid not null references auth.users(id) on delete cascade,
  from_name  text,
  title      text,
  plan       jsonb not null,
  created_at timestamptz not null default now(),
  check (from_id <> to_id)
);
create index if not exists plan_shares_to_idx on public.plan_shares(to_id);

alter table public.plan_shares enable row level security;
grant select, delete on public.plan_shares to authenticated;

drop policy if exists plan_shares_select on public.plan_shares;
create policy plan_shares_select on public.plan_shares for select to authenticated
  using (to_id = (select auth.uid()) or from_id = (select auth.uid()));
drop policy if exists plan_shares_delete on public.plan_shares;
create policy plan_shares_delete on public.plan_shares for delete to authenticated
  using (to_id = (select auth.uid()) or from_id = (select auth.uid()));

-- Plan an einen Freund schicken (nur an verbundene Freunde)
create or replace function public.strive_plan_send(p_to uuid, p_name text, p_title text, p_plan jsonb)
returns json language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); nid uuid;
begin
  if me is null then return json_build_object('error','auth'); end if;
  if not exists (select 1 from public.friendships where user_id = me and friend_id = p_to) then
    return json_build_object('error','notfriend'); end if;
  if p_plan is null or length(p_plan::text) > 100000 then return json_build_object('error','size'); end if;
  if (select count(*) from public.plan_shares where to_id = p_to) >= 50 then return json_build_object('error','full'); end if;
  insert into public.plan_shares(from_id, to_id, from_name, title, plan)
  values (me, p_to, left(p_name, 80), left(p_title, 80), p_plan) returning id into nid;
  return json_build_object('id', nid);
end $$;
revoke execute on function public.strive_plan_send(uuid, text, text, jsonb) from public, anon;
grant execute on function public.strive_plan_send(uuid, text, text, jsonb) to authenticated;
