# Staff Billing Platform (Flutter)

A local-first staff billing and catering operations app for event ledgers, manpower, attendance/wages, inventory counts, SP/CP settlements, PDF exports, calendar archive, and optional Supabase cloud sync.

## Features

- **Reporting:** staff roster, attendance, wage presets/custom wages, and staff grouping.
- **Outing:** event ledger, setting bill, named other-expense breakdown, TA multiplier, and PDF export.
- **Calendar:** archived event reload and JSON backup/restore.
- **Other Operations Hub:** historical overview, Manpower directory, Total Counts with station allocations, and date-based SP/CP settlement calculations.
- **Staff Advances (Other → wallet icon):** advance/loan ledger per staff member with payment method, history, partial wage deductions per event, authorised manual adjustments, void-with-reason (nothing is ever deleted), and per-staff outstanding balances. Advances are included in JSON backups and synced through the existing offline queue.
- **Offline-first storage:** every save is written to local storage first; a durable pending-sync queue is then updated.
- **Automatic retry:** queued writes survive app restarts and retry after sign-in/startup and periodically while signed in.
- **Supabase:** authenticated organization-scoped sync for event bills, master staff, inventory, and settlements; deletes are queued too.

## Local development

Use a Flutter SDK compatible with the `environment.sdk` value in `pubspec.yaml`, then run:

```bash
flutter pub get
 dart format lib test
flutter analyze
flutter test
flutter run
```

The app remains usable without Supabase credentials. Local records are stored using SharedPreferences. Export the JSON backup to a location outside the app/device if you need disaster recovery; an in-app local copy alone will not survive app-data deletion or device loss. The export/restore flow is a JSON file workflow, **not a direct Google Drive API integration**.

## Supabase setup

1. Create a Supabase project.
2. Run [`supabase/schema.sql`](supabase/schema.sql) in the Supabase SQL Editor.
2b. **Staff advances only:** also run [`supabase/migrations/20261208_staff_advances.sql`](supabase/migrations/20261208_staff_advances.sql). It is additive (one new table, RLS on, no delete policy) and safe to re-run. Until it is run, advances still work fully offline and stay queued; only cloud sync of advances waits.
3. Configure Supabase Auth and provision a supervisor user with a trusted `app_metadata.org_id` UUID. The SQL RLS policies intentionally use trusted `app_metadata`, not user-editable metadata.
4. Use the project URL and **publishable/anon public key** at build time. This project reads the key from the `SUPABASE_ANON_KEY` Dart define; do not use a secret/service-role key:

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY
```

5. Open **Other → Cloud sign in** and sign in with the provisioned supervisor account.

Never put a Supabase service-role key in Flutter code, GitHub Pages, or any client build. The anon key is designed for client use only when RLS is correctly configured. Cloud sync is local-first and queued for retry, but it still requires a successful sign-in, a valid `app_metadata.org_id`, correct RLS policies, and a working network. Validate recovery and conflict behavior against your own Supabase project before using it for production records. The current cloud schema allows one event bill per organization per date.

## GitHub Pages deployment

The workflow in `.github/workflows/deploy.yml` builds the web app with `/billing_app/` as its base path and deploys it to GitHub Pages.

1. In the GitHub repository, open **Settings → Pages** and select **GitHub Actions** as the deployment source.
2. If you want Supabase cloud sync on the live website, add repository **Actions secrets** named `SUPABASE_URL` and `SUPABASE_ANON_KEY`. If they are absent, the app builds in local/offline mode.
3. Push to `main`, then check **Actions** for the build/deploy result.
4. The expected website URL is `https://jasmalll.github.io/billing_app/`.

## Before production

- Run `flutter analyze`, `flutter test`, and `flutter build web --release --base-href /billing_app/` with the supported Flutter SDK.
- Verify backup/restore using a copy of real test data before restoring over important records.
- Verify Supabase RLS using at least two test organizations and confirm each can access only its own records.
- Decide whether multiple events on the same date are allowed before changing the cloud uniqueness key.
- Keep a separate backup outside the phone/browser storage.


## UI refresh (November 2026)

The shared Flutter theme has been refreshed for a cleaner CaterPro experience: a refined navy/slate palette, consistent rounded form fields and buttons, quieter card borders, unified dialogs and snackbars, and clearer navigation spacing. Existing billing, local-first storage, cloud sync, PDF, calendar, and staff-management logic has been intentionally preserved.


---

# Consolidated Project Documentation

This section consolidates the project notes, UI/UX updates, QA/release guidance, upgrade status, and Supabase setup instructions that were previously maintained in separate Markdown files. Historical notes are retained as written; where older notes describe different navigation layouts or design decisions, use the current source code as the final authority.

## Documentation index

- [Implementation Notes 2026 11 05](#implementation-notes-2026-11-05) — `IMPLEMENTATION_NOTES_2026_11_05.md`
- [Phase 3 Final Polish](#phase-3-final-polish) — `PHASE_3_FINAL_POLISH.md`
- [Phase 4 Qa Release Notes](#phase-4-qa-release-notes) — `PHASE_4_QA_RELEASE_NOTES.md`
- [Premium Ui Dark Mode Refresh](#premium-ui-dark-mode-refresh) — `PREMIUM_UI_DARK_MODE_REFRESH.md`
- [Pro Ui Ux Refresh](#pro-ui-ux-refresh) — `PRO_UI_UX_REFRESH.md`
- [Supabase Fix Notes Malayalam](#supabase-fix-notes-malayalam) — `SUPABASE_FIX_NOTES_MALAYALAM.md`
- [Supabase Setup Malayalam](#supabase-setup-malayalam) — `SUPABASE_SETUP_MALAYALAM.md`
- [Supabase Staff Sync Setup](#supabase-staff-sync-setup) — `SUPABASE_STAFF_SYNC_SETUP.md`
- [Update 2026 11 04](#update-2026-11-04) — `UPDATE_2026_11_04.md`
- [Update 2026 11 04 Ui Fix](#update-2026-11-04-ui-fix) — `UPDATE_2026_11_04_UI_FIX.md`
- [Upgrade Plan](#upgrade-plan) — `UPGRADE_PLAN.md`



---

<a id="implementation-notes-2026-11-05"></a>

# IMPLEMENTATION_NOTES_2026_11_05.md

# CaterPro implementation notes — 5 Nov 2026

## Project inspection
- Updated the existing `billing` Flutter application in place; no project replacement or database migration was introduced.
- Existing app structure is retained: screens, models, local SharedPreferences storage, durable cloud-sync queue, optional Supabase service, PDF services, and backup/restore services.
- The supplied ZIP contains 231 archive entries and an existing Flutter application with Android, Web, iOS, desktop targets, tests, and Supabase setup assets.

## Changes
- Reporting is the initial navigation destination.
- Added a Dashboard top-bar Calendar action beside Manage Staff. It opens the existing full Calendar screen.
- Events now contains only the Event List; the Calendar screen and its data operations remain intact and are reachable from Dashboard.
- Replaced the three large Reporting KPI tiles with compact live Present/Absent indicators and a staff count.
- Tightened Reporting staff row spacing and Outing staff row spacing.
- Entering a positive TA now transitions a staff member to Present. The state update is guarded so repeated keystrokes do not repeatedly change attendance. Zero/negative TA does not trigger automatic attendance. Manual attendance toggling remains available.
- Added widget coverage for positive/zero TA behavior, initial Reporting destination, Dashboard Calendar navigation, and the single Events list.

## Data safety
- No storage keys, serialized model fields, Supabase tables, conflict keys, or backup schema were changed.
- No data reset, migration, or bulk rewrite was added.

## Validation limitation
- `flutter` and `dart` executables are not installed in this execution environment. Therefore `flutter pub get`, `flutter analyze`, `flutter test`, Android release build, and Flutter Web build could not be executed here. They are not represented as passing.


---

<a id="phase-3-final-polish"></a>

# PHASE_3_FINAL_POLISH.md

# Cater Pro 2.0 — Phase 3 Final Polish

## Included
- Theme-aware navigation icon and label colours so inactive navigation items remain readable in Light and Dark themes.
- Theme preference persistence now writes the selected mode before publishing it to the app, avoiding a transient UI change if persistence fails.
- Test coverage added for Light/Dark/System theme persistence.
- Navigation widget test updated to verify all five destinations: Reporting, Outing, Calendar, Dashboard, and Manage.
- Existing local-first storage, Supabase sync queue, billing calculations, PDF/WhatsApp flows, and data models were not intentionally changed in this phase.

## Verification status
- Source-level changes and archive integrity can be checked in this environment.
- Flutter SDK is not available here, so `flutter pub get`, `dart format`, `flutter analyze`, `flutter test`, and release APK build have **not** been run. Run these commands locally before installing or distributing the APK.

## Recommended local verification
```bash
flutter pub get
dart format lib test
flutter analyze
flutter test
flutter build apk --release
```


---

<a id="phase-4-qa-release-notes"></a>

# PHASE_4_QA_RELEASE_NOTES.md

# Cater Pro 2.0 — Phase 4 QA & Release Preparation

## Scope
This phase prepares the Phase 3 source for local QA and release. It does not replace the billing, storage, or synchronization architecture.

## Changes in this phase
- Added a regression test for the existing bill-total rules: `getAllTotalBill()` includes staff bill + other expenses + setting bill, while `getAllTotalTa()` includes staff TA + other expenses and excludes setting bill.
- Added a widget test asserting that Dashboard is the initially selected navigation destination (index 3) while the five destinations remain present.
- Incremented the Android/app package version from `1.0.0+1` to `1.0.1+2` for the next test build.
- Added this release checklist and recorded environment limitations.

## Preserve these rules during QA
- Local save remains the first persistence step; Supabase remains optional and sync-queue based.
- Do not change existing billing formulas, event identifiers, backup schema, or Supabase schema as part of visual polish.
- Validate PDF output and WhatsApp text against a known event before distributing an APK.

## Required commands on a machine with Flutter SDK
Run from the project root:

```bash
flutter clean
flutter pub get
dart format lib test
flutter analyze
flutter test
flutter build apk --release
```

Expected APK path:

`build/app/outputs/flutter-apk/app-release.apk`

## Manual release checklist
- [ ] Launch app: Dashboard is selected initially.
- [ ] Switch Light / Dark / System; kill and relaunch; preference persists.
- [ ] Create an event offline; force close and reopen; event remains saved.
- [ ] Sign in to Supabase and verify queued records sync without duplicate bills.
- [ ] Verify wage, TA, other expenses, and setting bill totals against a hand-calculated event.
- [ ] Generate PDF and verify event name/date, staff groups, expenses, setting bill, and totals.
- [ ] Verify WhatsApp output and sharing target.
- [ ] Restore a backup in a test copy and verify bills, inventory, settlements, and master staff.
- [ ] Test long staff lists and small Android screens for overflow and scrolling.

## Known limitations / not claimed as verified
- Flutter SDK is not installed in the execution environment used to prepare this archive. `flutter analyze`, `flutter test`, and release APK build have therefore **not** been executed here.
- The existing screens still contain some hard-coded light surfaces and text colours. Dark-mode appearance needs manual device verification, especially dialogs, PDF/print previews, and older form sections.
- This archive is a QA candidate, not a certified production release. Do not replace the working production APK until the checklist passes on a device.


---

<a id="premium-ui-dark-mode-refresh"></a>

# PREMIUM_UI_DARK_MODE_REFRESH.md

# Staff Billing App — Premium UI & Dark Mode Refresh

## Design system

- Light theme: warm off-white canvas, deep teal primary surfaces, white cards and restrained mint-green success accents.
- Dark theme: deep teal/charcoal canvas, elevated teal surfaces, mint primary actions and readable muted foregrounds.
- Shared Material 3 styling for app bars, cards, forms, buttons, dialogs, bottom sheets, dividers and progress indicators.
- Rounded, floating bottom navigation with an animated selected state.
- Consistent card borders, spacing and subtle elevation across the app.

## Screens covered

- Dashboard: teal hero panel, theme quick-toggle, shared analytics cards and updated navigation styling.
- Reporting: theme quick-toggle, themed attendance/table surfaces and rounded staff-entry cards.
- Outing Billing: themed wage dialogs, staff/group cards, expense inputs, totals footer and WhatsApp sheet.
- Events: shared card, form, dialog and button styling through the global theme.
- Calendar: themed calendar surfaces and date/event states.
- Staff Directory / Other: themed staff cards, inventory, settlement surfaces and appearance settings.
- Shared staff and outing row widgets: rounded card rows and dark-aware attendance/status fields.

## Appearance options

- Light mode
- Dark mode (first-launch default)
- System default

The existing SharedPreferences key is retained, so a previously saved Light/Dark choice is not discarded. Theme selection remains persisted across launches. Dashboard and Reporting provide quick Light/Dark toggles; the Staff Directory appearance sheet also provides System default.

## Data and business logic

This refresh is limited to presentation and theme handling. It does not intentionally change staff calculations, wage/TA formulas, bill totals, local storage models, backup/restore, PDF generation or Supabase sync logic.

## Verification

The Flutter and Dart SDKs are not installed in the editing environment. Therefore `flutter analyze`, `flutter test` and Android release build could not be run here. Run these in the project's Flutter environment before publishing:

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```


---

<a id="pro-ui-ux-refresh"></a>

# PRO_UI_UX_REFRESH.md

# Cater Pro – Pro UI/UX refresh

## UX review and decisions

- The previous navigation exposed Reporting, Outing, Calendar, Dashboard, Manage and Events as six crowded destinations.
- The refreshed shell exposes exactly four primary destinations: Dashboard, Reporting, Outing and Events.
- Calendar is now a first-class second tab inside Events (`Event List` / `Calendar`), so date-based event browsing remains directly accessible without a duplicate navigation route.
- Staff Directory / Manage remains available from the Dashboard app-bar staff action. Existing staff, inventory, settlement and theme functionality is retained in `OtherScreen`.
- Dashboard analytics remain derived from persisted `CateringBill` data and existing calculation methods. No billing, wage, TA, expense, database or storage formulas were rewritten.
- Analytics metric tiles now use a reusable glassmorphic component with restrained blur, translucent surfaces and subtle border/elevation.

## Main files changed

- `lib/main.dart` – four-destination navigation shell and route mapping.
- `lib/screens/dashboard_screen.dart` – Manage entry point and reusable premium analytics tiles.
- `lib/screens/events_screen.dart` – integrated Event List / Calendar tab switcher.
- `lib/screens/calendar_screen.dart` – embedded mode for use inside Events, preserving standalone mode and backup/restore actions.
- `lib/widgets/premium_components.dart` – reusable `GlassmorphicCard`, `MetricPill` and `AnalyticsItem`.
- `test/widget_test.dart` – navigation and integrated calendar expectations updated.

## Verification status

The source package was inspected and edited, but Flutter/Dart SDK binaries are not available in this execution environment. Therefore `flutter analyze`, `flutter test`, `flutter build apk --release` and `flutter build web --release` have **not** been executed here. The existing GitHub Actions workflows remain the authoritative compile/test verification. Do not treat this package as build-verified until both workflows complete successfully.


---

<a id="supabase-fix-notes-malayalam"></a>

# SUPABASE_FIX_NOTES_MALAYALAM.md

# Supabase Android Release Fix – മലയാളം

ഈ ZIP-ൽ Supabase / Android Release Configuration മാത്രം തിരുത്തിയിട്ടുണ്ട്.
Billing calculations, local storage data, database schema, tables, Email/Password
sign-in flow എന്നിവ മാറ്റിയിട്ടില്ല.

## കണ്ടെത്തിയ പ്രധാന പ്രശ്നങ്ങൾ

1. `android/app/src/main/AndroidManifest.xml`-ൽ INTERNET permission ഇല്ലായിരുന്നു.
   Debug/Profile manifests-ൽ മാത്രമാണ് അത് ഉണ്ടായിരുന്നത്. Release APK-ക്കായി
   permission main manifest-ലും ചേർത്തു.
2. `lib/services/supabase_service.dart`-ൽ Supabase URL-ന് `/rest/v1/` ചേർത്തിരുന്നു.
   `Supabase.initialize()`-ന് project root URL ആണ് വേണ്ടത്.
3. Supabase URL, Publishable Key എന്നിവ source code-ൽ hardcode ചെയ്തിരുന്നു.
   ഇപ്പോൾ GitHub Actions വഴി ലഭിക്കുന്ന `--dart-define` values ആണ് ഉപയോഗിക്കുന്നത്.
4. Build workflow-ൽ Secrets ശൂന്യമാണോ, URL-ൽ അധിക path ഉണ്ടോ എന്ന് പരിശോധിക്കുന്ന
   validation ചേർത്തു.

## GitHub Secrets ക്രമീകരണം

GitHub Repository → Settings → Secrets and variables → Actions → Repository secrets

`SUPABASE_URL`-ന്റെ value:

`https://xeorjokhifalfrgcxxst.supabase.co`

`SUPABASE_ANON_KEY`-ന്റെ value:
Supabase Dashboard-ൽ നിന്നുള്ള `sb_publishable_` key.

**Service-role / `sb_secret_` key ഒരിക്കലും Flutter app-ൽ ഉപയോഗിക്കരുത്.**

## പുതിയ APK Build ചെയ്യുന്നത്

1. ZIP extract ചെയ്യുക.
2. ഇതിലെ project files-നെ GitHub Repository-യിലെ പഴയ files-ന് പകരം upload/commit ചെയ്യുക.
3. GitHub → Actions തുറക്കുക.
4. `Build Flutter Billing Android APK` തിരഞ്ഞെടുക്കുക.
5. `Run workflow` അമർത്തുക.
6. Build വിജയിച്ചാൽ `flutter-billing-release-apk` artifact download ചെയ്യുക.
7. പുതിയ APK install ചെയ്ത് Staff Directory → Cloud Sign in പരിശോധിക്കുക.

**Data സുരക്ഷാ മുന്നറിയിപ്പ്:** `android/app/build.gradle.kts`-ൽ നിലവിലെ Release
APK debug signing configuration ഉപയോഗിച്ചാണ് sign ചെയ്യുന്നത്. GitHub Actions-ലെ
ഓരോ പുതിയ runner-ലും debug signing key വ്യത്യസ്തമായിരിക്കാം. അതിനാൽ പുതിയ APK
പഴയ APK-യുടെ മുകളിൽ install ചെയ്യുമ്പോൾ signature mismatch വരാൻ സാധ്യതയുണ്ട്.
അങ്ങനെ വന്നാൽ പഴയ app uninstall ചെയ്യരുത്. ആദ്യം app-ിലെ JSON Backup export ചെയ്ത്
ഫോണിന് പുറത്തു സൂക്ഷിക്കുക. സ്ഥിരമായ release signing key configure ചെയ്യാതെ
uninstall ചെയ്താൽ local app data നഷ്ടപ്പെടാം.

## Cloud Sync-നുള്ള അധിക Supabase നിബന്ധന

ഈ project-ന്റെ sync code authenticated user-ന്റെ trusted
`app_metadata.org_id` ആവശ്യപ്പെടുന്നു. Login വിജയിച്ചിട്ടും Sync പരാജയപ്പെട്ടാൽ,
supervisor user-ന് `app_metadata.org_id` നൽകിയിട്ടുണ്ടോ എന്നും
`supabase/schema.sql` Supabase project-ൽ apply ചെയ്തിട്ടുണ്ടോ എന്നും പരിശോധിക്കുക.

## പരിശോധനയുടെ പരിധി

ഈ runtime-ൽ Flutter/Dart SDK ലഭ്യമല്ലാത്തതിനാൽ ഇവിടെ `flutter analyze`,
`flutter test`, Android Release Build എന്നിവ പ്രവർത്തിപ്പിക്കാൻ കഴിഞ്ഞിട്ടില്ല.
XML, workflow YAML, source configuration എന്നിവ static ആയി പരിശോധിച്ചിട്ടുണ്ട്.
GitHub Actions-ലെ build ആണ് Dart compile/test validation നൽകുക.

INTERNET permission ചേർത്തിട്ടും `Failed host lookup` തുടരുകയാണെങ്കിൽ,
അതേ ഫോണിൽ Wi-Fi / mobile data മാറ്റി പരിശോധിക്കുക. VPN, ad-blocker, Private DNS
ഉപയോഗിക്കുന്നുണ്ടെങ്കിൽ താൽക്കാലികമായി ഓഫ് ചെയ്ത് വീണ്ടും പരീക്ഷിക്കുക.


---

<a id="supabase-setup-malayalam"></a>

# SUPABASE_SETUP_MALAYALAM.md

# CaterPro Supabase Setup (Malayalam)

## App-ന്റെ save/sync രീതി

1. Save അമർത്തുമ്പോൾ ആദ്യം data ഫോണിന്റെ/browser-ന്റെ local storage-ൽ save ചെയ്യും.
2. അതിനു ശേഷം pending cloud-sync queue-യിൽ ആ record ചേർക്കും.
3. Supabase login/network/configuration ശരിയാണെങ്കിൽ cloud-ലേക്ക് sync ചെയ്യാൻ ശ്രമിക്കും.
4. Sync പരാജയപ്പെട്ടാൽ pending item local storage-ൽ തുടരും; app restart/sign-in സമയത്തും signed-in ആയിരിക്കുമ്പോൾ ഏകദേശം 30 സെക്കൻഡ് ഇടവേളകളിലും retry ചെയ്യും.
5. App-ൽ local save വിജയിച്ചാലും cloud sync വിജയിച്ചുവെന്ന് അർത്ഥമില്ല. Cloud sync ഉറപ്പാക്കാൻ `Other → Cloud sign in` വഴി sign in ചെയ്ത് pending queue വിജയകരമായി തീർന്നിട്ടുണ്ടെന്ന് പരിശോധിക്കുക.

## 1. SQL schema സജ്ജമാക്കുക

1. Supabase Dashboard തുറന്ന് നിന്റെ project തിരഞ്ഞെടുക്കുക.
2. **SQL Editor → New query** തുറക്കുക.
3. Repository-യിലെ `supabase/schema.sql` മുഴുവൻ copy ചെയ്ത് SQL Editor-ൽ paste ചെയ്യുക.
4. **Run** അമർത്തുക. Error വന്നാൽ അത് പരിഹരിക്കുന്നതുവരെ app-ൽ cloud sync പരീക്ഷിക്കരുത്.

ഈ schema `master_staff`, `event_bills`, `inventory_counts`, `event_settlements` tables-ഉം organization അടിസ്ഥാനത്തിലുള്ള RLS policies-ഉം സൃഷ്ടിക്കുന്നു.

## 2. Supervisor account, organization ID

1. Supabase Dashboard → **Authentication → Users** തുറക്കുക.
2. നിനക്കായി supervisor user സൃഷ്ടിക്കുക (Sign up enabled ആണെങ്കിൽ app-ൽ sign up ചെയ്യാനും കഴിയും; production-ൽ അറിയാത്തവർക്ക് account ഉണ്ടാക്കാൻ അനുവദിക്കരുത്).
3. `org_id` എന്ന trusted **app_metadata** value ഒരു valid UUID ആയിരിക്കണം. ഉദാഹരണ UUID മാത്രം: `11111111-1111-4111-8111-111111111111` — സ്വന്തം organization-ന് പുതിയ UUID സൃഷ്ടിക്കുക; ഈ example production-ൽ ഉപയോഗിക്കരുത്.
4. Supabase-ന്റെ trusted admin mechanism ഉപയോഗിച്ച് ആ UUID supervisor user-ന്റെ `app_metadata.org_id`-ൽ സജ്ജമാക്കുക. User-editable `user_metadata`-ൽ വെച്ചാൽ ഈ RLS policy അത് അംഗീകരിക്കില്ല.
5. App-ൽ ആ supervisor account ഉപയോഗിച്ച് sign in ചെയ്യുക.

**Security:** `service_role` / `sb_secret_...` key client app-ലോ GitHub-ലോ ഒരിക്കലും ഇടരുത്. `app_metadata.org_id` മാറ്റാൻ service-role/admin access ആവശ്യമായാൽ അത് server-side/admin tool-ൽ മാത്രം ашигിക്കുക.

## 3. URL, public key ഉപയോഗിച്ച് Flutter പ്രവർത്തിപ്പിക്കുക

Project URL-യും publishable/anon public key-യും terminal command-ൽ നൽകുക. ഇവിടെ placeholder values നിന്റെ സ്വന്തം values കൊണ്ട് മാറ്റണം; chat-ൽ key അയക്കേണ്ടതില്ല.

### Windows PowerShell

```powershell
flutter pub get
flutter run --dart-define=SUPABASE_URL="https://YOUR_PROJECT.supabase.co" --dart-define=SUPABASE_ANON_KEY="YOUR_PUBLISHABLE_OR_ANON_KEY"
```

Release APK:

```powershell
flutter build apk --release --dart-define=SUPABASE_URL="https://YOUR_PROJECT.supabase.co" --dart-define=SUPABASE_ANON_KEY="YOUR_PUBLISHABLE_OR_ANON_KEY"
```

`SUPABASE_ANON_KEY` എന്ന പേരാണ് code ഉപയോഗിക്കുന്നത്; Supabase dashboard-ൽ കിട്ടുന്ന client-side publishable/anon public key ആണ് value. Secret/service-role key ഉപയോഗിക്കരുത്.

## 4. GitHub Pages ഉപയോഗിക്കുന്നുവെങ്കിൽ

GitHub repository → **Settings → Secrets and variables → Actions**-ൽ രണ്ട് repository secrets ചേർക്കുക:

- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`

ശേഷം `main` branch-ലേക്ക് push ചെയ്യുക അല്ലെങ്കിൽ Actions workflow manually run ചെയ്യുക. Workflow-ൽ `/billing_app/` base path ഉപയോഗിക്കുന്നു.

## 5. നിർബന്ധമായും test ചെയ്യുക

1. Cloud sign in ചെയ്യുക.
2. ഒരു test event, staff record, inventory update, settlement എന്നിവ save ചെയ്യുക.
3. Supabase Table Editor-ൽ records എത്തിയിട്ടുണ്ടോ പരിശോധിക്കുക.
4. Internet താൽക്കാലികമായി ഓഫ് ചെയ്ത് മറ്റൊരു test update save ചെയ്യുക; local app-ൽ data നിലനിൽക്കുന്നുണ്ടെന്ന് ഉറപ്പാക്കുക.
5. Internet തിരികെ ഓൺ ചെയ്യുക; pending queue retry ചെയ്യാൻ അനുവദിക്കുക.
6. മറ്റൊരു device/browser-ൽ അതേ organization account ഉപയോഗിച്ച് sign in ചെയ്ത് data പരിശോധിക്കുക.
7. രണ്ട് വ്യത്യസ്ത organization accounts ഉപയോഗിച്ച് RLS test ചെയ്യുക; മറ്റൊരു organization-ന്റെ records ഒരിക്കലും ലഭിക്കരുത്.
8. Production-ന് മുമ്പ് JSON backup export ചെയ്ത് വേറൊരു സ്ഥലത്ത് സൂക്ഷിക്കുക.

## പ്രധാന പരിമിതികൾ

- Local storage `SharedPreferences` ആണ്; app data clear/uninstall ചെയ്താൽ device-ലെ local copy നഷ്ടപ്പെടാം. Cloud sync/backup വിജയിച്ചിട്ടുണ്ടെന്ന് പരിശോധിക്കുക.
- ഈ schema-യിൽ organization-ന് ഒരു event bill per date മാത്രമേ cloud-ൽ store ചെയ്യാൻ കഴിയൂ (`unique (organization_id, event_date)`).
- Browser/device-ൽ offline state-ൽ save ചെയ്ത data cloud-ലേക്ക് sync වීමට app-ൽ valid login/session தேவை.
- Sync queue failed item-കൾ സൂക്ഷിക്കുകയും retry ചെയ്യുകയും ചെയ്യും; എന്നാൽ database schema/RLS/auth error ഉണ്ടെങ്കിൽ അത് സ്വയം പരിഹരിക്കില്ല.


---

<a id="supabase-staff-sync-setup"></a>

# SUPABASE_STAFF_SYNC_SETUP.md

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


---

<a id="update-2026-11-04"></a>

# UPDATE_2026_11_04.md

# CaterPro UI and workflow update — 2026-11-04

- Reporting attendance now toggles between Present (green check) and Absent (red); blank attendance is treated and displayed as Absent.
- Reporting summary metric cards and count strip have reduced vertical padding; attendance changes trigger an immediate screen rebuild and auto-save.
- Removed the large Event Billing Overview banner from Outing Billing and tightened the venue/date/expense details card.
- Removed the Dashboard Event Management Open button; the complete Event Management card is now tappable.
- Event cards show the event name and site clearly. Tapping an event opens a copyable Event Details summary with date, site, Boys, SP, CP, Hosting, Total Staff and Total TA. Bill management remains available from the event overflow menu.
- Dark theme now uses a true black scaffold/app bar and near-black surfaces, with dark-compatible reporting and outing row backgrounds.
- Gradle wrapper remains set to Gradle 8.14.3, Android Gradle Plugin 8.11.1, Kotlin 2.2.20, Java 17 and compileSdk 36.

Flutter SDK was not available in this editing environment, so `flutter analyze`, `flutter test`, and release APK build have not been executed here. Verify them in GitHub Actions after pushing.


---

<a id="update-2026-11-04-ui-fix"></a>

# UPDATE_2026_11_04_UI_FIX.md

# Cater Pro UI update — 2026-11-04

## Changes implemented
- Replaced the six-destination bottom navigation with five destinations: Reporting, Outing, Dashboard, Manage and Events.
- Added a More bottom sheet with Calendar access; the Calendar screen remains in the existing IndexedStack and its state is retained.
- Kept the existing page indexes, bill loading, auto-save callbacks, event navigation and staff/billing workflows intact.
- Updated the dark theme foundation to the requested navy/lavender palette and made dark mode the default for new installs and previously selected System mode. An explicitly selected Light mode is still respected.
- Redesigned Events into a compact two-column grid. Each event tile shows only Site Name and Date; tapping opens the requested Event Details / Staff Count / Total TA summary.
- Preserved the existing event overflow actions: Open Bill / Manage Staff, Edit and Delete.
- Updated Calendar cards, dialogs and text colors to use the active theme instead of forcing white surfaces.
- Removed the invalid const use on the Outing Billing row decoration that was reported by the supplied analyzer log.
- Updated widget tests for the five-destination navigation and Calendar in More.

## Verification
- ZIP contents and source files were inspected.
- Flutter/Dart SDK is not installed in this editing environment, so `flutter analyze`, `flutter test`, and release APK build could not be run here.
- Run the GitHub Actions workflow after pushing this source ZIP's contents. The workflow will still fail if any additional compile-time issue remains; do not treat this note as a successful build claim.

## Important
No model, calculation, storage, PDF, WhatsApp or Supabase service implementation was intentionally changed.


---

<a id="upgrade-plan"></a>

# UPGRADE_PLAN.md

# Staff Billing Platform — Upgrade Status

## Implemented in the current source

- Four primary areas: Reporting, Outing, Calendar, and Other.
- Local-first event billing/archive with a durable pending-sync queue for Supabase synchronization.
- Manpower directory and strict normalized **Name + Phone** wage suggestion matching. Suggestions do not change the ₹430 default until a supervisor taps the amber chip.
- Outing named Other Expense rows and PDF breakdown.
- Calendar JSON backup/restore with legacy bill-only backup compatibility.
- Other Operations Hub with overview metrics, master inventory, station allocation matrix, and date-based SP/CP settlement allowances.
- Calculation PDF with SP/CP tables, expense balance panel, totals, and signature lines.
- Supabase organization-scoped RLS schema and optional build-time URL/anon-key configuration. Local writes are queued before cloud sync; failed syncs persist and retry while signed in.
- GitHub Pages workflow using `/billing_app/` base href, now with a Flutter test step and optional Supabase Actions secrets.
- Restore validation now parses all backup sections before writing, rejecting malformed archives before replacing existing records.

## Deployment setup still required

1. In GitHub repository Settings → Pages, use GitHub Actions as the deployment source.
2. For cloud sync on the website, add Actions secrets `SUPABASE_URL` and `SUPABASE_ANON_KEY`. Leave them unset only if local/offline mode is intended.
3. In Supabase, apply `supabase/schema.sql`, configure Auth, and assign trusted `app_metadata.org_id` to the supervisor user.
4. Confirm the cloud schema's one-event-per-organization-per-date rule matches operational needs.

## Validation required before production

This environment does not include the Flutter/Dart SDK, so Flutter analysis, tests, and web build could not be executed here. Run these commands on a machine with the compatible SDK:

```bash
flutter pub get
dart format lib test
flutter analyze
flutter test
flutter build web --release --base-href /billing_app/
```

Then test restore using a copy of real data and verify Supabase RLS with two separate test organizations. Do not deploy service-role keys to any client. JSON export is not a direct Google Drive API integration; copy the exported file to an external backup location.

## Staff advance rules (how the numbers work)

- Outstanding balance = advances + adjustments(+) − wage deductions − adjustments(−). It is always recomputed from the ledger; no balance is stored.
- Wage payable for an event is the app's existing per-row rule (wage − minus + TA, present staff only). The advance module reads it and never changes it.
- A deduction cannot exceed the outstanding advance or the wage payable, and only one active deduction can exist per staff member per event. To change one, void it (with reason) and record a new one.
- Staff are identified by normalised phone number, the same key as the Staff Directory. Staff without a phone number cannot receive tracked advances.
- Manual adjustments and voids need an approver name and a reason. The app has no user roles yet, so this is a recorded accountability step, not access control.

## UI/UX redesign notes

- `lib/theme/app_theme.dart` – dark/light themes (emerald/mint accents) and the shared page transition.
- `lib/widgets/animation_kit.dart` – animation + component kit (FadeSlideIn, PressScale, PremiumCard, AnimatedCounter, AnimatedProgressBar, AnimatedBarChart, SkeletonBox, AnimatedEmptyState, StatusBadge, SectionHeader). All animations honour the system reduced-motion setting.
- `lib/widgets/premium_nav_bar.dart`, `lib/widgets/splash_overlay.dart` – animated bottom navigation and launch splash.
- `lib/screens/settings_screen.dart` – Settings page (theme, JSON backup/restore, cloud account/sync status).
- `lib/services/cloud_sync_service.dart` – the existing cloud pull/push routine moved verbatim out of the Staff Directory screen so Settings can call it.
- No calculation formulas, models, storage keys or Supabase schemas were changed. No new package dependencies were added.
- The app has no local-notification implementation, so none was added or changed.
