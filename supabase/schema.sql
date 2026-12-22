-- Let the light in: windows, and the panes friends paint in them.
-- Nobody touches the tables directly. The site can only call the functions below, and
-- words are returned by one of them alone: read_window, which asks for the owner's key.

create table if not exists public.windows (
  id         text primary key,
  name       text not null check (char_length(name) between 1 and 24),
  light      smallint not null default 0 check (light between 0 and 2),
  key_hash   bytea not null,
  created_at timestamptz not null default now()
);
create index if not exists windows_created_at on public.windows (created_at);

create table if not exists public.panes (
  id         uuid primary key default gen_random_uuid(),
  window_id  text not null references public.windows (id) on delete cascade,
  strokes    jsonb not null,
  words      text not null check (char_length(words) between 1 and 240),
  author     text not null default '' check (char_length(author) <= 24),
  created_at timestamptz not null default clock_timestamp()
);
create index if not exists panes_window on public.panes (window_id, created_at);

alter table public.windows enable row level security;
alter table public.panes   enable row level security;
revoke all on public.windows, public.panes from public, anon, authenticated;

-- Is this the owner's key?
create or replace function public.holds_key(p_window text, p_key text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.windows w
    where w.id = p_window and w.key_hash = sha256(convert_to(coalesce(p_key, ''), 'UTF8')));
$$;

create or replace function public.open_window(p_name text, p_light int default 0) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare v_id text; v_key text; v_name text := btrim(coalesce(p_name, ''));
begin
  if char_length(v_name) not between 1 and 24 then raise exception 'bad_name'; end if;
  -- a simple brake against robots filling the database
  if (select count(*) from public.windows where created_at > now() - interval '1 hour') >= 120 then raise exception 'busy'; end if;
  v_id  := left(replace(gen_random_uuid()::text, '-', ''), 12);
  v_key := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  insert into public.windows (id, name, light, key_hash)
    values (v_id, v_name, greatest(0, least(2, coalesce(p_light, 0))), sha256(convert_to(v_key, 'UTF8')));
  return json_build_object('id', v_id, 'key', v_key);
end $$;

-- What a friend sees: the paintings, never the words nor who wrote them.
create or replace function public.see_window(p_window text) returns json
language sql stable security definer set search_path = '' as $$
  select json_build_object('id', w.id, 'name', w.name, 'light', w.light, 'panes',
    coalesce((select json_agg(json_build_object('i', p.id, 's', p.strokes) order by p.created_at, p.id)
              from public.panes p where p.window_id = w.id), '[]'::json))
  from public.windows w where w.id = p_window;
$$;

-- What the owner sees.
create or replace function public.read_window(p_window text, p_key text) returns json
language sql stable security definer set search_path = '' as $$
  select json_build_object('id', w.id, 'name', w.name, 'light', w.light, 'panes',
    coalesce((select json_agg(json_build_object('i', p.id, 's', p.strokes, 't', p.words, 'f', p.author) order by p.created_at, p.id)
              from public.panes p where p.window_id = w.id), '[]'::json))
  from public.windows w where w.id = p_window and public.holds_key(p_window, p_key);
$$;

create or replace function public.add_pane(p_window text, p_strokes jsonb, p_words text, p_author text default '') returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare v_id uuid; v_words text := btrim(coalesce(p_words, '')); v_author text := btrim(coalesce(p_author, ''));
begin
  if char_length(v_words) not between 1 and 240 or char_length(v_author) > 24 then raise exception 'bad_words'; end if;
  if p_strokes is null or jsonb_typeof(p_strokes) <> 'array' or octet_length(p_strokes::text) > 100000 then raise exception 'bad_strokes'; end if;
  perform 1 from public.windows where id = p_window for update; -- two friends at the same second take turns
  if not found then raise exception 'no_window'; end if;
  if (select count(*) from public.panes where window_id = p_window) >= 24 then raise exception 'full'; end if;
  insert into public.panes (window_id, strokes, words, author) values (p_window, p_strokes, v_words, v_author) returning id into v_id;
  return v_id;
end $$;

create or replace function public.remove_pane(p_window text, p_key text, p_pane uuid) returns boolean
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.holds_key(p_window, p_key) then return false; end if;
  delete from public.panes where id = p_pane and window_id = p_window;
  return found;
end $$;

create or replace function public.set_light(p_window text, p_key text, p_light int) returns boolean
language plpgsql volatile security definer set search_path = '' as $$
begin
  if p_light is null or p_light not between 0 and 2 or not public.holds_key(p_window, p_key) then return false; end if;
  update public.windows set light = p_light where id = p_window;
  return found;
end $$;

-- Erases the window and everything in it, for good.
create or replace function public.close_window(p_window text, p_key text) returns boolean
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not public.holds_key(p_window, p_key) then return false; end if;
  delete from public.windows where id = p_window;
  return found;
end $$;

revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function
  public.open_window(text, int), public.see_window(text), public.read_window(text, text),
  public.add_pane(text, jsonb, text, text), public.remove_pane(text, text, uuid),
  public.set_light(text, text, int), public.close_window(text, text)
to anon;
