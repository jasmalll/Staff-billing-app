# Cloud Sync Password Recovery Setup

The app now includes password-reset email handling and a new-password screen for Android APK and GitHub Pages Web.

## Supabase Dashboard configuration

Open **Authentication → URL Configuration** in the same Supabase project used by this app.

Add both entries under **Redirect URLs**:

- Web: `https://jasmalll.github.io/Flutter-Billing-App/`
- Android: `com.example.billing://reset-password`

The Web URL is derived from `.github/workflows/deploy.yml` (`--base-href /Flutter-Billing-App/`). If the repository's actual GitHub Pages URL differs, use the actual deployed URL instead.

Set **Site URL** to:

`https://jasmalll.github.io/Flutter-Billing-App/`

Save the configuration.

## Email template

In **Authentication → Email Templates → Reset Password**, keep the Supabase recovery confirmation link (`{{ .ConfirmationURL }}`) in the template. Do not replace it with `localhost:3000` or a hard-coded local URL. Supabase will apply the redirect URL supplied by the app after validating the link.

## GitHub Actions secrets

The existing workflows already expect these repository secrets:

- `SUPABASE_URL`
- `SUPABASE_ANON_KEY` (legacy anon key or publishable key; never use service_role)

No secret values are included in this source archive.

## User flow

1. In Settings → Account & cloud sync → Cloud sign in, enter the account email and tap **Forgot password?**.
2. Open the reset email on the same device/browser where the user will complete recovery.
3. Android should open the installed app; Web should return to the GitHub Pages app.
4. Enter and confirm a new password (minimum 8 characters).
5. The app updates the Supabase Auth password and signs out so the user can sign in with the new password.

The recovery link is short-lived and should be requested again if its session expires.
