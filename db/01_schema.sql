-- เกมส่งชื่อคำ v1: ทุกอย่างอยู่ใน schema "wordgame" ซึ่งไม่เปิดให้หน้าเว็บอ่านตรง ๆ
-- หน้าเว็บเรียกได้เฉพาะฟังก์ชัน public.wg_* เท่านั้น
create schema if not exists wordgame;
revoke all on schema wordgame from public;

create table wordgame.questions (
  id int generated always as identity primary key,
  category text not null,
  body text not null unique,
  active boolean not null default true,
  version int not null default 1 -- มาพร้อมคลังเวอร์ชันไหน
);

-- คลังคำตอบ + สถิติสะสมทุกเกม (times = จำนวนครั้งที่ผู้เล่นจริงตอบแล้วผ่าน เริ่มที่ 0)
create table wordgame.answers (
  id bigint generated always as identity primary key,
  question_id int not null references wordgame.questions(id) on delete cascade,
  label text not null,
  seeded boolean not null default false,
  times int not null default 0,
  approvals int not null default 0 -- จำนวนรอบที่คนตั้งคำถามโหวตให้ผ่าน (นับข้อละ 1)
);
create index on wordgame.answers(question_id);

-- คำเรียกอื่นของคำตอบเดียวกัน เช่น กันแดด = ครีมกันแดด
create table wordgame.aliases (
  question_id int not null references wordgame.questions(id) on delete cascade,
  norm text not null,
  answer_id bigint not null references wordgame.answers(id) on delete cascade,
  primary key (question_id, norm)
);
create index on wordgame.aliases(answer_id);

create table wordgame.rooms (
  id uuid primary key default gen_random_uuid(),
  code text not null,
  phase text not null default 'lobby'
    check (phase in ('lobby','picking','answering','judging','result','ended','closed')),
  rounds int not null check (rounds between 1 and 30), -- 1 รอบ = ทุกคนได้เลือกคำถามครบคนละข้อ
  round_no int not null default 0,
  game_no int not null default 1,
  host_asks boolean not null default false, -- เลิกใช้แล้ว (เคยมีโหมดเจ้าของห้องถามคนเดียว)
  owner_id uuid, -- คนสร้างห้อง (host_id อาจเปลี่ยนชั่วคราวเมื่อเจ้าของห้องหลุด)
  host_id uuid,
  picker_id uuid,
  round_id uuid,
  choices int[],
  phase_at timestamptz not null default now(),
  deadline timestamptz,
  notice text,
  v int not null default 1,
  active_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);
create unique index rooms_open_code on wordgame.rooms(code) where phase <> 'closed';

create table wordgame.players (
  id uuid primary key default gen_random_uuid(),
  token uuid not null unique default gen_random_uuid(),
  room_id uuid not null references wordgame.rooms(id) on delete cascade,
  name text not null,
  seat int not null,
  color smallint check (color between 0 and 11), -- สีตัวละคร ถ้ายังไม่เลือกหน้าเว็บใช้สีตามลำดับที่นั่ง
  turn int not null default 0,
  asked_round int not null default 0, -- รอบล่าสุดที่ได้เลือกคำถามแล้ว
  score int not null default 0,
  has_left boolean not null default false,
  seen_at timestamptz not null default now()
);
create index on wordgame.players(room_id);

create table wordgame.rounds (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references wordgame.rooms(id) on delete cascade,
  game_no int not null,
  round_no int not null,
  picker_id uuid not null references wordgame.players(id) on delete cascade,
  question_id int not null references wordgame.questions(id),
  created_at timestamptz not null default now()
);
create index on wordgame.rounds(room_id);
create index on wordgame.rounds(picker_id);
create index on wordgame.rounds(question_id);

create table wordgame.submissions (
  id uuid primary key default gen_random_uuid(),
  round_id uuid not null references wordgame.rounds(id) on delete cascade,
  player_id uuid not null references wordgame.players(id) on delete cascade,
  body text not null,
  ok boolean,
  answer_id bigint references wordgame.answers(id) on delete set null,
  label text,
  tier int,
  pct numeric,
  sample int,
  base int not null default 0,
  bonus int not null default 0,
  points int not null default 0,
  yes int not null default 0, -- ผลโหวตของคำนี้
  no int not null default 0,
  unique (round_id, player_id)
);
create index on wordgame.submissions(player_id);
create index on wordgame.submissions(answer_id);

-- ใครส่งใบโหวตของข้อนี้แล้ว และกดคำไหนว่าอย่างไร (key มาจาก round_words)
create table wordgame.ballots (
  round_id uuid not null references wordgame.rounds(id) on delete cascade,
  player_id uuid not null references wordgame.players(id) on delete cascade,
  primary key (round_id, player_id)
);
create index on wordgame.ballots(player_id);
create table wordgame.votes (
  round_id uuid not null references wordgame.rounds(id) on delete cascade,
  key text not null,
  player_id uuid not null references wordgame.players(id) on delete cascade,
  ok boolean not null,
  primary key (round_id, key, player_id)
);
create index on wordgame.votes(player_id);
-- ห้องที่คนเยอะ: ใครได้ตรวจคำไหน ถ้าข้อนั้นไม่มีแถวในนี้เลย แปลว่าทุกคนตรวจทุกคำ
create table wordgame.checks (
  round_id uuid not null references wordgame.rounds(id) on delete cascade,
  key text not null,
  player_id uuid not null references wordgame.players(id) on delete cascade,
  primary key (round_id, key, player_id)
);
create index on wordgame.checks(player_id);

alter table wordgame.questions enable row level security;
alter table wordgame.answers enable row level security;
alter table wordgame.aliases enable row level security;
alter table wordgame.rooms enable row level security;
alter table wordgame.players enable row level security;
alter table wordgame.rounds enable row level security;
alter table wordgame.submissions enable row level security;
alter table wordgame.ballots enable row level security;
alter table wordgame.votes enable row level security;
alter table wordgame.checks enable row level security;

create function wordgame.norm(t text) returns text language sql immutable set search_path = '' as $$
  select regexp_replace(lower(coalesce(t,'')), '[\s!-/:-@\[-`{-~\u200b-\u200d\ufeff]', '', 'g')
$$;

create function wordgame.is_on(p wordgame.players) returns boolean language sql stable set search_path = '' as $$
  select not p.has_left and p.seen_at > now() - interval '40 seconds'
$$;

-- คำที่ให้ผ่านไว้ก่อน (โหวตไม่ผ่านได้): คำในคลังเดิม หรือคำใหม่ที่เคยถูกโหวตให้ผ่านมาแล้ว 3 ข้อ
create function wordgame.trusted(a wordgame.answers) returns boolean language sql immutable set search_path = '' as $$
  select coalesce(a.seeded or a.approvals >= 3, false)
$$;

create function wordgame.pick_choices(r uuid) returns int[] language sql volatile set search_path = '' as $$
  select array(
    select q.id from wordgame.questions q where q.active
    order by exists(select 1 from wordgame.rounds d where d.room_id = r and d.question_id = q.id), random()
    limit 5)
$$;

-- หาผู้เล่นและล็อกห้องไว้ก่อนแก้ไข
create function wordgame.enter(p_token uuid) returns wordgame.players language plpgsql set search_path = '' as $$
declare p wordgame.players;
begin
  select * into p from wordgame.players where token = p_token and not has_left;
  if p.id is null then raise exception 'WG_GONE'; end if;
  perform 1 from wordgame.rooms where id = p.room_id and phase <> 'closed' for update;
  if not found then raise exception 'WG_GONE'; end if;
  update wordgame.players set seen_at = now() where id = p.id returning * into p;
  return p;
end $$;

create function wordgame.set_phase(r uuid, ph text, secs int) returns void language sql set search_path = '' as $$
  update wordgame.rooms set phase = ph, phase_at = now(), active_at = now(), v = v + 1,
    deadline = case when secs is null then null else now() + make_interval(secs => secs) end
  where id = r
$$;

-- ส่งตาให้คนถัดไปตามลำดับที่สุ่มไว้ ขึ้นรอบใหม่เมื่อทุกคนที่อยู่ได้เลือกคำถามครบแล้ว
create function wordgame.next_turn(r uuid, bump boolean) returns void language plpgsql set search_path = '' as $$
declare m wordgame.rooms; cur int; nxt uuid;
begin
  select * into m from wordgame.rooms where id = r;
  select turn into cur from wordgame.players where id = m.picker_id;
  select p.id into nxt from wordgame.players p
    where p.room_id = r and wordgame.is_on(p) and p.asked_round < m.round_no
    order by (p.turn <= coalesce(cur, 0)), p.turn limit 1;
  -- ถ้าไม่มีใครออนไลน์เลยให้ค้างรอบเดิมไว้
  bump := nxt is null and exists(select 1 from wordgame.players p where p.room_id = r and wordgame.is_on(p));
  if bump and m.round_no >= m.rounds then
    perform wordgame.set_phase(r, 'ended', null);
    return;
  end if;
  if nxt is null then
    select p.id into nxt from wordgame.players p
      where p.room_id = r and not p.has_left
      order by wordgame.is_on(p) desc, (p.id = m.picker_id), (p.turn <= coalesce(cur, 0)), p.turn limit 1;
  end if;
  if nxt is null then
    perform wordgame.set_phase(r, 'closed', null);
    return;
  end if;
  update wordgame.rooms set picker_id = nxt, round_no = round_no + bump::int,
    round_id = null, choices = wordgame.pick_choices(r) where id = r;
  update wordgame.players set asked_round = m.round_no + bump::int where id = nxt;
  perform wordgame.set_phase(r, 'picking', 60);
end $$;

create function wordgame.begin_round(r uuid, q int) returns void language plpgsql set search_path = '' as $$
declare rid uuid;
begin
  insert into wordgame.rounds(room_id, game_no, round_no, picker_id, question_id)
    select id, game_no, round_no, picker_id, q from wordgame.rooms where id = r returning id into rid;
  update wordgame.rooms set round_id = rid, notice = null where id = r;
  perform wordgame.set_phase(r, 'answering', 30);
end $$;

-- คำตอบของข้อนี้ คำเดียวกันได้ key เดียวกัน
create function wordgame.round_words(rid uuid) returns table(id uuid, player_id uuid, body text, key text, auto boolean)
language sql stable set search_path = '' as $$
  select s.id, s.player_id, s.body, coalesce(l.answer_id::text, 'n' || wordgame.norm(s.body)), coalesce(wordgame.trusted(x), false)
  from wordgame.rounds d
    join wordgame.submissions s on s.round_id = d.id
    left join wordgame.aliases l on l.question_id = d.question_id and l.norm = wordgame.norm(s.body)
    left join wordgame.answers x on x.id = l.answer_id
  where d.id = rid
$$;

-- ห้องที่อยู่เกิน 8 คน แบ่งคำให้ช่วยกันตรวจ: คำละ 5 คน ไม่มีเจ้าของคำ และแต่ละคนได้จำนวนคำใกล้เคียงกัน
create function wordgame.share_words(r uuid, rid uuid) returns boolean language plpgsql set search_path = '' as $$
declare w record;
begin
  if (select count(*) from wordgame.players p where p.room_id = r and wordgame.is_on(p)) <= 8 then return false; end if;
  for w in select x.key, array_agg(x.player_id) own from wordgame.round_words(rid) x group by x.key order by count(*) desc, random() loop
    insert into wordgame.checks(round_id, key, player_id)
      select rid, w.key, p.id from wordgame.players p
        left join lateral (select count(*) k from wordgame.checks c where c.round_id = rid and c.player_id = p.id) l on true
      where p.room_id = r and wordgame.is_on(p) and p.id <> all(w.own)
      order by l.k, random() limit 5;
  end loop;
  return true;
end $$;

-- ข้อนี้ผู้เล่นคนนี้ได้ตรวจคำนี้ไหม
create function wordgame.may_check(rid uuid, k text, pid uuid) returns boolean language sql stable set search_path = '' as $$
  select exists(select 1 from wordgame.checks c where c.round_id = rid and c.key = k and c.player_id = pid)
    or not exists(select 1 from wordgame.checks c where c.round_id = rid)
$$;

create function wordgame.close_answers(r uuid) returns void language plpgsql set search_path = '' as $$
declare rid uuid; n int;
begin
  select round_id into rid from wordgame.rooms where id = r;
  if not exists(select 1 from wordgame.submissions where round_id = rid) then
    perform wordgame.set_phase(r, 'result', 25);
    return;
  end if;
  -- ยิ่งมีคำให้ตรวจเยอะยิ่งให้เวลานาน ถ้าไม่มีคำใหม่เลยให้ครึ่งเดียว ห้องใหญ่แบ่งกันตรวจแล้วเหลือคนละราว 5 คำ
  if wordgame.share_words(r, rid) then n := 5;
  else select count(*) into n from wordgame.players p where p.room_id = r and wordgame.is_on(p); end if;
  perform wordgame.set_phase(r, 'judging', case
    when exists(select 1 from wordgame.round_words(rid) w where not w.auto) then 22 + 2 * n else 16 + n end);
end $$;

-- นับโหวตแล้วคิดคะแนน
--   คำใหม่: ผ่านเมื่อเสียงผ่านไม่น้อยกว่าเสียงไม่ผ่าน (เสมอกันให้ผ่าน)
--   คำในคลัง: ผ่านไว้ก่อน ตกเมื่อเกินครึ่งของคนที่ได้ตรวจคำนั้นและส่งใบโหวตกดไม่ผ่าน
--   เจ้าของคำไม่มีสิทธิ์โหวตคำตัวเอง
create function wordgame.finish_vote(r uuid) returns void language plpgsql set search_path = '' as $$
declare rid uuid; g jsonb;
begin
  select round_id into rid from wordgame.rooms where id = r;
  with w as materialized (select * from wordgame.round_words(rid)),
  k as (select w.key, bool_or(w.auto) auto, array_agg(w.id) ids, array_agg(w.player_id) own from w group by w.key),
  t as (select k.*,
      (select count(*) from wordgame.votes v where v.round_id = rid and v.key = k.key and v.ok)::int y,
      (select count(*) from wordgame.votes v where v.round_id = rid and v.key = k.key and not v.ok)::int n,
      (select count(*) from wordgame.ballots b where b.round_id = rid and b.player_id <> all(k.own) and wordgame.may_check(rid, k.key, b.player_id))::int b from k),
  c as (select t.ids, t.n, case when t.auto then t.b - t.n else t.y end y,
      case when t.auto then t.n * 2 <= t.b else t.y >= t.n end ok from t),
  u as (update wordgame.submissions s set yes = c.y, no = c.n from c where s.id = any(c.ids))
  select jsonb_agg(jsonb_build_object('ids', to_jsonb(c.ids), 'ok', c.ok)) into g from c;
  perform wordgame.score_round(r, coalesce(g, '[]'));
end $$;

-- เดินเกมต่อเมื่อหมดเวลาหรือมีคนหลุด (ต้องล็อกห้องแล้ว)
create function wordgame.tick(r uuid) returns void language plpgsql set search_path = '' as $$
declare m wordgame.rooms; pk wordgame.players; h wordgame.players; nh uuid; own uuid[];
begin
  select * into m from wordgame.rooms where id = r;
  if m.phase = 'closed' then return; end if;
  select * into h from wordgame.players where id = m.host_id;
  if h.id is null or not wordgame.is_on(h) then
    select p.id into nh from wordgame.players p where p.room_id = r and wordgame.is_on(p) order by p.seat limit 1;
    if nh is not null then update wordgame.rooms set host_id = nh, v = v + 1 where id = r; end if;
  end if;
  if m.phase in ('lobby','ended') then return; end if;
  select * into pk from wordgame.players where id = m.picker_id;

  if m.phase = 'judging' then
    -- จบโหวตเมื่อหมดเวลา หรือทุกคนที่อยู่และมีคำให้โหวตส่งครบแล้ว
    -- (ถ้าทุกคำตอบเป็นคำเดียวกันหมด เจ้าของคำไม่มีอะไรให้โหวต)
    select case when count(distinct w.key) = 1 then array_agg(w.player_id) else '{}' end into own from wordgame.round_words(m.round_id) w;
    if now() > m.deadline + interval '2 seconds' or not exists(select 1 from wordgame.players p
        where p.room_id = r and wordgame.is_on(p) and p.id <> all(own)
          and (not exists(select 1 from wordgame.checks c where c.round_id = m.round_id)
            or exists(select 1 from wordgame.checks c where c.round_id = m.round_id and c.player_id = p.id))
          and not exists(select 1 from wordgame.ballots b where b.round_id = m.round_id and b.player_id = p.id)) then
      perform wordgame.finish_vote(r);
    end if;
  elsif m.phase = 'picking' and not wordgame.is_on(pk) then
    -- ยังไม่ได้ถาม ถ้ากลับมาทันในรอบนี้จะได้ถาม
    update wordgame.players set asked_round = m.round_no - 1 where id = pk.id;
    update wordgame.rooms set notice = pk.name || ' หลุดไป เลยส่งตาให้คนถัดไป' where id = r;
    perform wordgame.next_turn(r, false);
  elsif m.phase = 'picking' and now() > m.deadline then
    perform wordgame.begin_round(r, m.choices[1]);
  elsif m.phase = 'answering' and (now() > m.deadline + interval '2 seconds' or (
      exists(select 1 from wordgame.submissions where round_id = m.round_id) and not exists(
        select 1 from wordgame.players p where p.room_id = r and wordgame.is_on(p)
          and not exists(select 1 from wordgame.submissions s where s.round_id = m.round_id and s.player_id = p.id)))) then
    perform wordgame.close_answers(r);
  elsif m.phase = 'result' and now() > m.deadline then
    update wordgame.rooms set notice = null where id = r;
    perform wordgame.next_turn(r, true);
  end if;
end $$;

create function wordgame.clean_name(t text) returns text language plpgsql immutable set search_path = '' as $$
declare n text := btrim(regexp_replace(coalesce(t,''), '\s+', ' ', 'g'));
begin
  if n = '' then raise exception 'WG:ใส่ชื่อผู้เล่นก่อนนะ'; end if;
  if char_length(n) > 16 then raise exception 'WG:ชื่อยาวได้ไม่เกิน 16 ตัวอักษร'; end if;
  return n;
end $$;

create function public.wg_create(p_name text, p_rounds int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare n text := wordgame.clean_name(p_name); c text; r uuid; p wordgame.players;
begin
  if p_rounds is null or p_rounds not between 1 and 10 then raise exception 'WG:เลือกได้ 1 ถึง 10 รอบ'; end if;
  update wordgame.rooms set phase = 'closed' where phase <> 'closed' and active_at < now() - interval '6 hours';
  for i in 1..40 loop
    c := (1000 + floor(random() * 9000))::int::text;
    begin
      insert into wordgame.rooms(code, rounds) values (c, p_rounds) returning id into r;
      exit;
    exception when unique_violation then r := null;
    end;
  end loop;
  if r is null then raise exception 'WG:ห้องเต็มชั่วคราว ลองใหม่อีกครั้ง'; end if;
  insert into wordgame.players(room_id, name, seat) values (r, n, 1) returning * into p;
  update wordgame.rooms set host_id = p.id, owner_id = p.id where id = r;
  return jsonb_build_object('token', p.token, 'code', c);
end $$;

-- สำหรับหน้าเว็บรุ่นเก่าที่ยังเปิดค้างอยู่ (เคยเลือกให้เจ้าของห้องถามคนเดียวได้)
create function public.wg_create(p_name text, p_rounds int, p_host_asks boolean) returns jsonb
language sql security definer set search_path = '' as $$ select public.wg_create(p_name, least(p_rounds, 10)) $$;

create function public.wg_join(p_code text, p_name text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare n text := wordgame.clean_name(p_name); m wordgame.rooms; p wordgame.players; cnt int; mx int; mt int;
begin
  select * into m from wordgame.rooms where code = btrim(p_code) and phase <> 'closed' for update;
  if m.id is null then raise exception 'WG:ไม่พบห้องเลขนี้ ลองเช็กเลขอีกครั้ง'; end if;
  select count(*) filter (where not has_left), coalesce(max(seat),0), coalesce(max(turn),0) into cnt, mx, mt
    from wordgame.players where room_id = m.id;
  if cnt >= 50 then raise exception 'WG:ห้องนี้เต็มแล้ว (50 คน)'; end if;
  if exists(select 1 from wordgame.players where room_id = m.id and not has_left and lower(name) = lower(n)) then
    raise exception 'WG:มีคนใช้ชื่อนี้ในห้องแล้ว ลองชื่ออื่น'; end if;
  insert into wordgame.players(room_id, name, seat, turn) values (m.id, n, mx + 1, mt + 1) returning * into p;
  update wordgame.rooms set v = v + 1, active_at = now() where id = m.id;
  return jsonb_build_object('token', p.token, 'code', m.code);
end $$;

create function public.wg_color(p_token uuid, p_color int) returns void
language plpgsql security definer set search_path = '' as $$
declare p wordgame.players := wordgame.enter(p_token);
begin
  if p_color is null or p_color not between 0 and 11 then raise exception 'WG:ไม่มีสีนี้'; end if;
  if p.color is not distinct from p_color then return; end if;
  update wordgame.players set color = p_color where id = p.id;
  update wordgame.rooms set v = v + 1 where id = p.room_id;
end $$;

create function public.wg_leave(p_token uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare p wordgame.players := wordgame.enter(p_token);
begin
  update wordgame.players set has_left = true where id = p.id;
  update wordgame.rooms set v = v + 1 where id = p.room_id;
  if not exists(select 1 from wordgame.players where room_id = p.room_id and not has_left) then
    update wordgame.rooms set phase = 'closed' where id = p.room_id;
  else
    perform wordgame.tick(p.room_id);
  end if;
end $$;

create function public.wg_start(p_token uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare p wordgame.players := wordgame.enter(p_token); m wordgame.rooms;
begin
  select * into m from wordgame.rooms where id = p.room_id;
  if m.phase not in ('lobby','ended') then return; end if;
  if m.host_id is distinct from p.id then raise exception 'WG:ให้เจ้าของห้องเป็นคนกดเริ่ม'; end if;
  if (select count(*) from wordgame.players x where x.room_id = m.id and wordgame.is_on(x)) < 2 then
    raise exception 'WG:ต้องมีอย่างน้อย 2 คนถึงเริ่มได้'; end if;
  update wordgame.players x set score = 0, asked_round = 0, turn = o.n
    from (select id, row_number() over (order by random()) n from wordgame.players where room_id = m.id) o where o.id = x.id;
  update wordgame.rooms set round_no = 0, picker_id = null, notice = null,
    game_no = game_no + (m.phase = 'ended')::int where id = m.id;
  perform wordgame.next_turn(m.id, true);
end $$;

create function public.wg_reroll(p_token uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare p wordgame.players := wordgame.enter(p_token);
begin
  update wordgame.rooms set choices = wordgame.pick_choices(id), v = v + 1
    where id = p.room_id and phase = 'picking' and picker_id = p.id;
end $$;

-- คลังคำถามทั้งหมดสำหรับช่องค้นหา (used = ห้องนี้ถามไปแล้ว)
create function public.wg_questions(p_token uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare p wordgame.players;
begin
  select * into p from wordgame.players where token = p_token and not has_left;
  if p.id is null then raise exception 'WG_GONE'; end if;
  return (select jsonb_agg(jsonb_build_object('id', q.id, 'body', q.body, 'cat', q.category,
      'used', exists(select 1 from wordgame.rounds d where d.room_id = p.room_id and d.question_id = q.id)) order by q.id)
    from wordgame.questions q where q.active);
end $$;

create function public.wg_pick(p_token uuid, p_question int) returns void
language plpgsql security definer set search_path = '' as $$
declare p wordgame.players := wordgame.enter(p_token); m wordgame.rooms;
begin
  select * into m from wordgame.rooms where id = p.room_id;
  if m.phase <> 'picking' or m.picker_id <> p.id then return; end if;
  if not exists(select 1 from wordgame.questions where id = p_question and active) then raise exception 'WG:ไม่พบคำถามนี้ในคลัง'; end if;
  perform wordgame.begin_round(m.id, p_question);
end $$;

create function public.wg_answer(p_token uuid, p_text text) returns void
language plpgsql security definer set search_path = '' as $$
declare p wordgame.players := wordgame.enter(p_token); m wordgame.rooms;
  t text := btrim(regexp_replace(coalesce(p_text,''), '\s+', ' ', 'g'));
begin
  select * into m from wordgame.rooms where id = p.room_id;
  if m.phase <> 'answering' or now() > m.deadline + interval '2 seconds' then raise exception 'WG:หมดเวลาแล้ว'; end if;
  if wordgame.norm(t) = '' then raise exception 'WG:พิมพ์คำตอบก่อนนะ'; end if;
  if char_length(t) > 40 then raise exception 'WG:คำตอบยาวได้ไม่เกิน 40 ตัวอักษร'; end if;
  insert into wordgame.submissions(round_id, player_id, body) values (m.round_id, p.id, t) on conflict do nothing;
  update wordgame.rooms set v = v + 1 where id = m.id;
  perform wordgame.tick(m.id);
end $$;

-- ปิดผลตรวจและคิดคะแนนของรอบปัจจุบัน
-- p_groups: [{"ids": ["..."], "ok": true}] คำตอบที่อยู่กลุ่มเดียวกันนับเป็นคำเดียวกัน
create function wordgame.score_round(r uuid, p_groups jsonb) returns void language plpgsql set search_path = '' as $$
declare m wordgame.rooms; q int; g jsonb;
  a wordgame.answers; lbl text; total int; pool int; cnt int; approved int; t int; b int; bn int; pc numeric;
begin
  select * into m from wordgame.rooms where id = r;
  select question_id into q from wordgame.rounds where id = m.round_id;

  -- 1) ผูกแต่ละกลุ่มเข้ากับคำในคลัง ถ้าไม่มีให้เพิ่มคำใหม่
  for g in select * from jsonb_array_elements(p_groups) loop
    if (g->>'ok')::boolean is false then -- โหวตไม่ผ่านได้ทุกคำ รวมถึงคำในคลัง
      update wordgame.submissions s set ok = false
        where s.round_id = m.round_id and s.ok is null and s.id::text in (select jsonb_array_elements_text(g->'ids'));
    end if;
    continue when (g->>'ok')::boolean is not true;
    select x.* into a from wordgame.submissions s
      join wordgame.aliases l on l.question_id = q and l.norm = wordgame.norm(s.body)
      join wordgame.answers x on x.id = l.answer_id
      where s.round_id = m.round_id and s.ok is null and s.id::text in (select jsonb_array_elements_text(g->'ids'))
      order by wordgame.trusted(x) desc, x.times desc, x.id limit 1;
    if a.id is null then
      select s.body into lbl from wordgame.submissions s
        where s.round_id = m.round_id and s.ok is null and s.id::text in (select jsonb_array_elements_text(g->'ids'))
        order by s.id limit 1;
      continue when lbl is null;
      insert into wordgame.answers(question_id, label) values (q, lbl) returning * into a;
      insert into wordgame.aliases values (q, wordgame.norm(lbl), a.id);
    end if;
    update wordgame.submissions s set ok = true, answer_id = a.id, label = a.label
      where s.round_id = m.round_id and s.ok is null and s.id::text in (select jsonb_array_elements_text(g->'ids'));
  end loop;
  update wordgame.answers set approvals = approvals + 1
    where not seeded and id in (select answer_id from wordgame.submissions where round_id = m.round_id and ok and yes > no);
  -- คำในคลังที่ไม่ถูกโหวตตก ผ่านให้เลย
  update wordgame.submissions s set ok = true, answer_id = x.id, label = x.label
    from wordgame.aliases l join wordgame.answers x on x.id = l.answer_id
    where s.round_id = m.round_id and s.ok is null and l.question_id = q and l.norm = wordgame.norm(s.body) and wordgame.trusted(x);
  update wordgame.submissions set ok = false where round_id = m.round_id and ok is null;
  update wordgame.answers x set times = x.times + c.n
    from (select answer_id, count(*) n from wordgame.submissions where round_id = m.round_id and ok group by 1) c
    where x.id = c.answer_id;

  -- 2) คิดคะแนน: ตอบถูกได้ 10 + โบนัสตาม % ของคนที่เคยตอบคำนี้ + ไม่ซ้ำใครในห้องอีก 5
  --    สมมติว่าคำในคลังเคยถูกตอบมาแล้วเท่า ๆ กัน รวมกันไม่เกิน 16 ครั้ง % จะได้ไม่แกว่งตอนข้อมูลยังน้อย ไม่ว่าคลังจะใหญ่แค่ไหน
  select coalesce(sum(times),0), count(*) filter (where seeded) into total, pool from wordgame.answers where question_id = q;
  select count(*) into approved from wordgame.submissions where round_id = m.round_id and ok;
  for a in select x.* from wordgame.answers x
      where x.id in (select answer_id from wordgame.submissions where round_id = m.round_id and ok) loop
    select count(*) into cnt from wordgame.submissions where round_id = m.round_id and answer_id = a.id;
    pc := round(100.0 * (a.times + case when a.seeded then least(1, 16.0 / pool) else 0 end) / (total + least(pool, 16)), 1);
    t := case when pc >= 40 then 1 when pc >= 20 then 2 when pc >= 10 then 3 when pc >= 5 then 4 when pc >= 2 then 5 else 6 end;
    b := (array[0,5,10,20,35,50])[t];
    bn := case when cnt = 1 and approved > 1 then 5 else 0 end;
    update wordgame.submissions set tier = t, pct = pc, sample = total, base = b, bonus = bn, points = 10 + b + bn
      where round_id = m.round_id and answer_id = a.id;
  end loop;
  update wordgame.players x set score = x.score + s.points
    from wordgame.submissions s where s.round_id = m.round_id and s.player_id = x.id;
  perform wordgame.set_phase(m.id, 'result', 25);
end $$;

-- p_votes: [{"key": "...", "ok": true}] คำที่ไม่ได้กดไม่ต้องส่ง ส่งได้คนละครั้งต่อข้อ
create function public.wg_vote(p_token uuid, p_round uuid, p_votes jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare p wordgame.players := wordgame.enter(p_token); m wordgame.rooms;
begin
  select * into m from wordgame.rooms where id = p.room_id;
  if m.phase <> 'judging' or m.round_id is distinct from p_round then return; end if;
  if jsonb_typeof(p_votes) is distinct from 'array' or jsonb_array_length(p_votes) > 50 then
    raise exception 'WG:ข้อมูลโหวตไม่ถูกต้อง'; end if;
  insert into wordgame.ballots values (m.round_id, p.id) on conflict do nothing;
  if not found then return; end if;
  insert into wordgame.votes(round_id, key, player_id, ok)
    select m.round_id, k.key, p.id, (v->>'ok')::boolean
    from jsonb_array_elements(p_votes) v
      join (select w.key from wordgame.round_words(m.round_id) w group by w.key having p.id <> all(array_agg(w.player_id))) k on k.key = v->>'key'
    where jsonb_typeof(v->'ok') = 'boolean' and wordgame.may_check(m.round_id, k.key, p.id)
    on conflict do nothing;
  update wordgame.rooms set v = v + 1 where id = m.id;
  perform wordgame.tick(m.id);
end $$;

-- หน้าเว็บรุ่นเก่าที่เปิดค้างไว้: ไม่มีการตรวจคนเดียวแล้ว
create function public.wg_judge(p_token uuid, p_groups jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  raise exception 'WG:เกมมีรุ่นใหม่ รีเฟรชหน้าเว็บก่อนนะ';
end $$;

create function public.wg_next(p_token uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare p wordgame.players := wordgame.enter(p_token); m wordgame.rooms;
begin
  select * into m from wordgame.rooms where id = p.room_id;
  if m.phase <> 'result' or p.id not in (m.host_id, m.picker_id) then return; end if;
  update wordgame.rooms set notice = null where id = m.id;
  perform wordgame.next_turn(m.id, true);
end $$;

-- เจ้าของห้องจบเกมก่อนครบรอบได้ ตอนที่เฉลยข้อนั้นแล้ว
create function public.wg_end(p_token uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare p wordgame.players := wordgame.enter(p_token);
begin
  if exists(select 1 from wordgame.rooms where id = p.room_id and phase = 'result' and host_id = p.id) then
    perform wordgame.set_phase(p.room_id, 'ended', null);
  end if;
end $$;

create function public.wg_state(p_token uuid, p_v int default 0) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare p wordgame.players; m wordgame.rooms; o jsonb; q wordgame.questions; done int; todo int;
begin
  select * into p from wordgame.players where token = p_token and not has_left;
  if p.id is null then raise exception 'WG_GONE'; end if;
  if p.seen_at < now() - interval '5 seconds' then
    update wordgame.players set seen_at = now() where id = p.id;
  end if;
  -- ถ้ามีคนอื่นล็อกห้องอยู่ไม่ต้องรอ คนนั้นหรือรอบถามถัดไปจะเดินเกมให้เอง
  perform 1 from wordgame.rooms where id = p.room_id for update skip locked;
  if found then perform wordgame.tick(p.room_id); end if;
  select * into m from wordgame.rooms where id = p.room_id;
  if m.phase = 'closed' then raise exception 'WG_GONE'; end if;
  if m.v = p_v then return jsonb_build_object('v', m.v, 'same', true); end if;

  -- ข้อที่เท่าไรของรอบนี้ และเหลืออีกกี่คนที่ยังไม่ได้เลือก
  select count(*) filter (where x.asked_round = m.round_no), count(*) filter (where x.asked_round < m.round_no and wordgame.is_on(x))
    into done, todo from wordgame.players x where x.room_id = m.id;

  o := jsonb_build_object('turn', done, 'turns', done + todo, 'last', todo = 0 and m.round_no >= m.rounds, 'v', m.v, 'code', m.code, 'phase', m.phase, 'round', m.round_no, 'rounds', m.rounds,
    'rid', coalesce(m.round_id::text, m.game_no || '-' || m.round_no || '-' || coalesce(m.picker_id::text,'')),
    'span_ms', (extract(epoch from m.deadline - m.phase_at) * 1000)::int, 'left_ms', greatest(0, extract(epoch from m.deadline - now()) * 1000)::int, 'notice', m.notice,
    'me', p.id, 'host', m.host_id, 'picker', m.picker_id,
    'players', (select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'seat', x.seat, 'color', x.color, 'score', x.score,
        'on', wordgame.is_on(x), 'gone', x.has_left,
        'sent', case when m.phase = 'judging' then exists(select 1 from wordgame.ballots b where b.round_id = m.round_id and b.player_id = x.id)
          else exists(select 1 from wordgame.submissions s where s.round_id = m.round_id and s.player_id = x.id) end) order by x.seat)
      from wordgame.players x where x.room_id = m.id
        and (not x.has_left or (m.phase in ('result','ended') and x.score > 0))));

  if m.phase = 'picking' and m.picker_id = p.id then
    o := o || jsonb_build_object('choices', (select jsonb_agg(jsonb_build_object('id', y.id, 'body', y.body, 'cat', y.category) order by c.n)
      from unnest(m.choices) with ordinality c(id, n) join wordgame.questions y on y.id = c.id));
  end if;
  if m.phase in ('answering','judging','result') then
    select y.* into q from wordgame.rounds d join wordgame.questions y on y.id = d.question_id where d.id = m.round_id;
    o := o || jsonb_build_object('question', q.body, 'cat', q.category);
  end if;
  if m.phase = 'answering' then
    o := o || jsonb_build_object('mine', (select body from wordgame.submissions where round_id = m.round_id and player_id = p.id));
  elsif m.phase = 'judging' then -- ไม่ส่งชื่อเจ้าของคำตอบ จะได้โหวตที่คำ ไม่ใช่ที่คน
    o := o || jsonb_build_object('answers', (select jsonb_agg(jsonb_build_object('key', k.key, 'texts', k.texts, 'n', k.n, 'auto', k.auto, 'mine', k.mine, 'check', not k.mine and wordgame.may_check(m.round_id, k.key, p.id))
        order by k.auto, md5(k.key || m.round_id::text)) from (
      select w.key, to_jsonb(array_agg(distinct w.body)) texts, count(*) n, bool_or(w.auto) auto, bool_or(w.player_id = p.id) mine
      from wordgame.round_words(m.round_id) w group by w.key) k));
  elsif m.phase = 'result' then
    o := o || jsonb_build_object('results', (select coalesce(jsonb_agg(jsonb_build_object('player', s.player_id, 'text', s.body,
        'ok', s.ok, 'label', s.label, 'tier', s.tier, 'pct', s.pct, 'sample', s.sample, 'bonus', s.bonus, 'points', s.points, 'yes', s.yes, 'no', s.no)
        order by s.points, s.id), '[]'::jsonb) from wordgame.submissions s where s.round_id = m.round_id));
  elsif m.phase = 'ended' then
    o := o || jsonb_build_object('best', (select jsonb_build_object('name', x.name, 'label', s.body, 'question', y.body, 'points', s.points, 'tier', s.tier)
      from wordgame.submissions s join wordgame.rounds d on d.id = s.round_id join wordgame.players x on x.id = s.player_id
      join wordgame.questions y on y.id = d.question_id
      where d.room_id = m.id and d.game_no = m.game_no and s.ok order by s.points desc, s.pct, s.id limit 1));
  end if;
  return o;
end $$;

-- ---------- แจ้งผู้เล่นหรือคำไม่เหมาะสมในห้อง ----------
-- เก็บชื่อและคำ ณ ตอนแจ้งไว้ให้ผู้ดูแลดู หน้าเว็บอ่านตารางนี้ไม่ได้ ดูเรื่องใหม่: select * from wordgame.reports order by at desc
create table wordgame.reports (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  room_id uuid not null references wordgame.rooms(id) on delete cascade,
  round_id uuid references wordgame.rounds(id) on delete cascade,
  player_id uuid not null references wordgame.players(id) on delete cascade, -- คนที่ถูกแจ้ง
  reporter_id uuid not null references wordgame.players(id) on delete cascade,
  name text not null,
  body text, -- คำที่ถูกแจ้ง หรือคำตอบล่าสุดถ้าแจ้งที่ตัวผู้เล่น
  by_word boolean not null,
  unique nulls not distinct (reporter_id, player_id, round_id, by_word)
);
create index on wordgame.reports(room_id);
create index on wordgame.reports(round_id);
create index on wordgame.reports(player_id);
alter table wordgame.reports enable row level security;

-- แจ้งที่ตัวผู้เล่น (p_player) หรือที่คำตอนโหวต (p_round กับ p_key) คนแจ้งไม่ได้รู้ว่าใครตอบคำนั้น
create function public.wg_report(p_token uuid, p_player uuid default null, p_round uuid default null, p_key text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare p wordgame.players := wordgame.enter(p_token);
begin
  if (select count(*) from wordgame.reports where reporter_id = p.id) >= 100 then raise exception 'WG:แจ้งครบจำนวนแล้ว ส่งข้อความหาเราทางเพจได้'; end if;
  if p_player is not null then
    insert into wordgame.reports(room_id, round_id, player_id, reporter_id, name, body, by_word)
      select p.room_id, s.round_id, x.id, p.id, x.name, s.body, false
      from wordgame.players x left join lateral (select s.round_id, s.body from wordgame.submissions s
        join wordgame.rounds d on d.id = s.round_id join wordgame.rooms m on m.id = d.room_id
        where s.player_id = x.id and not (d.id = m.round_id and m.phase in ('answering', 'judging'))
        order by d.created_at desc limit 1) s on true
      where x.id = p_player and x.room_id = p.room_id and x.id <> p.id
      on conflict do nothing;
  elsif p_key is not null then
    insert into wordgame.reports(room_id, round_id, player_id, reporter_id, name, body, by_word)
      select p.room_id, d.id, x.id, p.id, x.name, w.body, true
      from wordgame.rounds d cross join lateral wordgame.round_words(d.id) w join wordgame.players x on x.id = w.player_id
      where d.id = p_round and d.room_id = p.room_id and w.key = p_key and x.id <> p.id
      on conflict do nothing;
  end if;
end $$;

-- ---------- ชาเลนจ์ประจำวัน (เล่นคนเดียวได้) ----------
-- วันละ 3 ข้อ เปิด 07:00 เวลาไทย วันแรกตอบ วันที่สองช่วยกันตรวจคำใหม่ วันที่สามประกาศคะแนน
create table wordgame.daily_days (
  day date primary key,
  settled boolean not null default false -- คิดคะแนนแล้วหรือยัง
);
create table wordgame.daily (
  day date not null references wordgame.daily_days(day) on delete cascade,
  n int not null check (n between 1 and 3),
  question_id int not null references wordgame.questions(id),
  primary key (day, n)
);
create index on wordgame.daily(question_id);
create table wordgame.daily_entries (
  day date not null,
  n int not null,
  device uuid not null, -- รหัสสุ่มของเครื่อง ไม่เก็บชื่อ
  body text not null,
  at timestamptz not null default now(),
  same int, tier int, pct numeric, bonus int, points int, -- ใส่ตอนเฉลย same = คนอื่นที่ตอบคำเดียวกัน
  ok boolean, -- ผ่านไหม ว่าง = ยังตัดสินไม่ได้
  primary key (day, n, device),
  foreign key (day, n) references wordgame.daily(day, n) on delete cascade
);
create index on wordgame.daily_entries(device, day desc);
alter table wordgame.daily_days enable row level security;
alter table wordgame.daily enable row level security;
alter table wordgame.daily_entries enable row level security;

-- เปิดข้อไหนเมื่อไร จับเวลาข้อละ 30 วินาทีจากตรงนี้
create table wordgame.daily_opens (
  day date not null,
  n int not null,
  device uuid not null,
  at timestamptz not null default now(),
  primary key (day, n, device),
  foreign key (day, n) references wordgame.daily(day, n) on delete cascade
);
alter table wordgame.daily_opens enable row level security;

-- ผลตรวจคำใหม่ เครื่องละครั้งต่อวัน ok ว่าง = ไม่แน่ใจ, flag = แจ้งว่าไม่เหมาะสม
create table wordgame.daily_votes (
  day date not null,
  n int not null,
  norm text not null,
  device uuid not null,
  ok boolean,
  flag boolean not null default false,
  primary key (day, n, norm, device),
  foreign key (day, n) references wordgame.daily(day, n) on delete cascade
);
create index on wordgame.daily_votes(day, device);
alter table wordgame.daily_votes enable row level security;

create function wordgame.today() returns date language sql stable set search_path = '' as $$
  select ((now() at time zone 'Asia/Bangkok') - interval '7 hours')::date
$$;

-- คำตอบของข้อนั้น คำเดียวกันได้ key เดียวกัน aid มีค่าเฉพาะคำที่เชื่อถือได้ในคลัง
create function wordgame.daily_words(d date, k int) returns table(device uuid, key text, aid bigint)
language sql stable set search_path = '' as $$
  select e.device, coalesce(l.answer_id::text, 'n' || wordgame.norm(e.body)), case when wordgame.trusted(x) then x.id end
  from wordgame.daily y
    join wordgame.daily_entries e on e.day = y.day and e.n = y.n
    left join wordgame.aliases l on l.question_id = y.question_id and l.norm = wordgame.norm(e.body)
    left join wordgame.answers x on x.id = l.answer_id
  where y.day = d and y.n = k
$$;

-- คำที่ไม่เอาไปให้คนอื่นเห็น: เบอร์โทร ลิงก์ อีเมล ไอดี และคำหยาบ
create function wordgame.unsafe(t text) returns boolean language sql immutable set search_path = '' as $$
  select t ~* '@|https?:|www\.|\.(com|net|co|th|me|gg|io)\y|ไอดี|\yline\y|ไลน์'
    or length(regexp_replace(t, '[^0-9๐-๙]', '', 'g')) >= 5
    or wordgame.norm(t) ~ 'ควย|เย็ด|หี(?!บ)|แตด|เงี่ยน|จิ๋ม|กระเจี๊ยว|มึง|สัส|อีดอก|ดอกทอง|พ่อง|ไอ้เหี้ย|อีเหี้ย|ระยำ|ชิบหาย|ฉิบหาย|fuck|shit|porn|pussy|bitch|cunt|nigg|asshole'
$$;

-- รวมคำเดียวกันของข้อนั้นเป็นกลุ่ม พร้อมผลตรวจ คนละเสียงต่อกลุ่ม
create function wordgame.daily_groups(d date, k int)
returns table(key text, aid bigint, trusted boolean, label text, norms text[], devices uuid[], yes int, no int, hidden boolean)
language sql stable set search_path = '' as $$
  with w as materialized (
    select x.key, x.aid, e.device, e.body, e.at, wordgame.norm(e.body) norm
    from wordgame.daily_words(d, k) x join wordgame.daily_entries e on e.day = d and e.n = k and e.device = x.device),
  g as (select w.key, max(w.aid) aid, (array_agg(w.body order by w.at, w.device))[1] label, array_agg(distinct w.norm) norms, array_agg(w.device) devices from w group by w.key),
  v as (select z.key, count(*) filter (where z.ok) yes, count(*) filter (where not z.ok) no, bool_or(z.flag) flag
    from (select m.key, t.device, bool_and(t.ok) ok, bool_or(t.flag) flag
      from (select distinct w.key, w.norm from w) m join wordgame.daily_votes t on t.day = d and t.n = k and t.norm = m.norm
      group by m.key, t.device) z group by z.key)
  select g.key, case when g.key ~ '^[0-9]+$' then g.key::bigint end, g.aid is not null, g.label, g.norms, g.devices,
    coalesce(v.yes, 0)::int, coalesce(v.no, 0)::int, coalesce(v.flag, false) or wordgame.unsafe(g.label)
  from g left join v on v.key = g.key
$$;

-- วันแรกตอบ วันที่สองช่วยตรวจ วันที่สามคิดคะแนน
-- คำที่ผ่าน (อยู่ในคลัง หรือมีคนให้ผ่าน 2 คนขึ้นไปและมากกว่าคนไม่ให้ผ่าน) ได้ 10 + โบนัสตาม % เหมือนในห้อง + ไม่ซ้ำใครในวันนั้นอีก 20
-- คำที่คนไม่ให้ผ่าน 2 คนขึ้นไปและมากกว่าคนให้ผ่าน ได้ 0 คำที่ยังตัดสินไม่ได้ ได้ 10
create function wordgame.settle_daily() returns void language plpgsql set search_path = '' as $$
declare d date; y wordgame.daily; g record; a bigint; ids bigint[]; total int; pool int; cnt int; pc numeric; t int; bn int;
begin
  for d in update wordgame.daily_days set settled = true where day < wordgame.today() - 1 and not settled returning day loop
    for y in select * from wordgame.daily where day = d loop
      ids := '{}';
      select count(*) into cnt from wordgame.daily_entries where day = d and n = y.n;
      for g in select * from wordgame.daily_groups(d, y.n) loop
        a := null;
        if g.trusted or (g.yes >= 2 and g.yes > g.no and not g.hidden) then
          a := g.aid;
          if a is null then
            insert into wordgame.answers(question_id, label) values (y.question_id, g.label) returning id into a;
            insert into wordgame.aliases select y.question_id, u, a from unnest(g.norms) u on conflict do nothing;
          end if;
          update wordgame.answers set times = times + cardinality(g.devices), approvals = approvals + case when g.trusted then 0 else 1 end where id = a;
          ids := ids || a;
        end if;
        update wordgame.daily_entries set same = cardinality(g.devices) - 1, tier = 0, bonus = 0,
            ok = case when a is not null then true when g.no >= 2 and g.no > g.yes then false end,
            points = case when a is null and g.no >= 2 and g.no > g.yes then 0 else 10 end
          where day = d and n = y.n and device = any(g.devices);
      end loop;
      -- คิด % หลังนับคำของวันนั้นครบทุกคำแล้ว
      select coalesce(sum(times),0), count(*) filter (where seeded) into total, pool from wordgame.answers where question_id = y.question_id;
      for g in select w.*, x.times, x.seeded from wordgame.daily_groups(d, y.n) w
          join unnest(ids) i on i = w.aid join wordgame.answers x on x.id = i loop
        pc := round(100.0 * (g.times + case when g.seeded then least(1, 16.0 / pool) else 0 end) / (total + least(pool, 16)), 1);
        t := case when pc >= 40 then 1 when pc >= 20 then 2 when pc >= 10 then 3 when pc >= 5 then 4 when pc >= 2 then 5 else 6 end;
        bn := case when cardinality(g.devices) = 1 and cnt > 1 then 20 else 0 end;
        update wordgame.daily_entries set tier = t, pct = pc, bonus = bn, points = 10 + (array[0,5,10,20,35,50])[t] + bn
          where day = d and n = y.n and device = any(g.devices);
      end loop;
    end loop;
  end loop;
end $$;

create function public.wg_daily(p_device uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare t date := wordgame.today(); r date; o jsonb; pts int;
begin
  insert into wordgame.daily_days(day) values (t) on conflict do nothing;
  if found then -- สุ่ม 3 ข้อจากคนละหมวด ที่ตอบได้หลายแบบ และไม่ซ้ำกับ 60 วันที่ผ่านมา
    insert into wordgame.daily(day, n, question_id)
      select t, row_number() over (order by random()), z.id from (
        select * from (select distinct on (q.category) q.id from wordgame.questions q
          where q.active and (select count(*) from wordgame.answers a where a.question_id = q.id and a.seeded) >= 25
            and not exists(select 1 from wordgame.daily y where y.question_id = q.id and y.day > t - 60)
          order by q.category, random()) c order by random() limit 3) z;
  end if;
  if exists(select 1 from wordgame.daily_days where day < t - 1 and not settled) then perform wordgame.settle_daily(); end if;

  o := jsonb_build_object('day', t,
    'left_ms', (extract(epoch from (((t + 1) + time '07:00') at time zone 'Asia/Bangkok') - now()) * 1000)::int,
    'players', (select count(distinct device) from wordgame.daily_entries where day = t),
    -- ข้อที่ยังไม่ได้กดเริ่ม ไม่ส่งคำถามไป จะได้ไม่เห็นก่อนจับเวลา (หน้าเว็บรุ่นเก่าจะเห็นข้อความนี้แทน)
    'qs', (select jsonb_agg(jsonb_build_object('n', y.n, 'open', z.open, 'cat', case when z.open then q.category else '' end,
        'question', case when z.open then q.body else 'เกมมีรุ่นใหม่ รีเฟรชหน้าเว็บก่อนนะ' end,
        'mine', e.body, 'over', e.body is null and coalesce(s.at + interval '30 seconds' <= now(), false),
        'left_ms', case when e.body is null then greatest(0, extract(epoch from s.at + interval '30 seconds' - now()) * 1000)::int end) order by y.n)
      from wordgame.daily y join wordgame.questions q on q.id = y.question_id
        left join wordgame.daily_entries e on e.day = t and e.n = y.n and e.device = p_device
        left join wordgame.daily_opens s on s.day = t and s.n = y.n and s.device = p_device
        cross join lateral (select e.body is not null or s.at is not null as open) z where y.day = t),
    -- เล่นติดกันกี่วัน นับถึงวันนี้ หรือถึงเมื่อวานถ้าวันนี้ยังไม่ได้ตอบ
    'streak', (select count(*) from (select e.day, row_number() over (order by e.day desc) k, max(e.day) over () mx
        from (select distinct day from wordgame.daily_entries where device = p_device) e) z where z.mx >= t - 1 and z.day = z.mx - (z.k - 1)::int));

  -- ชุดเมื่อวาน: บอกก่อนว่ามีคนตอบเหมือนเรากี่คน คะแนนออกพรุ่งนี้
  if exists(select 1 from wordgame.daily_entries where device = p_device and day = t - 1) then
    o := o || jsonb_build_object('wait', jsonb_build_object('day', t - 1, 'qs', (select jsonb_agg(jsonb_build_object('n', y.n, 'question', q.body,
        'total', (select count(*) from wordgame.daily_entries e where e.day = t - 1 and e.n = y.n),
        'mine', (select jsonb_build_object('text', e.body, 'same', cardinality(g.devices) - 1, 'new', not g.trusted)
          from wordgame.daily_groups(t - 1, y.n) g join wordgame.daily_entries e on e.day = t - 1 and e.n = y.n and e.device = p_device
          where p_device = any(g.devices))) order by y.n)
      from wordgame.daily y join wordgame.questions q on q.id = y.question_id where y.day = t - 1)));
  end if;

  -- คำใหม่ของเมื่อวานที่สุ่มมาให้ช่วยตรวจ ข้อละไม่เกิน 5 คำ ไม่มีคำของตัวเอง คำที่ยังมีคนตรวจน้อยมาก่อน
  if not exists(select 1 from wordgame.daily_votes where day = t - 1 and device = p_device) then
    o := o || jsonb_build_object('check', coalesce((select jsonb_agg(jsonb_build_object('n', y.n, 'question', q.body, 'words', c.ws) order by y.n)
      from wordgame.daily y join wordgame.questions q on q.id = y.question_id
        cross join lateral (select jsonb_agg(jsonb_build_object('key', z.norms[1], 'text', z.label)) ws from (
          select g.norms, g.label from wordgame.daily_groups(t - 1, y.n) g
          where not g.trusted and not g.hidden and p_device <> all(g.devices)
          order by g.yes + g.no, md5(p_device::text || g.key) limit 5) z) c
      where y.day = t - 1 and c.ws is not null), '[]'));
  end if;

  -- ผลที่ประกาศแล้วของวันล่าสุดที่เครื่องนี้ตอบ
  select max(day) into r from wordgame.daily_entries where device = p_device and day < t - 1 and day >= t - 8;
  if r is null then return o; end if;
  select sum(points) into pts from wordgame.daily_entries where day = r and device = p_device;
  return o || jsonb_build_object('prev', jsonb_build_object('day', r, 'points', pts,
    'players', (select count(distinct device) from wordgame.daily_entries where day = r),
    'rank', (select 1 + count(*) from (select 1 from wordgame.daily_entries where day = r group by device having sum(points) > pts) z),
    'qs', (select jsonb_agg(jsonb_build_object('n', y.n, 'question', q.body,
        'total', (select count(*) from wordgame.daily_entries e where e.day = r and e.n = y.n),
        'mine', (select jsonb_build_object('text', e.body, 'same', e.same, 'tier', e.tier, 'bonus', e.bonus, 'points', e.points, 'ok', e.ok)
          from wordgame.daily_entries e where e.day = r and e.n = y.n and e.device = p_device)) order by y.n)
      from wordgame.daily y join wordgame.questions q on q.id = y.question_id where y.day = r)));
end $$;

-- ผลตรวจทั้งชุด [{"n": 1, "key": "...", "ok": true/false/null, "flag": false}] ส่งได้ครั้งเดียวต่อวัน
create function public.wg_daily_check(p_device uuid, p_day date, p_votes jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if p_device is null or jsonb_typeof(p_votes) is distinct from 'array' or jsonb_array_length(p_votes) > 15 then
    raise exception 'WG:ข้อมูลการตรวจไม่ถูกต้อง'; end if;
  if p_day is distinct from wordgame.today() - 1 then raise exception 'WG:ชุดนี้ปิดตรวจแล้ว'; end if;
  perform pg_advisory_xact_lock(hashtext('wg_check' || p_device));
  if not exists(select 1 from wordgame.daily_votes where day = p_day and device = p_device) then
    insert into wordgame.daily_votes(day, n, norm, device, ok, flag)
      select p_day, z.n, z.norm, p_device, z.ok, z.flag from (
        select y.n, v->>'key' norm, case when jsonb_typeof(v->'ok') = 'boolean' and v->'flag' is distinct from 'true' then (v->>'ok')::boolean end ok,
          coalesce(v->'flag' = 'true', false) flag, row_number() over (partition by y.n) k
        from jsonb_array_elements(p_votes) v join wordgame.daily y on y.day = p_day and y.n::text = v->>'n'
          join wordgame.daily_groups(p_day, y.n) g on v->>'key' = any(g.norms) and not g.trusted and p_device <> all(g.devices)) z
      where z.k <= 5 on conflict do nothing;
  end if;
  return public.wg_daily(p_device);
end $$;

-- เปิดข้อถัดไปและเริ่มจับเวลา ถ้ามีข้อที่ยังจับเวลาอยู่จะไม่เปิดเพิ่ม
create function wordgame.daily_open(p_device uuid, d date) returns void language sql set search_path = '' as $$
  insert into wordgame.daily_opens(day, n, device)
    select d, y.n, p_device from wordgame.daily y where y.day = d
      and not exists(select 1 from wordgame.daily_opens s where s.day = d and s.n = y.n and s.device = p_device)
      and not exists(select 1 from wordgame.daily_entries e where e.day = d and e.n = y.n and e.device = p_device)
      and not exists(select 1 from wordgame.daily_opens s where s.day = d and s.device = p_device and s.at > now() - interval '30 seconds'
        and not exists(select 1 from wordgame.daily_entries e where e.day = d and e.n = s.n and e.device = p_device))
    order by y.n limit 1
  on conflict do nothing
$$;

create function public.wg_daily_open(p_device uuid, p_day date) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if p_device is null then raise exception 'WG:ระบบขัดข้อง ลองใหม่อีกครั้ง'; end if;
  if p_day is distinct from wordgame.today() then raise exception 'WG:ชุดนี้ปิดรับคำตอบแล้ว มาเล่นชุดใหม่กัน'; end if;
  perform wordgame.daily_open(p_device, p_day);
  return public.wg_daily(p_device);
end $$;

-- ตอบแล้วเปิดข้อถัดไปให้เลย เผื่อเน็ตช้าให้ 3 วินาที
create function public.wg_daily_answer(p_device uuid, p_day date, p_n int, p_text text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare t text := btrim(regexp_replace(coalesce(p_text,''), '\s+', ' ', 'g')); s timestamptz;
begin
  if p_device is null then raise exception 'WG:ระบบขัดข้อง ลองใหม่อีกครั้ง'; end if;
  if p_day is distinct from wordgame.today() or not exists(select 1 from wordgame.daily where day = p_day and n = p_n) then
    raise exception 'WG:ข้อนี้ปิดรับคำตอบแล้ว มาตอบข้อใหม่กัน'; end if;
  select at into s from wordgame.daily_opens where day = p_day and n = p_n and device = p_device;
  if s is null then raise exception 'WG:เกมมีรุ่นใหม่ รีเฟรชหน้าเว็บก่อนนะ'; end if;
  if not exists(select 1 from wordgame.daily_entries where day = p_day and n = p_n and device = p_device) then
    if now() > s + interval '33 seconds' then raise exception 'WG:หมดเวลาข้อนี้แล้ว'; end if;
    if wordgame.norm(t) = '' then raise exception 'WG:พิมพ์คำตอบก่อนนะ'; end if;
    if char_length(t) > 40 then raise exception 'WG:คำตอบยาวได้ไม่เกิน 40 ตัวอักษร'; end if;
    if (select count(*) from wordgame.daily_entries where day = p_day and n = p_n) >= 20000 then raise exception 'WG:วันนี้คนตอบเต็มแล้ว พรุ่งนี้มาใหม่นะ'; end if;
    insert into wordgame.daily_entries(day, n, device, body) values (p_day, p_n, p_device, t) on conflict do nothing;
    perform wordgame.daily_open(p_device, p_day);
  end if;
  return public.wg_daily(p_device);
end $$;

do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname like 'wg\_%' loop
    execute format('revoke all on function %s from public', f);
    execute format('grant execute on function %s to anon, authenticated', f);
  end loop;
end $$;
