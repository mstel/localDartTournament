create extension if not exists pgcrypto with schema extensions;
create extension if not exists pg_cron with schema pg_catalog;

create table if not exists public.live_publications (
  publication_id uuid primary key,
  owner_user_id uuid not null references auth.users(id) on delete cascade,
  tournament_id text not null,
  payload jsonb not null,
  revocation_token_hash bytea not null,
  expires_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists live_publications_expiry_idx
  on public.live_publications (expires_at);

alter table public.live_publications enable row level security;
revoke all on table public.live_publications from anon, authenticated;

create or replace function public.publish_live_tournament(
  p_publication_id uuid,
  p_tournament_id text,
  p_payload jsonb,
  p_revocation_token text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor_id uuid := auth.uid();
  token_hash bytea;
  saved boolean := false;
begin
  if actor_id is null then
    raise exception 'An authenticated operator is required';
  end if;
  if p_tournament_id is null or length(p_tournament_id) not between 1 and 128 then
    raise exception 'Invalid tournament ID';
  end if;
  if p_revocation_token is null or length(p_revocation_token) not between 32 and 128 then
    raise exception 'Invalid revocation capability';
  end if;
  if p_payload is null
     or jsonb_typeof(p_payload) <> 'object'
     or p_payload->>'tournamentId' is distinct from p_tournament_id
     or p_payload->>'generatedAt' is null
     or pg_catalog.octet_length(p_payload::text) > 262144 then
    raise exception 'Invalid or oversized live payload';
  end if;

  token_hash := extensions.digest(
    pg_catalog.convert_to(p_revocation_token, 'UTF8'),
    'sha256'
  );

  insert into public.live_publications (
    publication_id,
    owner_user_id,
    tournament_id,
    payload,
    revocation_token_hash,
    expires_at,
    updated_at
  )
  values (
    p_publication_id,
    actor_id,
    p_tournament_id,
    p_payload,
    token_hash,
    now() + interval '2 hours',
    now()
  )
  on conflict (publication_id) do update
  set payload = excluded.payload,
      revocation_token_hash = excluded.revocation_token_hash,
      expires_at = excluded.expires_at,
      updated_at = excluded.updated_at
  where public.live_publications.owner_user_id = actor_id
    and public.live_publications.tournament_id = p_tournament_id
  returning true into saved;

  if not saved then
    raise exception 'Publication ID is already owned by another tournament or account';
  end if;
  return true;
end;
$$;

create or replace function public.read_live_tournament(p_publication_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  result jsonb;
begin
  delete from public.live_publications
  where publication_id = p_publication_id
    and expires_at <= now();

  select payload into result
  from public.live_publications
  where publication_id = p_publication_id
    and expires_at > now();
  return result;
end;
$$;

create or replace function public.revoke_live_tournament(
  p_publication_id uuid,
  p_revocation_token text default null
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  actor_id uuid := auth.uid();
  revoked boolean := false;
begin
  delete from public.live_publications
  where publication_id = p_publication_id
    and (
      owner_user_id = actor_id
      or (
        p_revocation_token is not null
        and revocation_token_hash = extensions.digest(
          pg_catalog.convert_to(p_revocation_token, 'UTF8'),
          'sha256'
        )
      )
    )
  returning true into revoked;

  if revoked then
    return true;
  end if;

  return not exists (
    select 1
    from public.live_publications
    where publication_id = p_publication_id
  );
end;
$$;

revoke all on function public.publish_live_tournament(uuid, text, jsonb, text)
  from public;
revoke all on function public.read_live_tournament(uuid) from public;
revoke all on function public.revoke_live_tournament(uuid, text) from public;

grant execute on function public.publish_live_tournament(uuid, text, jsonb, text)
  to authenticated;
grant execute on function public.read_live_tournament(uuid)
  to anon, authenticated;
grant execute on function public.revoke_live_tournament(uuid, text)
  to anon, authenticated;

do $$
declare
  scheduled_job record;
begin
  for scheduled_job in
    select jobid
    from cron.job
    where jobname = 'delete-expired-live-tournament-publications'
  loop
    perform cron.unschedule(scheduled_job.jobid);
  end loop;

  perform cron.schedule(
    'delete-expired-live-tournament-publications',
    '*/5 * * * *',
    'delete from public.live_publications where expires_at <= now()'
  );
end;
$$;
