-- Audio & Video Calls for Direct Chats, Groups, and 1-to-1 Call Escalation
create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;

create table if not exists public.call_rooms (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('direct', 'group')),
  call_type text not null check (call_type in ('audio', 'video')),
  group_id uuid null references public.groups(id) on delete cascade,
  title text null,
  created_by uuid not null references auth.users(id) on delete cascade,
  status text not null default 'ringing' check (status in ('ringing', 'active', 'ended')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  ended_at timestamptz null
);

create table if not exists public.call_participants (
  room_id uuid not null references public.call_rooms(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  invited_by uuid null references auth.users(id) on delete set null,
  status text not null default 'ringing' check (status in ('ringing', 'joined', 'declined', 'missed', 'left')),
  is_muted boolean not null default false,
  is_video_off boolean not null default false,
  joined_at timestamptz null,
  left_at timestamptz null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (room_id, user_id)
);

create index if not exists idx_call_rooms_group_status
  on public.call_rooms (group_id, status)
  where group_id is not null and status <> 'ended';

create index if not exists idx_call_participants_user_status
  on public.call_participants (user_id, status);

create index if not exists idx_call_participants_room_status
  on public.call_participants (room_id, status);

drop trigger if exists trg_call_rooms_updated_at on public.call_rooms;
create trigger trg_call_rooms_updated_at
  before update on public.call_rooms
  for each row execute function public.set_updated_at();

drop trigger if exists trg_call_participants_updated_at on public.call_participants;
create trigger trg_call_participants_updated_at
  before update on public.call_participants
  for each row execute function public.set_updated_at();

-- Helper in private schema (avoids RLS recursion between call_rooms & call_participants)
create or replace function private.can_access_call_room(p_room_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select auth.uid() is not null and exists (
    select 1
    from public.call_rooms r
    where r.id = p_room_id
      and (
        r.created_by = auth.uid()
        or exists (
          select 1
          from public.call_participants cp
          where cp.room_id = r.id
            and cp.user_id = auth.uid()
        )
        or (
          r.group_id is not null
          and exists (
            select 1
            from public.group_members gm
            where gm.group_id = r.group_id
              and gm.user_id = auth.uid()
              and gm.status in ('active', 'muted')
          )
        )
      )
  );
$$;

revoke all on function private.can_access_call_room(uuid) from public;
grant execute on function private.can_access_call_room(uuid) to authenticated;

-- RLS
alter table public.call_rooms enable row level security;
alter table public.call_participants enable row level security;

grant select, insert, update on public.call_rooms to authenticated;
grant select, insert, update on public.call_participants to authenticated;

-- call_rooms policies
drop policy if exists call_rooms_select on public.call_rooms;
create policy call_rooms_select on public.call_rooms
  for select to authenticated
  using (private.can_access_call_room(id));

drop policy if exists call_rooms_insert on public.call_rooms;
create policy call_rooms_insert on public.call_rooms
  for insert to authenticated
  with check (
    created_by = (select auth.uid())
    and (
      group_id is null
      or exists (
        select 1
        from public.group_members gm
        where gm.group_id = call_rooms.group_id
          and gm.user_id = (select auth.uid())
          and gm.status in ('active', 'muted')
      )
    )
  );

drop policy if exists call_rooms_update on public.call_rooms;
create policy call_rooms_update on public.call_rooms
  for update to authenticated
  using (private.can_access_call_room(id))
  with check (private.can_access_call_room(id));

-- call_participants policies
drop policy if exists call_participants_select on public.call_participants;
create policy call_participants_select on public.call_participants
  for select to authenticated
  using (private.can_access_call_room(room_id));

drop policy if exists call_participants_insert on public.call_participants;
create policy call_participants_insert on public.call_participants
  for insert to authenticated
  with check (
    private.can_access_call_room(room_id)
    and (
      user_id = (select auth.uid())
      or invited_by = (select auth.uid())
    )
  );

drop policy if exists call_participants_update on public.call_participants;
create policy call_participants_update on public.call_participants
  for update to authenticated
  using (
    user_id = (select auth.uid())
    or private.can_access_call_room(room_id)
  )
  with check (
    user_id = (select auth.uid())
    or private.can_access_call_room(room_id)
  );

-- Allow call notifications in public.notifications
alter table public.notifications drop constraint if exists notifications_type_check;
alter table public.notifications add constraint notifications_type_check
  check (
    type = any (array[
      'friend_request'::text,
      'friend_accepted'::text,
      'post_comment'::text,
      'post_reaction'::text,
      'new_course'::text,
      'teacher_approved'::text,
      'direct_message'::text,
      'content_report'::text,
      'teacher_revoked'::text,
      'teacher_request_pending'::text,
      'teacher_rejected'::text,
      'parent_linked'::text,
      'parent_unlinked'::text,
      'course_shared'::text,
      'subject_request'::text,
      'subject_request_approved'::text,
      'subject_request_rejected'::text,
      'app_update'::text,
      'new_release'::text,
      'call_invite'::text,
      'missed_call'::text
    ])
  );

-- Enable Realtime on call tables
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'call_rooms'
  ) then
    alter publication supabase_realtime add table public.call_rooms;
  end if;
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'call_participants'
  ) then
    alter publication supabase_realtime add table public.call_participants;
  end if;
end $$;
