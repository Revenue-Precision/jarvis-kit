-- Marketing hub (jarvis-kit templates/marketing-hub, version {{VERSION}}; the standard: docs/sops/marketing-hub.md § 6).
-- The same tables in every product; only the schema, the AI log table and the bucket differ (filled in by
-- scripts/add-marketing-hub). Content lives in docs/marketing; the database only records what a person did.
-- Additive only, safe to run more than once: new columns are nullable, tables are created if missing, nothing is
-- dropped or rewritten except relaxing marketing_assets.org_id (admins only, nothing is per org) and re-creating
-- marketing_spend_summary when an older copy has another argument name.
-- All tables: RLS on with no policies; read and written only by the admin API routes (service role).

-- 1. What a paid AI call was for. NULL = the product; 'marketing' = the hub's Studio.
alter table <s>.<ai_log> add column if not exists purpose text;
create index if not exists <ai_log>_purpose_ix on <s>.<ai_log> (purpose, <at>) where purpose is not null;

-- 2. Everything the Studio made.
create table if not exists <s>.marketing_assets (
  id           uuid primary key default gen_random_uuid(),
  created_by   uuid references auth.users (id) on delete set null,
  kind         text not null check (kind in ('image', 'clip', 'video', 'gif')),
  status       text not null default 'ready' check (status in ('uploading', 'processing', 'finishing', 'ready', 'failed')),
  title        text,
  prompt       text,
  model        text,
  aspect       text,
  storage_path text,
  mime         text,
  bytes        bigint,
  seconds      numeric,
  cost_usd     numeric,
  job_id       text,
  source_ids   uuid[] not null default '{}',
  meta         jsonb not null default '{}'::jsonb,
  error        text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  deleted_at   timestamptz
);
create index if not exists marketing_assets_created_ix on <s>.marketing_assets (created_at desc) where deleted_at is null;
alter table <s>.marketing_assets enable row level security;
grant all on <s>.marketing_assets to service_role;
-- An older copy kept an org per asset; the hub is for platform admins, nothing is per org.
do $$ begin
  if exists (select 1 from information_schema.columns where table_schema = '<s>' and table_name = 'marketing_assets' and column_name = 'org_id' and is_nullable = 'NO') then
    alter table <s>.marketing_assets alter column org_id drop not null;
  end if;
end $$;

-- 3. What a person did with each post file (docs/marketing/posts/<id>.md).
create table if not exists <s>.marketing_posts (
  post_id    text primary key check (post_id ~ '^w\d{1,2}-[a-z]+-[a-z]{2}-\d{2}$'),
  posted_at  timestamptz,
  posted_by  uuid references auth.users (id) on delete set null,
  posted_url text,
  asset_id   uuid references <s>.marketing_assets (id) on delete set null,
  updated_at timestamptz not null default now()
);
alter table <s>.marketing_posts add column if not exists posted_url text;
alter table <s>.marketing_posts enable row level security;
grant all on <s>.marketing_posts to service_role;

-- 4. Directories, associations, local listings, communities (rows from docs/marketing/directories.md).
create table if not exists <s>.marketing_listings (
  slug         text primary key check (slug ~ '^[a-z0-9][a-z0-9-]{0,79}$'),
  status       text not null default 'todo' check (status in ('todo', 'submitted', 'live', 'rejected', 'skipped')),
  owner        text,
  submitted_at timestamptz,
  live_url     text,
  note         text,
  updated_by   uuid references auth.users (id) on delete set null,
  updated_at   timestamptz not null default now()
);
alter table <s>.marketing_listings enable row level security;
grant all on <s>.marketing_listings to service_role;

-- 5. One row per outreach message a person sent. Business details only: no personal emails or phone numbers.
create table if not exists <s>.marketing_outreach (
  id           uuid primary key default gen_random_uuid(),
  org_name     text not null,
  audience     text,
  country      text,
  lang         text,
  template_id  text,
  channel      text check (channel in ('email', 'linkedin', 'phone', 'other')),
  utm_campaign text,
  sent_at      timestamptz,
  sent_by      uuid references auth.users (id) on delete set null,
  follow_up_at timestamptz,
  outcome      text not null default 'sent' check (outcome in ('sent', 'followed_up', 'replied', 'yes', 'no', 'do_not_contact')),
  note         text,
  updated_at   timestamptz not null default now()
);
create index if not exists marketing_outreach_org_ix on <s>.marketing_outreach (lower(org_name));
alter table <s>.marketing_outreach enable row level security;
grant all on <s>.marketing_outreach to service_role;

-- 6. Money spent outside AI (ads, paid listings), entered by hand from the platform's bill.
create table if not exists <s>.marketing_spend (
  id           uuid primary key default gen_random_uuid(),
  month        date not null,
  channel      text,
  utm_campaign text,
  amount_eur   numeric not null check (amount_eur > 0),
  note         text,
  created_by   uuid references auth.users (id) on delete set null,
  created_at   timestamptz not null default now()
);
alter table <s>.marketing_spend enable row level security;
grant all on <s>.marketing_spend to service_role;

-- 7. The Studio's library: a private bucket, served through short-lived signed links.
insert into storage.buckets (id, name, public)
values ('<bucket>', '<bucket>', false)
on conflict (id) do nothing;

-- 8. Marketing vs product AI spend since a moment.
do $$ begin
  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = '<s>' and p.proname = 'marketing_spend_summary' and coalesce(p.proargnames[1], '') <> 'p_from'
  ) then
    drop function <s>.marketing_spend_summary(timestamptz);
  end if;
end $$;
create or replace function <s>.marketing_spend_summary(p_from timestamptz)
returns table (marketing_usd numeric, product_usd numeric, marketing_calls bigint)
language sql
stable
security definer
set search_path = <s>, pg_temp
as $$
  select
    coalesce(sum(<cost>) filter (where purpose = 'marketing'), 0),
    coalesce(sum(<cost>) filter (where purpose is distinct from 'marketing'<product_filter>), 0),
    count(*) filter (where purpose = 'marketing')
  from <s>.<ai_log>
  where <at> >= p_from;
$$;
revoke all on function <s>.marketing_spend_summary(timestamptz) from public, anon, authenticated;
grant execute on function <s>.marketing_spend_summary(timestamptz) to service_role;

notify pgrst, 'reload schema';
