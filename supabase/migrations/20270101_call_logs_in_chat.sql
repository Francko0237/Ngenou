-- Allow 'call_log' messages in direct_messages & group_messages
-- and automatically log missed / declined calls right inside the chat!

alter table public.direct_messages drop constraint if exists direct_messages_message_type_check;
alter table public.direct_messages add constraint direct_messages_message_type_check
  check (message_type = any (array['text'::text, 'image'::text, 'document'::text, 'audio'::text, 'voice'::text, 'call_log'::text]));

alter table public.group_messages drop constraint if exists group_messages_message_type_check;
alter table public.group_messages add constraint group_messages_message_type_check
  check (message_type = any (array['text'::text, 'image'::text, 'document'::text, 'audio'::text, 'voice'::text, 'call_log'::text]));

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
  v_log_body text;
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

  elsif tg_op = 'UPDATE' and old.status = 'ringing' and new.status in ('missed', 'declined') and new.invited_by is not null and new.user_id <> new.invited_by then
    select coalesce(nullif(trim(username), ''), 'Ngenou')
      into v_actor_name
      from public.profiles
      where id = new.invited_by;
    v_actor_name := coalesce(v_actor_name, 'Ngenou');
    v_title := case
      when v_room.kind = 'group' and nullif(trim(v_room.title), '') is not null then v_room.title
      else v_actor_name
    end;

    if new.status = 'missed' then
      v_body := case
        when v_room.call_type = 'video' then 'Appel vidéo manqué de ' || v_actor_name || '.'
        else 'Appel audio manqué de ' || v_actor_name || '.'
      end;
      insert into public.notifications (user_id, actor_id, type, title, body, target_id)
      values (new.user_id, new.invited_by, 'missed_call', v_title, v_body, new.room_id);
    end if;

    -- Log directly inside the chat thread (direct or group)
    v_log_body := case
      when new.status = 'missed' and v_room.call_type = 'video' then 'Appel vidéo manqué'
      when new.status = 'missed' then 'Appel audio manqué'
      when v_room.call_type = 'video' then 'Appel vidéo refusé'
      else 'Appel audio refusé'
    end;

    if v_room.group_id is null then
      insert into public.direct_messages (sender_id, recipient_id, body, message_type)
      values (new.invited_by, new.user_id, v_log_body, 'call_log');
    else
      -- Avoid flooding group chat: insert at most 1 call_log per room per status
      if not exists (
        select 1 from public.group_messages gm
        where gm.group_id = v_room.group_id
          and gm.message_type = 'call_log'
          and gm.media_name = new.room_id::text
      ) then
        insert into public.group_messages (group_id, sender_id, body, message_type, media_name)
        values (v_room.group_id, new.invited_by, v_log_body, 'call_log', new.room_id::text);
      end if;
    end if;
  end if;

  return new;
end;
$$;

revoke all on function private.notify_call_participant() from public;
