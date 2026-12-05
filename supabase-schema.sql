-- 率儿的软糖挑战 · 排行榜后端
-- 在 Supabase Dashboard → SQL Editor 里整段执行一次即可。

-- 1) 排行榜表：每个玩家（player_id）只留一条记录，分数只升不降
create table if not exists public.leaderboard (
  player_id uuid primary key default gen_random_uuid(),
  name text not null,
  score integer not null default 0,
  level integer not null default 1,
  updated_at timestamptz not null default now()
);

-- 2) 开启 RLS：客户端只能通过下面两个 RPC 访问，不能直接读写表
alter table public.leaderboard enable row level security;
revoke all on table public.leaderboard from anon, authenticated;

-- 3) 上报成绩：合并同一玩家的记录只留最高分，并返回名次
create or replace function public.submit_score(
  p_player_id uuid,
  p_name text,
  p_score integer,
  p_level integer
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_best integer;
  v_rank integer;
begin
  insert into public.leaderboard as t (player_id, name, score, level)
  values (
    p_player_id,
    left(coalesce(nullif(trim(p_name), ''), '贝果'), 12),
    greatest(coalesce(p_score, 0), 0),
    greatest(coalesce(p_level, 1), 1)
  )
  on conflict (player_id) do update
    set name = excluded.name,
        score = greatest(t.score, excluded.score),
        level = case when excluded.score > t.score then excluded.level else t.level end,
        updated_at = case when excluded.score > t.score then now() else t.updated_at end;

  select score into v_best from public.leaderboard where player_id = p_player_id;
  select count(*) + 1 into v_rank from public.leaderboard where score > v_best;

  return jsonb_build_object('rank', v_rank, 'best_score', v_best);
end;
$$;

-- 4) 读取排行榜：分数高的在前，同分则先达到的排前面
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
set search_path = public
as $$
  select
    row_number() over (order by l.score desc, l.updated_at asc),
    l.player_id,
    l.name,
    l.score,
    l.level,
    l.updated_at
  from public.leaderboard l
  order by l.score desc, l.updated_at asc
  limit greatest(coalesce(p_limit, 10), 1);
$$;

-- 5) 授权：只开放函数调用，表格本身不对外暴露
grant execute on function public.submit_score(uuid, text, integer, integer) to anon, authenticated;
grant execute on function public.get_leaderboard(integer) to anon, authenticated;
