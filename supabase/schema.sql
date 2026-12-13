-- VENSUS production-oriented MVP schema. Run once in Supabase SQL Editor.
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text not null,
  display_name text not null default '',
  avatar_url text,
  equipped_plate_id uuid,
  created_at timestamptz not null default now(),
  constraint username_format check (username ~ '^[a-zA-Z0-9_]{3,20}$')
);
create unique index if not exists profiles_username_unique on public.profiles (lower(username));

create table if not exists public.friendships (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  friend_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted','blocked')),
  created_at timestamptz not null default now(),
  check (user_id <> friend_id),
  unique(user_id, friend_id)
);

create unique index if not exists friendships_pair_unique on public.friendships (least(user_id, friend_id), greatest(user_id, friend_id));

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references public.profiles(id) on delete cascade,
  receiver_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 5000),
  created_at timestamptz not null default now(),
  check (sender_id <> receiver_id)
);
create index if not exists messages_pair_created_idx on public.messages(sender_id, receiver_id, created_at desc);

create table if not exists public.plate_inventory (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  plate text not null,
  region text not null,
  rarity text not null check (rarity in ('ОБЫЧНЫЙ','РЕДКИЙ','ЭПИЧЕСКИЙ','ЛЕГЕНДАРНЫЙ')),
  equipped boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.profiles drop constraint if exists profiles_equipped_plate_id_fkey;
alter table public.profiles add constraint profiles_equipped_plate_id_fkey foreign key (equipped_plate_id) references public.plate_inventory(id) on delete set null;

create table if not exists public.push_tokens (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  expo_push_token text not null,
  updated_at timestamptz not null default now()
);

-- Automatically create a profile after signup. Username uniqueness is enforced by PostgreSQL.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles(id, username, display_name)
  values (
    new.id,
    lower(coalesce(new.raw_user_meta_data->>'username', 'user_' || substr(new.id::text,1,8))),
    coalesce(new.raw_user_meta_data->>'display_name','')
  );
  return new;
end; $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute procedure public.handle_new_user();

-- A request can only be accepted by its recipient.
create or replace function public.accept_friend_request(request_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.friendships set status='accepted'
  where id=request_id and friend_id=auth.uid() and status='pending';
  if not found then raise exception 'Friend request not found or not permitted'; end if;
end; $$;

-- Cosmetic, fictional collectible plates only. Result is generated and stored server-side.
create or replace function public.spin_plate()
returns public.plate_inventory language plpgsql security definer set search_path = public as $$
declare
  v_plate text;
  v_region text;
  v_rarity text;
  v_item public.plate_inventory;
  v_roll integer;
  v_letters text[] := array['А','В','Е','К','М','Н','О','Р','С','Т','У','Х'];
  v_digits text;
  v_suffix text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  -- Basic server-side cooldown: one free spin per 15 seconds.
  if exists(select 1 from public.plate_inventory where user_id=auth.uid() and created_at > now()-interval '15 seconds') then
    raise exception 'Подождите 15 секунд перед следующей круткой';
  end if;
  v_roll := floor(random()*100)::integer;
  v_rarity := case when v_roll < 2 then 'ЛЕГЕНДАРНЫЙ' when v_roll < 12 then 'ЭПИЧЕСКИЙ' when v_roll < 42 then 'РЕДКИЙ' else 'ОБЫЧНЫЙ' end;
  v_digits := lpad(floor(random()*1000)::text,3,'0');
  v_suffix := v_letters[1+floor(random()*array_length(v_letters,1))::integer] || v_letters[1+floor(random()*array_length(v_letters,1))::integer];
  v_plate := v_letters[1+floor(random()*array_length(v_letters,1))::integer] || v_digits || v_suffix;
  v_region := (array['000','001','002','050','077','099','178','799'])[1+floor(random()*8)::integer] || ' RUS';
  insert into public.plate_inventory(user_id,plate,region,rarity) values(auth.uid(),v_plate,v_region,v_rarity) returning * into v_item;
  return v_item;
end; $$;

create or replace function public.equip_plate(plate_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists(select 1 from public.plate_inventory where id=plate_id and user_id=auth.uid()) then
    raise exception 'Предмет не найден в вашем инвентаре';
  end if;
  update public.plate_inventory set equipped=(id=plate_id) where user_id=auth.uid();
  update public.profiles set equipped_plate_id=plate_id where id=auth.uid();
end; $$;

alter table public.profiles enable row level security;
alter table public.friendships enable row level security;
alter table public.messages enable row level security;
alter table public.plate_inventory enable row level security;
alter table public.push_tokens enable row level security;

drop policy if exists "profiles are searchable by authenticated users" on public.profiles;
create policy "profiles are searchable by authenticated users" on public.profiles for select to authenticated using (true);
drop policy if exists "users update own profile" on public.profiles;
create policy "users update own profile" on public.profiles for update to authenticated using (auth.uid() = id) with check (auth.uid() = id);

drop policy if exists "users create friend requests" on public.friendships;
create policy "users create friend requests" on public.friendships for insert to authenticated with check (auth.uid() = user_id and status='pending');
drop policy if exists "users see own friendship edges" on public.friendships;
create policy "users see own friendship edges" on public.friendships for select to authenticated using (auth.uid() = user_id or auth.uid() = friend_id);
drop policy if exists "recipient accepts or sender removes friendship" on public.friendships;
create policy "recipient accepts or sender removes friendship" on public.friendships for update to authenticated using (auth.uid() = friend_id) with check (auth.uid() = friend_id);
drop policy if exists "participants delete friendship" on public.friendships;
create policy "participants delete friendship" on public.friendships for delete to authenticated using (auth.uid() = user_id or auth.uid() = friend_id);

drop policy if exists "participants read messages" on public.messages;
create policy "participants read messages" on public.messages for select to authenticated using (auth.uid() = sender_id or auth.uid() = receiver_id);
drop policy if exists "sender creates messages" on public.messages;
create policy "sender creates messages" on public.messages for insert to authenticated with check (
  auth.uid() = sender_id and exists (
    select 1 from public.friendships f where f.status='accepted' and
    ((f.user_id=sender_id and f.friend_id=receiver_id) or (f.user_id=receiver_id and f.friend_id=sender_id))
  )
);

drop policy if exists "users read own plate inventory" on public.plate_inventory;
create policy "users read own plate inventory" on public.plate_inventory for select to authenticated using (auth.uid() = user_id);
-- Inserts/updates are intentionally performed by trusted RPC functions only.

drop policy if exists "users manage own push token" on public.push_tokens;
create policy "users manage own push token" on public.push_tokens for all to authenticated using (auth.uid()=user_id) with check (auth.uid()=user_id);

grant execute on function public.accept_friend_request(uuid) to authenticated;
grant execute on function public.spin_plate() to authenticated;
grant execute on function public.equip_plate(uuid) to authenticated;

-- Realtime delivery for direct messages.
do $$ begin
  alter publication supabase_realtime add table public.messages;
exception when duplicate_object then null;
when undefined_object then null;
end $$;

-- Avatar storage bucket. Uploads are restricted to a folder named with the user's auth UUID.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('avatars','avatars',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=true, file_size_limit=5242880, allowed_mime_types=array['image/jpeg','image/png','image/webp'];
drop policy if exists "Avatar images are public" on storage.objects;
create policy "Avatar images are public" on storage.objects for select using (bucket_id='avatars');
drop policy if exists "Users upload own avatar" on storage.objects;
create policy "Users upload own avatar" on storage.objects for insert to authenticated with check (bucket_id='avatars' and (storage.foldername(name))[1]=auth.uid()::text);
drop policy if exists "Users update own avatar" on storage.objects;
create policy "Users update own avatar" on storage.objects for update to authenticated using (bucket_id='avatars' and (storage.foldername(name))[1]=auth.uid()::text) with check (bucket_id='avatars' and (storage.foldername(name))[1]=auth.uid()::text);
