# Supabase Staff Sync – Required one-time setup

The app keeps the local staff directory intact and uploads it after a supervisor signs in.
The app deliberately does **not** use a service-role key and does not bypass Row Level Security.

## 1. Apply the database schema

In Supabase Dashboard → SQL Editor, run `supabase/schema.sql` for the project.

## 2. Assign the supervisor organization UUID

The app and the RLS policies require a trusted UUID in the supervisor user's
`app_metadata.org_id`. Do not put this in `user_metadata`, and do not use a
service-role key in the mobile app.

First inspect the user and any existing organization ID:

```sql
select id, email, raw_app_meta_data ->> 'org_id' as org_id
from auth.users
where email = 'YOUR_SUPERVISOR_EMAIL';
```

If this organization already has data or multiple supervisor accounts, reuse the
same existing organization UUID for all accounts belonging to that organization.
Do not generate a different UUID for each device/user.

If this is a brand-new organization, generate a UUID:

```sql
select gen_random_uuid() as new_organization_id;
```

Then set that UUID on the supervisor account (replace both values):

```sql
update auth.users
set raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb)
  || jsonb_build_object('org_id', 'PASTE-ORGANIZATION-UUID-HERE')
where email = 'YOUR_SUPERVISOR_EMAIL';
```

Verify it:

```sql
select email, raw_app_meta_data ->> 'org_id' as org_id
from auth.users
where email = 'YOUR_SUPERVISOR_EMAIL';
```

After changing `app_metadata`, sign out of the app and sign in again so the new
JWT contains the organization claim.

## 3. Confirm the GitHub Actions secrets

Repository → Settings → Secrets and variables → Actions:

- `SUPABASE_URL`: the project root URL, for example `https://YOUR-PROJECT.supabase.co`
- `SUPABASE_ANON_KEY`: the project's publishable key or legacy anon key

Never use the service-role/secret key in the Flutter app.

## 4. Verify the first staff upload

Open Staff Directory / Manage → sign in. The app will pull existing cloud staff,
merge without replacing newer local records, upload the local directory in bulk,
and read the cloud directory again to verify the result. A success message reports
the number uploaded. Errors are shown instead of being silently ignored.

Then check Table Editor → `public.master_staff`. Rows should have the expected
`organization_id`, names, phones, wages, and categories.

## Data safety

- Local SharedPreferences staff records are not deleted by this sync operation.
- The sync uses upsert on `(organization_id, phone)` to avoid duplicate rows.
- Duplicate/empty phone numbers stop the upload with a visible error.
- Existing cloud rows are not deleted by the first upload.
