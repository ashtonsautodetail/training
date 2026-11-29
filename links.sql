-- Training app: no sign-in. One private link per person. Run once.
create table if not exists public.pdata (
  person text not null, kind text not null, id text not null,
  data jsonb not null, updated_at timestamptz not null default now(),
  primary key (person, kind, id));
create table if not exists public.plinks (
  token text primary key, person text not null unique, name text not null);
alter table public.pdata enable row level security;
alter table public.plinks enable row level security;
revoke all on public.pdata from anon, authenticated;
revoke all on public.plinks from anon, authenticated;

create or replace function public.link_person(tok text) returns text
language sql stable security definer set search_path = public as $$
  select person from plinks where token = tok and length(tok) >= 24
$$;
revoke all on function public.link_person(text) from public, anon, authenticated;

create or replace function public.link_whoami(tok text) returns json
language plpgsql stable security definer set search_path = public as $$
declare me plinks;
begin
  select * into me from plinks where token = tok and length(tok) >= 24;
  if not found then return json_build_object('ok', false); end if;
  return json_build_object('ok', true, 'person', me.person, 'name', me.name,
    'shared', coalesce((select json_agg(json_build_object('person', o.person, 'name', o.name))
      from plinks o join shares s on s.owner = o.person and s.viewer = me.person
      where o.person <> me.person), '[]'::json));
end $$;

create or replace function public.link_load(tok text) returns json
language plpgsql stable security definer set search_path = public as $$
declare p text := link_person(tok);
begin
  if p is null then raise exception 'bad link'; end if;
  return coalesce((select json_agg(json_build_object('person', d.person, 'kind', d.kind, 'id', d.id, 'data', d.data))
    from pdata d where d.person = p
       or d.person in (select owner from shares where viewer = p)), '[]'::json);
end $$;

create or replace function public.link_put(tok text, k text, rid text, d jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare p text := link_person(tok);
begin
  if p is null then raise exception 'bad link'; end if;
  if length(k) > 20 or length(rid) > 80 or pg_column_size(d) > 200000 then raise exception 'too big'; end if;
  insert into pdata(person, kind, id, data, updated_at) values (p, k, rid, d, now())
  on conflict (person, kind, id) do update set data = excluded.data, updated_at = now();
end $$;

create or replace function public.link_del(tok text, k text, rid text) returns void
language plpgsql security definer set search_path = public as $$
declare p text := link_person(tok);
begin
  if p is null then raise exception 'bad link'; end if;
  delete from pdata where person = p and kind = k and id = rid;
end $$;

revoke all on function public.link_whoami(text) from public;
revoke all on function public.link_load(text) from public;
revoke all on function public.link_put(text, text, text, jsonb) from public;
revoke all on function public.link_del(text, text, text) from public;
grant execute on function public.link_whoami(text) to anon, authenticated;
grant execute on function public.link_load(text) to anon, authenticated;
grant execute on function public.link_put(text, text, text, jsonb) to anon, authenticated;
grant execute on function public.link_del(text, text, text) to anon, authenticated;

insert into public.plinks (token, person, name) values
  (encode(extensions.gen_random_bytes(18), 'hex'), 'ashton', 'Ashton'),
  (encode(extensions.gen_random_bytes(18), 'hex'), 'katie', 'Katie'),
  (encode(extensions.gen_random_bytes(18), 'hex'), 'cristian', 'Cristian')
on conflict (person) do nothing;
select person, token from public.plinks order by person;
