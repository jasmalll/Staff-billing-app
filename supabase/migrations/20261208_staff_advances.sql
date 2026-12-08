-- Feature 1: Staff Advance & Loan ledger.
-- ADDITIVE ONLY: creates one new table. Touches no existing table, row or policy.
-- Safe to run more than once. Run in the Supabase SQL Editor (as the project
-- owner) AFTER supabase/schema.sql. Back up first if this is a live project.

create table if not exists public.staff_advances (
  id              text        not null,
  organization_id uuid        not null,
  staff_key       text        not null,                 -- normalised phone (matches master_staff.phone)
  txn_type        text        not null
                  check (txn_type in ('advance','deduction','adjust_up','adjust_down')),
  amount          numeric(12,2) not null check (amount > 0),
  txn_date        date        not null,
  event_id        text        not null default '',      -- set for deductions only
  is_void         boolean     not null default false,   -- rows are voided, never deleted
  payload         jsonb       not null,                 -- full transaction incl. approver/reason/void audit
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  primary key (organization_id, id)                     -- makes client retries idempotent
);

create index if not exists staff_advances_staff_idx
  on public.staff_advances (organization_id, staff_key, txn_date desc);

create index if not exists staff_advances_event_idx
  on public.staff_advances (organization_id, event_id)
  where event_id <> '';

-- At most ONE active deduction per event per staff member (no double deduction,
-- even if two devices submit offline). A voided row frees the slot for a revision.
create unique index if not exists staff_advances_one_active_deduction
  on public.staff_advances (organization_id, event_id, staff_key)
  where txn_type = 'deduction' and is_void = false;

alter table public.staff_advances enable row level security;

drop policy if exists "Supervisor organization can read advances"   on public.staff_advances;
drop policy if exists "Supervisor organization can insert advances" on public.staff_advances;
drop policy if exists "Supervisor organization can update advances" on public.staff_advances;

-- Same trusted app_metadata.org_id isolation as the existing tables.
create policy "Supervisor organization can read advances"
on public.staff_advances for select to authenticated
using (organization_id = ((auth.jwt() -> 'app_metadata' ->> 'org_id')::uuid));

create policy "Supervisor organization can insert advances"
on public.staff_advances for insert to authenticated
with check (organization_id = ((auth.jwt() -> 'app_metadata' ->> 'org_id')::uuid));

create policy "Supervisor organization can update advances"
on public.staff_advances for update to authenticated
using (organization_id = ((auth.jwt() -> 'app_metadata' ->> 'org_id')::uuid))
with check (organization_id = ((auth.jwt() -> 'app_metadata' ->> 'org_id')::uuid));

-- Ledger integrity: a transaction's money fields are immutable and a void is
-- permanent, so a stale offline device can never rewrite or "un-void" history.
create or replace function public.staff_advances_guard()
returns trigger language plpgsql as $$
begin
  if new.staff_key is distinct from old.staff_key
     or new.txn_type is distinct from old.txn_type
     or new.amount   is distinct from old.amount
     or new.event_id is distinct from old.event_id then
    raise exception 'staff_advances: transaction fields are immutable (void and re-enter instead)';
  end if;
  if old.is_void and not new.is_void then
    raise exception 'staff_advances: a voided transaction cannot be restored';
  end if;
  return new;
end;
$$;

drop trigger if exists staff_advances_guard on public.staff_advances;
create trigger staff_advances_guard
before update on public.staff_advances
for each row execute function public.staff_advances_guard();

-- Intentionally NO delete policy: financial records are voided, not deleted.
-- Rollback (only if nothing important was recorded): drop table public.staff_advances;
