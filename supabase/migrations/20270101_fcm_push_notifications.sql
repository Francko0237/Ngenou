-- FCM Push Notifications: device_tokens table, pg_net extension, and server triggers
create extension if not exists pg_net with schema extensions;

create table if not exists public.device_tokens (
  token text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  platform text not null check (platform in ('android', 'ios', 'windows', 'linux', 'web')),
  updated_at timestamptz not null default now()
);

create index if not exists idx_device_tokens_user_id on public.device_tokens (user_id);

drop trigger if exists trg_device_tokens_updated_at on public.device_tokens;
create trigger trg_device_tokens_updated_at
  before update on public.device_tokens
  for each row execute function public.set_updated_at();

alter table public.device_tokens enable row level security;
grant select, insert, update, delete on public.device_tokens to authenticated;

drop policy if exists device_tokens_select on public.device_tokens;
create policy device_tokens_select on public.device_tokens
  for select to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists device_tokens_insert on public.device_tokens;
create policy device_tokens_insert on public.device_tokens
  for insert to authenticated
  with check (user_id = (select auth.uid()));

drop policy if exists device_tokens_update on public.device_tokens;
create policy device_tokens_update on public.device_tokens
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

drop policy if exists device_tokens_delete on public.device_tokens;
create policy device_tokens_delete on public.device_tokens
  for delete to authenticated
  using (user_id = (select auth.uid()));

-- Internal non-blocking dispatcher to Edge Function `send-push`.
-- The Edge Function re-reads & validates the actual row using service_role.
create or replace function private.dispatch_push(p_payload jsonb)
returns void
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  perform net.http_post(
    url := 'https://qfthojymggrpdxfhhzii.supabase.co/functions/v1/send-push',
    headers := jsonb_build_object('Content-Type', 'application/json'),
    body := p_payload,
    timeout_milliseconds := 3000
  );
exception when others then
  -- Never block database writes if push dispatch fails
  null;
end;
$$;

revoke all on function private.dispatch_push(jsonb) from public;

-- 1. Direct messages
create or replace function private.trg_push_direct_message()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if coalesce(new.is_deleted, false) = false and new.message_type <> 'call_log' then
    perform private.dispatch_push(jsonb_build_object(
      'table', 'direct_messages',
      'id', new.id
    ));
  end if;
  return new;
end;
$$;

revoke all on function private.trg_push_direct_message() from public;
drop trigger if exists trg_push_direct_message on public.direct_messages;
create trigger trg_push_direct_message
  after insert on public.direct_messages
  for each row execute function private.trg_push_direct_message();

-- 2. Group messages
create or replace function private.trg_push_group_message()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if coalesce(new.is_deleted, false) = false and new.message_type <> 'call_log' then
    perform private.dispatch_push(jsonb_build_object(
      'table', 'group_messages',
      'id', new.id
    ));
  end if;
  return new;
end;
$$;

revoke all on function private.trg_push_group_message() from public;
drop trigger if exists trg_push_group_message on public.group_messages;
create trigger trg_push_group_message
  after insert on public.group_messages
  for each row execute function private.trg_push_group_message();

-- 3. Notifications (friend requests, comments, likes, updates, missed calls, etc.)
create or replace function private.trg_push_notification()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- direct_message and call_invite are pushed directly by their source tables (no duplicates)
  if new.type not in ('direct_message', 'call_invite') and coalesce(new.is_read, false) = false then
    perform private.dispatch_push(jsonb_build_object(
      'table', 'notifications',
      'id', new.id
    ));
  end if;
  return new;
end;
$$;

revoke all on function private.trg_push_notification() from public;
drop trigger if exists trg_push_notification on public.notifications;
create trigger trg_push_notification
  after insert on public.notifications
  for each row execute function private.trg_push_notification();

-- 4. Incoming calls (high-priority data push to wake locked devices)
create or replace function private.trg_push_call_ringing()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status = 'ringing' and new.invited_by is not null and new.user_id <> new.invited_by then
    perform private.dispatch_push(jsonb_build_object(
      'table', 'call_participants',
      'room_id', new.room_id,
      'user_id', new.user_id
    ));
  end if;
  return new;
end;
$$;

revoke all on function private.trg_push_call_ringing() from public;
drop trigger if exists trg_push_call_ringing on public.call_participants;
create trigger trg_push_call_ringing
  after insert on public.call_participants
  for each row execute function private.trg_push_call_ringing();
