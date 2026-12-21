begin;

create table if not exists public.workspace_sync_heads (
  owner_id uuid primary key references auth.users(id) on delete cascade,
  revision bigint not null check (revision > 0),
  manifest_path text not null,
  manifest_sha256 text not null check (manifest_sha256 ~ '^[a-f0-9]{64}$'),
  updated_at timestamptz not null default now(),
  constraint workspace_sync_manifest_path check (
    manifest_path = owner_id::text || '/workspace-v3/manifests/' ||
      manifest_sha256 || '.json'
  )
);

alter table public.workspace_sync_heads enable row level security;
revoke all on public.workspace_sync_heads from anon, authenticated;

create or replace function public.read_workspace_sync_head()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  current_head public.workspace_sync_heads%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  select * into current_head
  from public.workspace_sync_heads
  where owner_id = auth.uid();

  if not found then
    return null;
  end if;

  return jsonb_build_object(
    'revision', current_head.revision,
    'manifest_path', current_head.manifest_path,
    'manifest_sha256', current_head.manifest_sha256,
    'updated_at', current_head.updated_at
  );
end;
$$;

create or replace function public.commit_workspace_sync_head(
  p_expected_revision bigint,
  p_manifest_path text,
  p_manifest_sha256 text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  committed public.workspace_sync_heads%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  if p_expected_revision is null or p_expected_revision < 0
    or p_manifest_sha256 !~ '^[a-f0-9]{64}$'
    or p_manifest_path <> (
      auth.uid()::text || '/workspace-v3/manifests/' ||
      p_manifest_sha256 || '.json'
    )
  then
    raise exception 'Invalid workspace sync head' using errcode = '22023';
  end if;

  if p_expected_revision = 0 then
    insert into public.workspace_sync_heads (
      owner_id, revision, manifest_path, manifest_sha256, updated_at
    )
    values (
      auth.uid(), 1, p_manifest_path, p_manifest_sha256, now()
    )
    on conflict (owner_id) do nothing
    returning * into committed;
  else
    update public.workspace_sync_heads
    set revision = revision + 1,
        manifest_path = p_manifest_path,
        manifest_sha256 = p_manifest_sha256,
        updated_at = now()
    where owner_id = auth.uid()
      and revision = p_expected_revision
    returning * into committed;
  end if;

  if not found then
    return null;
  end if;

  return jsonb_build_object(
    'revision', committed.revision,
    'manifest_path', committed.manifest_path,
    'manifest_sha256', committed.manifest_sha256,
    'updated_at', committed.updated_at
  );
end;
$$;

revoke all on function public.read_workspace_sync_head() from public, anon;
revoke all on function public.commit_workspace_sync_head(bigint, text, text)
  from public, anon;
grant execute on function public.read_workspace_sync_head() to authenticated;
grant execute on function public.commit_workspace_sync_head(bigint, text, text)
  to authenticated;

commit;
