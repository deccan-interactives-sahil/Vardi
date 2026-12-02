-- Apply inside the project-owned Supabase PostgreSQL database.
begin;
create schema if not exists vardi_private;
revoke all on schema vardi_private from public;
grant usage on schema vardi_private to authenticated;

create table public.editor_roles (
  account uuid primary key references auth.users(id) on delete cascade,
  role text not null check (role in ('editor','reviewer','admin'))
);
alter table public.editor_roles enable row level security;
revoke all on public.editor_roles from anon, authenticated;

create function vardi_private.role() returns text
language sql stable security definer set search_path = ''
as $$ select role from public.editor_roles where account = auth.uid() $$;
revoke all on function vardi_private.role() from public;
grant execute on function vardi_private.role() to authenticated;

create table public.content_revisions (
  entry_id uuid not null,
  revision integer not null check (revision > 0),
  family text not null check (family in ('question_set','exam_pattern','notice','physical_rule','current_affairs','exercise','announcement')),
  title text not null check (char_length(title) between 1 and 180),
  source_url text check (source_url ~ '^https://'),
  state text not null default 'draft' check (state in ('draft','review','approved','published','archived')),
  scheduled_at timestamptz,
  payload jsonb not null check (jsonb_typeof(payload) = 'object'),
  created_by uuid not null default auth.uid() references auth.users(id),
  changed_at timestamptz not null default now(),
  primary key (entry_id,revision)
);
create index content_publication on public.content_revisions (family, scheduled_at desc)
  where state = 'published';
alter table public.content_revisions enable row level security;
create policy published_content on public.content_revisions for select to anon,authenticated
  using (state='published' and coalesce(scheduled_at,now())<=now());
create policy staff_content on public.content_revisions for select to authenticated
  using (vardi_private.role() is not null);
create policy create_draft on public.content_revisions for insert to authenticated
  with check (vardi_private.role() in ('editor','reviewer','admin') and state='draft' and created_by=auth.uid());
grant select on public.content_revisions to anon,authenticated;
grant insert on public.content_revisions to authenticated;
revoke update,delete on public.content_revisions from anon,authenticated;

create table vardi_private.content_audit (
  audit_id bigint generated always as identity primary key,
  entry_id uuid not null,
  revision integer not null,
  actor uuid,
  before_state text,
  after_state text not null,
  at timestamptz not null default now()
);
revoke all on vardi_private.content_audit from anon,authenticated;

create function public.transition_content(entry uuid, version integer, target text)
returns text language plpgsql security definer set search_path = '' as $$
declare previous text;
declare staff text := vardi_private.role();
declare author uuid;
begin
  if staff is null then raise exception 'Staff role required' using errcode = '42501'; end if;
  select state,created_by into previous,author from public.content_revisions
    where entry_id=entry and revision=version for update;
  if previous is null then raise exception 'Revision not found'; end if;
  if not (
    (previous='draft' and target='review' and (author=auth.uid() or staff='admin')) or
    (previous='review' and target in ('approved','draft') and staff in ('reviewer','admin') and author<>auth.uid()) or
    (previous='approved' and target='published' and staff in ('reviewer','admin') and author<>auth.uid()) or
    (previous='published' and target='archived' and staff='admin')
  ) then raise exception 'Invalid transition for this role' using errcode = '42501'; end if;
  update public.content_revisions set state=target,changed_at=now() where entry_id=entry and revision=version;
  insert into vardi_private.content_audit(entry_id,revision,actor,before_state,after_state)
    values (entry,version,auth.uid(),previous,target);
  return target;
end $$;
revoke all on function public.transition_content(uuid,integer,text) from public;
grant execute on function public.transition_content(uuid,integer,text) to authenticated;

-- The mobile app is local-first. A future account sync adapter can use these
-- owner-scoped records without granting public or editor access to training data.
create table public.candidate_sync (
  owner uuid not null default auth.uid() references auth.users(id) on delete cascade,
  record_id text not null check(length(record_id) <= 250),
  revision bigint not null check(revision > 0),
  payload jsonb,
  deleted boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key(owner,record_id),
  check ((deleted and payload is null) or (not deleted and jsonb_typeof(payload)='object'))
);
alter table public.candidate_sync enable row level security;
create policy own_sync on public.candidate_sync for all to authenticated
  using (owner=auth.uid()) with check (owner=auth.uid());
grant select,insert,update,delete on public.candidate_sync to authenticated;
commit;
