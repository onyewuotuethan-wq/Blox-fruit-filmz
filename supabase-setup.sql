-- Run this whole file in Supabase Dashboard -> SQL Editor.
-- Videos are private until an owner/moderator approves them.
create table if not exists public.community_videos (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 90),
  storage_path text not null unique,
  approved boolean not null default false,
  created_at timestamptz not null default now()
);

alter table public.community_videos enable row level security;

drop policy if exists "Anyone can read approved videos" on public.community_videos;
create policy "Anyone can read approved videos"
on public.community_videos for select
to anon, authenticated
using (approved = true);

drop policy if exists "Users can submit their own videos" on public.community_videos;
create policy "Users can submit their own videos"
on public.community_videos for insert
to authenticated
with check (auth.uid() = user_id and approved = false);

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('community-videos', 'community-videos', false, 104857600,
  array['video/mp4','video/webm','video/quicktime'])
on conflict (id) do update set
  public = false,
  file_size_limit = 104857600,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Users upload videos to their own folder" on storage.objects;
create policy "Users upload videos to their own folder"
on storage.objects for insert
to authenticated
with check (
  bucket_id = 'community-videos'
  and (storage.foldername(name))[1] = auth.uid()::text
);

drop policy if exists "Anyone can view approved video files" on storage.objects;
create policy "Anyone can view approved video files"
on storage.objects for select
to anon, authenticated
using (
  bucket_id = 'community-videos'
  and exists (
    select 1 from public.community_videos v
    where v.storage_path = storage.objects.name and v.approved = true
  )
);

-- To approve a submitted video, inspect it first, then run:
-- update public.community_videos set approved = true where id = 'VIDEO_UUID';
-- To reject a submission, delete its row and its matching object from Storage.
