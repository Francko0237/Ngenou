-- Fix call_rooms SELECT RLS so INSERT ... RETURNING works immediately for the creator,
-- and add server-side notification triggers for call_invite & missed_call.

drop policy if exists call_rooms_select on public.call_rooms;
create policy call_rooms_select on public.call_rooms
  for select to authenticated
  using (
    created_by = (select auth.uid())
    or private.can_access_call_room(id)
  );

drop policy if exists call_rooms_update on public.call_rooms;
create policy call_rooms_update on public.call_rooms
  for update to authenticated
  using (
    created_by = (select auth.uid())
    or private.can_access_call_room(id)
  )
  with check (
    created_by = (select auth.uid())
    or private.can_access_call_room(id)
  );

-- Direct helper to check group membership without nested RLS queries
create or replace function private.notify_call_participant()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_room record;
  v_actor_name text;
  v_title text;
  v_body text;
begin
  select * into v_room from public.call_rooms where id = new.room_id;
  if not found then
    return new;
  end if;

  if tg_op = 'INSERT' and new.status = 'ringing' and new.invited_by is not null and new.user_id <> new.invited_by then
    select coalesce(nullif(trim(username), ''), 'Ngenou')
      into v_actor_name
      from public.profiles
      where id = new.invited_by;
    v_actor_name := coalesce(v_actor_name, 'Ngenou');
    v_title := case
      when v_room.kind = 'group' and nullif(trim(v_room.title), '') is not null then v_room.title
      else v_actor_name
    end;
    v_body := case
      when v_room.call_type = 'video' then v_actor_name || ' vous invite à un appel vidéo.'
      else v_actor_name || ' vous invite à un appel audio.'
    end;

    insert into public.notifications (user_id, actor_id, type, title, body, target_id)
    values (new.user_id, new.invited_by, 'call_invite', v_title, v_body, new.room_id);
  elsif tg_op = 'UPDATE' and old.status = 'ringing' and new.status = 'missed' and new.invited_by is not null and new.user_id <> new.invited_by then
    select coalesce(nullif(trim(username), ''), 'Ngenou')
      into v_actor_name
      from public.profiles
      where id = new.invited_by;
    v_actor_name := coalesce(v_actor_name, 'Ngenou');
    v_title := case
      when v_room.kind = 'group' and nullif(trim(v_room.title), '') is not null then v_room.title
      else v_actor_name
    end;
    v_body := case
      when v_room.call_type = 'video' then 'Appel vidéo manqué de ' || v_actor_name || '.'
      else 'Appel audio manqué de ' || v_actor_name || '.'
    end;

    insert into public.notifications (user_id, actor_id, type, title, body, target_id)
    values (new.user_id, new.invited_by, 'missed_call', v_title, v_body, new.room_id);
  end if;

  return new;
end;
$$;

revoke all on function private.notify_call_participant() from public;

drop trigger if exists trg_call_participants_notify on public.call_participants;
create trigger trg_call_participants_notify
  after insert or update of status on public.call_participants
  for each row execute function private.notify_call_participant();
