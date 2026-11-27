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
