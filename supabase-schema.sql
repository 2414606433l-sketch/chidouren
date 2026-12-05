-- ============================================================
-- 率儿的软糖挑战 · Supabase 排行榜
-- ------------------------------------------------------------
-- 使用方法：
--   1. 打开 Supabase Dashboard → SQL Editor
--   2. 粘贴本文件全部内容并执行（只需执行一次）
--   3. 打开游戏页面，排行榜会显示「已更新」
--
-- 说明：
--   - 前端只使用 publishable key（可以公开），不包含 service_role。
--   - 直接访问 leaderboard 表被 RLS + revoke 禁止；
--     所有读写只通过下面两个 security definer RPC 完成。
--   - 任何访客都可以读取排行榜、提交自己的最高分。
-- ============================================================

-- 1) 排行榜表：每个 player_id 只保留一条最高分记录
create table if not exists public.leaderboard (
  player_id uuid primary key default gen_random_uuid(),
  name text not null,
  score integer not null default 0,
  level integer not null default 1,
  updated_at timestamptz not null default now()
);

create index if not exists leaderboard_score_idx
  on public.leaderboard (score desc, updated_at asc);

-- 2) 禁止匿名用户直接读写表，只开放 RPC
alter table public.leaderboard enable row level security;
revoke all on table public.leaderboard from anon, authenticated;

-- 3) 提交成绩：同一玩家只保留最高分，并返回该玩家的当前名次
create or replace function public.submit_score(
  p_player_id uuid,
  p_name text,
  p_score integer,
  p_level integer
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_best integer;
  v_rank bigint;
begin
  insert into public.leaderboard as t (player_id, name, score, level)
  values (
    p_player_id,
    left(coalesce(nullif(btrim(p_name), ''), '贝果'), 12),
    greatest(coalesce(p_score, 0), 0),
    greatest(coalesce(p_level, 1), 1)
  )
  on conflict (player_id) do update
    set name = excluded.name,
        score = greatest(t.score, excluded.score),
        level = case when excluded.score > t.score then excluded.level else t.level end,
        updated_at = case when excluded.score > t.score then now() else t.updated_at end;

  select score into v_best
  from public.leaderboard
  where player_id = p_player_id;

  select ranked.rank into v_rank
  from (
    select player_id,
           row_number() over (order by score desc, updated_at asc) as rank
    from public.leaderboard
  ) as ranked
  where ranked.player_id = p_player_id;

  return jsonb_build_object('rank', v_rank, 'best_score', v_best);
end;
$$;

-- 4) 读取排行榜：按分数降序，同分时先达到的排前面
create or replace function public.get_leaderboard(p_limit integer default 10)
returns table (
  rank bigint,
  player_id uuid,
  name text,
  score integer,
  level integer,
  updated_at timestamptz
)
language sql
security definer
set search_path = public, pg_temp
as $$
  select
    row_number() over (order by l.score desc, l.updated_at asc) as rank,
    l.player_id,
    l.name,
    l.score,
    l.level,
    l.updated_at
  from public.leaderboard l
  order by l.score desc, l.updated_at asc
  limit least(greatest(coalesce(p_limit, 10), 1), 100);
$$;

-- 5) 只允许访客调用这两个函数，不允许直接查表
revoke all on function public.submit_score(uuid, text, integer, integer) from public;
revoke all on function public.get_leaderboard(integer) from public;
grant execute on function public.submit_score(uuid, text, integer, integer) to anon, authenticated;
grant execute on function public.get_leaderboard(integer) to anon, authenticated;

-- 6) 让 PostgREST 立即刷新函数/表缓存
notify pgrst, 'reload schema';
