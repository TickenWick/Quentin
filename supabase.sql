-- Skydrift 2027 : base de données du classement.
-- À coller dans Supabase → SQL Editor → New query, puis « Run ».
-- Tout est préfixé « skydrift_ » : ça ne touche à aucune autre table du projet.

-- Une ligne par joueur : son pseudo et son meilleur score.
create table if not exists public.skydrift_scores (
  player_id  uuid primary key,
  name       text not null check (char_length(name) between 1 and 16),
  score      int  not null check (score between 0 and 2000),
  updated_at timestamptz not null default now()
);

-- Tout le monde peut lire le classement...
alter table public.skydrift_scores enable row level security;
drop policy if exists "skydrift lecture publique" on public.skydrift_scores;
create policy "skydrift lecture publique" on public.skydrift_scores for select to anon using (true);

-- ...mais on ne peut écrire qu'en passant par cette fonction, qui ne garde
-- que le meilleur score de chaque joueur (impossible d'effacer ou de baisser celui d'un autre).
create or replace function public.skydrift_submit_score(p_id uuid, p_name text, p_score int)
returns void language sql security definer set search_path = public as $$
  insert into skydrift_scores (player_id, name, score) values (p_id, left(trim(p_name), 16), p_score)
  on conflict (player_id) do update
    set name = excluded.name,
        score = greatest(skydrift_scores.score, excluded.score),
        updated_at = case when excluded.score > skydrift_scores.score then now() else skydrift_scores.updated_at end;
$$;
revoke all on function public.skydrift_submit_score(uuid, text, int) from public;
grant execute on function public.skydrift_submit_score(uuid, text, int) to anon;
