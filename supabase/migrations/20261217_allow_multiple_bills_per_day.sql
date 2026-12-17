-- Allow multiple independent event bills for the same organization/date.
-- Run this migration once in the Supabase SQL Editor on an existing project.

alter table public.event_bills
  add column if not exists event_key text;

-- Preserve existing records by assigning each row the bill ID already stored
-- in its JSON payload. Fall back to the database UUID for malformed/legacy rows.
update public.event_bills
set event_key = coalesce(nullif(bill_payload ->> 'id', ''), id::text)
where event_key is null or event_key = '';

alter table public.event_bills
  alter column event_key set not null;

-- Settlements are currently stored per date, not per individual event.
-- Remove the old date-based FK before removing the event_bills date uniqueness.
alter table public.event_settlements
  drop constraint if exists event_settlements_organization_id_event_date_fkey;

alter table public.event_bills
  drop constraint if exists event_bills_organization_id_event_date_key;

create unique index if not exists event_bills_organization_event_key_uidx
  on public.event_bills (organization_id, event_key);

