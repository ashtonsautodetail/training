-- Training app: private group (Boss, Katie, Cristian). Run once.
create table if not exists public.members (
  email text primary key,
  person text not null,
  name text not null,
  user_id uuid unique references auth.users(id) on delete set null
);
create table if not exists public.shares (
  owner text not null,
  viewer text not null,
  primary key (owner, viewer)
);
alter table public.members enable row level security;
alter table public.shares enable row level security;
revoke all on public.members from anon, authenticated;
revoke all on public.shares from anon, authenticated;

create or replace function public.my_email() returns text language sql stable as $$
  select lower(coalesce(auth.jwt()->>'email',''))
$$;

create or replace function public.is_member() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from members where email = my_email())
$$;

create or replace function public.can_view(owner_uid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from members o
    join shares s on s.owner = o.person
    join members v on v.person = s.viewer
    where o.user_id = owner_uid and v.email = my_email())
$$;

create or replace function public.whoami() returns json
language plpgsql security definer set search_path = public as $$
declare me members;
begin
  select * into me from members where email = my_email();
  if not found then return json_build_object('member', false); end if;
  update members set user_id = auth.uid() where email = me.email and (user_id is null or user_id <> auth.uid());
  return json_build_object('member', true, 'person', me.person, 'name', me.name,
    'shared', coalesce((select json_agg(json_build_object('person', o.person, 'name', o.name, 'uid', o.user_id))
      from (select distinct on (o2.person) o2.* from members o2
            join shares s on s.owner = o2.person and s.viewer = me.person
            where o2.user_id is not null and o2.person <> me.person
            order by o2.person) o), '[]'::json));
end $$;

revoke all on function public.whoami() from public, anon;
grant execute on function public.whoami() to authenticated;
grant execute on function public.is_member() to authenticated;
grant execute on function public.can_view(uuid) to authenticated;
grant execute on function public.my_email() to authenticated;

drop policy if exists "own rows read" on public.records;
drop policy if exists "own rows insert" on public.records;
drop policy if exists "own rows update" on public.records;
drop policy if exists "own rows delete" on public.records;
create policy "read own or shared" on public.records for select
  using (auth.uid() = user_id or public.can_view(user_id));
create policy "members insert own" on public.records for insert
  with check (auth.uid() = user_id and public.is_member());
create policy "members update own" on public.records for update
  using (auth.uid() = user_id) with check (auth.uid() = user_id and public.is_member());
create policy "delete own" on public.records for delete using (auth.uid() = user_id);

insert into public.members (email, person, name) values
  ('ashtons.autodetail4@gmail.com', 'ashton', 'Ashton'),
  ('ashtonhigar4@gmail.com', 'ashton', 'Ashton')
on conflict (email) do nothing;
insert into public.shares (owner, viewer) values ('katie','ashton'), ('ashton','katie')
on conflict do nothing;
