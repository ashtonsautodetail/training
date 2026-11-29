-- Run once in the Supabase SQL editor.
create table if not exists public.records (
  id text not null,
  kind text not null,
  data jsonb not null,
  updated_at timestamptz not null default now(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  primary key (user_id, kind, id)
);
alter table public.records enable row level security;
create policy "own rows read"   on public.records for select using (auth.uid() = user_id);
create policy "own rows insert" on public.records for insert with check (auth.uid() = user_id);
create policy "own rows update" on public.records for update using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy "own rows delete" on public.records for delete using (auth.uid() = user_id);
create index if not exists records_user_kind on public.records (user_id, kind);
