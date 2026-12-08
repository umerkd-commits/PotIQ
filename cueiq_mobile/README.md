# PotIQ player app

Flutter application for PotIQ players. Club management is not part of this app.

## Run

```sh
cp env.example.json env.json
```

Edit `env.json` with the Supabase project URL and the anon key. Do not put the service-role key in that file. `env.json` is gitignored.

```sh
flutter run --dart-define-from-file=env.json
```

Without those values the app opens a setup screen and does not call Supabase.

For isolated local Supabase development, keep `local_env.json` separate from
`env.json`. The included `local_env.example.json` documents its two public
values. The iOS simulator can use the host loopback URL. Android emulators
must use `http://10.0.2.2:54321` to reach Supabase running on the host; create
an ignored `local_env_android.json` with that URL and the same local anon key,
then pass it to `--dart-define-from-file`. Physical devices need a reachable
host address on the same network; `127.0.0.1` points back to the device.

## Private beta builds

Do not use any local configuration file for TestFlight or tester distribution.
Create an ignored `beta_env.json` from `beta_env.example.json` only after the
isolated hosted Supabase project is confirmed. It must contain that project's
HTTPS URL, its public anon/publishable client key, and the existing platform
RevenueCat public SDK keys. Never add a service-role key or webhook secret.
The file is ignored by Git and should remain only on the build machine.

Use the beta config explicitly for both platforms:

```sh
flutter build ipa --release --dart-define-from-file=beta_env.json
flutter build apk --debug --dart-define-from-file=beta_env.json
```

The Android debug APK can be sideloaded for manual beta testing without Google
Play Console. Confirm the beta Supabase URL is hosted HTTPS before building;
`local_env.json`, `local_env_android.json`, and `local_android_env.json` are
local/emulator configs and must not be used in external builds. Do not upload
or submit a build without explicit approval.

Standard snooker schema is tracked under `supabase/migrations/`. Apply or deploy migrations only to the explicitly approved target, after reviewing the ordered migration procedure in the project runbook; do not paste migrations into a hosted project by default. The app uses only the anon key. Add `potiq://login-callback` as an Authentication redirect URL for email confirmation.

## Checks

```sh
flutter analyze
flutter test
```
