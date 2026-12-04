-- Watto! database
--
-- Accounts: every phone signs in with Supabase Anonymous Sign-ins, so there is
-- no sign-up. Each table is private to its owner through row level security.
--
-- Modules: water (water_settings, bottles, water_logs) and vitamins
-- (vitamins, vitamin_logs) never reference each other. Core holds only the
-- profile.
--
-- Stickers and widgets do not sign in. They call two functions instead:
--   log_tap(tag_code)          a sticker was tapped (iPhone Shortcut, Android link)
--   today_status(widget_key)   what the home screen widgets show

create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;


-- ---------------------------------------------------------------- core ----

create table public.profiles (
  id           uuid primary key references auth.users (id) on delete cascade,
  display_name text not null default '' check (char_length(display_name) <= 30),
  widget_key   text not null unique default encode(extensions.gen_random_bytes(16), 'hex'),
  time_zone    text not null default 'UTC',
  onboarded    boolean not null default false,
  created_at   timestamptz not null default now()
);

-- A time zone the database does not know would break "today" for this user.
create function public.check_time_zone() returns trigger
language plpgsql set search_path = '' as $$
begin
  perform now() at time zone new.time_zone;
  return new;
exception when others then
  raise exception 'unknown time zone: %', new.time_zone using errcode = 'check_violation';
end;
$$;

create trigger profiles_time_zone
  before insert or update of time_zone on public.profiles
  for each row execute function public.check_time_zone();


-- --------------------------------------------------------------- water ----

create table public.water_settings (
  user_id uuid primary key references auth.users (id) on delete cascade,
  goal_ml integer not null default 2000
          check (goal_ml between 1000 and 4000 and goal_ml % 250 = 0)  -- 4 to 16 glasses
);

create table public.bottles (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name        text not null check (char_length(btrim(name)) between 1 and 24),
  ml_per_tap  integer not null default 200 check (ml_per_tap between 25 and 1000),
  tag_code    text not null unique check (tag_code ~ '^b-[a-z0-9]{10}$'),
  connected   boolean not null default false,
  created_at  timestamptz not null default now(),
  deleted_at  timestamptz
);
create index bottles_user_idx on public.bottles (user_id);

create table public.water_logs (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users (id) on delete cascade,
  bottle_id  uuid not null references public.bottles (id) on delete cascade,
  amount_ml  integer not null check (amount_ml > 0),
  taken_at   timestamptz not null default now(),
  source     text not null default 'nfc' check (source in ('nfc', 'link', 'app'))
);
create index water_logs_user_time_idx   on public.water_logs (user_id, taken_at desc);
create index water_logs_bottle_time_idx on public.water_logs (bottle_id, taken_at desc);


-- ------------------------------------------------------------ vitamins ----

create table public.vitamins (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name        text not null check (char_length(btrim(name)) between 1 and 24),
  dose_amount numeric(10, 2) not null check (dose_amount > 0),
  dose_unit   text not null
              check (dose_unit in ('mg', 'mcg', 'IU', 'tablet', 'capsule', 'gummy', 'drops', 'ml')),
  times       time[] not null
              check (cardinality(times) between 1 and 3 and array_position(times, null) is null),
  window_min  integer not null default 60 check (window_min in (15, 30, 60, 90, 120)),
  tag_code    text not null unique check (tag_code ~ '^v-[a-z0-9]{10}$'),
  connected   boolean not null default false,
  created_at  timestamptz not null default now(),
  deleted_at  timestamptz
);
create index vitamins_user_idx on public.vitamins (user_id);

create table public.vitamin_logs (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references auth.users (id) on delete cascade,
  vitamin_id  uuid not null references public.vitamins (id) on delete cascade,
  taken_at    timestamptz not null default now(),
  source      text not null default 'nfc' check (source in ('nfc', 'link', 'app'))
);
create index vitamin_logs_user_time_idx    on public.vitamin_logs (user_id, taken_at desc);
create index vitamin_logs_vitamin_time_idx on public.vitamin_logs (vitamin_id, taken_at desc);


-- ------------------------------------------------- limits: 2 + 4 tags ----

-- At most N active (not deleted) rows per user. N is the trigger argument.
create function public.enforce_item_limit() returns trigger
language plpgsql set search_path = '' as $$
declare
  v_limit integer := tg_argv[0]::integer;
  v_count integer;
begin
  if new.deleted_at is null and (tg_op = 'INSERT' or old.deleted_at is not null) then
    execute format(
      'select count(*) from %I.%I where user_id = $1 and deleted_at is null and id <> $2',
      tg_table_schema, tg_table_name)
      into v_count using new.user_id, new.id;
    if v_count >= v_limit then
      raise exception 'You can have at most % active % per person.', v_limit, tg_table_name
        using errcode = 'check_violation';
    end if;
  end if;
  return new;
end;
$$;

create trigger bottles_limit before insert or update of deleted_at on public.bottles
  for each row execute function public.enforce_item_limit(2);
create trigger vitamins_limit before insert or update of deleted_at on public.vitamins
  for each row execute function public.enforce_item_limit(4);


-- ----------------------------------------- new account => profile rows ----

create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id) values (new.id) on conflict do nothing;
  insert into public.water_settings (user_id) values (new.id) on conflict do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();


-- ------------------------------------------------ row level security ----
-- Anonymous users get the "authenticated" role, so every policy is for
-- authenticated and checks ownership. The anon role (no session) gets nothing.

alter table public.profiles       enable row level security;
alter table public.water_settings enable row level security;
alter table public.bottles        enable row level security;
alter table public.water_logs     enable row level security;
alter table public.vitamins       enable row level security;
alter table public.vitamin_logs   enable row level security;

create policy "own profile: read"   on public.profiles for select to authenticated
  using (id = (select auth.uid()));
create policy "own profile: update" on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy "own water settings: read"   on public.water_settings for select to authenticated
  using (user_id = (select auth.uid()));
create policy "own water settings: update" on public.water_settings for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy "own bottles" on public.bottles for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy "own vitamins" on public.vitamins for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- Logs are written only by log_tap(). People can read them and undo (delete) their own.
create policy "own water logs: read"     on public.water_logs for select to authenticated
  using (user_id = (select auth.uid()));
create policy "own water logs: delete"   on public.water_logs for delete to authenticated
  using (user_id = (select auth.uid()));
create policy "own vitamin logs: read"   on public.vitamin_logs for select to authenticated
  using (user_id = (select auth.uid()));
create policy "own vitamin logs: delete" on public.vitamin_logs for delete to authenticated
  using (user_id = (select auth.uid()));

-- Column rules on top of the row rules: the widget key, ids and owners are fixed.
revoke insert, update on public.profiles from anon, authenticated;
grant update (display_name, time_zone, onboarded) on public.profiles to authenticated;

revoke insert, update on public.water_settings from anon, authenticated;
grant update (goal_ml) on public.water_settings to authenticated;

revoke insert, update on public.water_logs, public.vitamin_logs from anon, authenticated;

revoke update on public.bottles, public.vitamins from anon, authenticated;
grant update (name, ml_per_tap, connected, deleted_at) on public.bottles to authenticated;
grant update (name, dose_amount, dose_unit, times, window_min, connected, deleted_at)
  on public.vitamins to authenticated;


-- ------------------------------------------------- sticker tap: log_tap ----
-- Called without a session by the iPhone Shortcut or the Android tag link.
-- The tag code is the secret: 10 random characters, so it can't be guessed.

create function public.log_tap(p_tag text, p_source text default 'nfc')
returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_bottle public.bottles%rowtype;
  v_vit    public.vitamins%rowtype;
  v_tz     text;
  v_id     uuid;
  v_at     timestamptz := now();
  v_today  integer;
begin
  if p_source is null or p_source not in ('nfc', 'link', 'app') then
    p_source := 'nfc';
  end if;

  if p_tag like 'b-%' then
    select * into v_bottle from public.bottles where tag_code = p_tag and deleted_at is null;
    if found then
      -- A phone can read the same sticker twice in a row. Ignore repeats within 15 seconds.
      if exists (select 1 from public.water_logs
                 where bottle_id = v_bottle.id and taken_at > v_at - interval '15 seconds') then
        return jsonb_build_object('ok', false, 'reason', 'duplicate', 'name', v_bottle.name);
      end if;
      insert into public.water_logs (user_id, bottle_id, amount_ml, taken_at, source)
        values (v_bottle.user_id, v_bottle.id, v_bottle.ml_per_tap, v_at, p_source)
        returning id into v_id;
      update public.bottles set connected = true where id = v_bottle.id and not connected;
      return jsonb_build_object('ok', true, 'kind', 'water', 'id', v_id, 'item_id', v_bottle.id,
        'name', v_bottle.name, 'amount_ml', v_bottle.ml_per_tap, 'taken_at', v_at);
    end if;

  elsif p_tag like 'v-%' then
    select * into v_vit from public.vitamins where tag_code = p_tag and deleted_at is null;
    if found then
      if exists (select 1 from public.vitamin_logs
                 where vitamin_id = v_vit.id and taken_at > v_at - interval '15 seconds') then
        return jsonb_build_object('ok', false, 'reason', 'duplicate', 'name', v_vit.name);
      end if;
      insert into public.vitamin_logs (user_id, vitamin_id, taken_at, source)
        values (v_vit.user_id, v_vit.id, v_at, p_source)
        returning id into v_id;
      update public.vitamins set connected = true where id = v_vit.id and not connected;
      select time_zone into v_tz from public.profiles where id = v_vit.user_id;
      select count(*) into v_today from public.vitamin_logs
        where vitamin_id = v_vit.id
          and (taken_at at time zone coalesce(v_tz, 'UTC'))::date = (v_at at time zone coalesce(v_tz, 'UTC'))::date;
      return jsonb_build_object('ok', true, 'kind', 'vitamin', 'id', v_id, 'item_id', v_vit.id,
        'name', v_vit.name, 'taken_at', v_at,
        'doses_today', v_today, 'doses_per_day', cardinality(v_vit.times),
        'extra', v_today > cardinality(v_vit.times));
    end if;
  end if;

  return jsonb_build_object('ok', false, 'reason', 'unknown_tag');
end;
$$;

revoke all on function public.log_tap(text, text) from public;
grant execute on function public.log_tap(text, text) to anon, authenticated;


-- -------------------------------------------- widgets: today_status ----
-- Called without a session by the Scriptable widgets, with the person's widget key.
-- p_module is 'water' or 'vitamins', so each widget only reads its own module.

create function public.today_status(p_key text, p_module text)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid   uuid;
  v_tz    text;
  v_today date;
  v_now   integer;  -- minutes since local midnight
  v_goal  integer;
  v_ml    integer;
  v_items jsonb;
begin
  select id, time_zone into v_uid, v_tz from public.profiles where widget_key = p_key;
  if v_uid is null then
    return jsonb_build_object('ok', false, 'reason', 'unknown_key');
  end if;
  v_today := (now() at time zone v_tz)::date;
  v_now   := extract(epoch from (now() at time zone v_tz)::time)::integer / 60;

  if p_module = 'water' then
    select goal_ml into v_goal from public.water_settings where user_id = v_uid;
    select coalesce(sum(amount_ml), 0) into v_ml from public.water_logs
      where user_id = v_uid and (taken_at at time zone v_tz)::date = v_today;
    return jsonb_build_object('ok', true, 'module', 'water',
      'has_items', exists (select 1 from public.bottles where user_id = v_uid and deleted_at is null),
      'glasses', (round(v_ml / 125.0) / 2)::numeric(5, 1), 'goal_glasses', v_goal / 250,
      'ml', v_ml, 'goal_ml', v_goal, 'done', v_ml >= v_goal);

  elsif p_module = 'vitamins' then
    select coalesce(jsonb_agg(jsonb_build_object(
             'name', s.name, 'doses', s.doses, 'taken', s.taken,
             'overdue', s.taken < s.due) order by s.created_at), '[]'::jsonb)
      into v_items
      from (
        select v.name, v.created_at, cardinality(v.times) as doses,
               (select count(*)::integer from public.vitamin_logs l
                 where l.vitamin_id = v.id and (l.taken_at at time zone v_tz)::date = v_today) as taken,
               (select count(*)::integer from unnest(v.times) as t(at)
                 where extract(epoch from t.at)::integer / 60 + v.window_min < v_now) as due
          from public.vitamins v
         where v.user_id = v_uid and v.deleted_at is null
      ) s;
    return jsonb_build_object('ok', true, 'module', 'vitamins',
      'has_items', jsonb_array_length(v_items) > 0,
      'items', v_items,
      'done', not exists (select 1 from jsonb_array_elements(v_items) e
                          where (e ->> 'taken')::integer < (e ->> 'doses')::integer));
  end if;

  return jsonb_build_object('ok', false, 'reason', 'unknown_module');
end;
$$;

revoke all on function public.today_status(text, text) from public;
grant execute on function public.today_status(text, text) to anon, authenticated;

-- Helper functions are internal.
revoke all on function public.enforce_item_limit() from public, anon, authenticated;
revoke all on function public.handle_new_user()    from public, anon, authenticated;
revoke all on function public.check_time_zone()    from public, anon, authenticated;
