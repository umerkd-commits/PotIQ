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

Standard snooker matches need the tables in `supabase/migrations/20261202180000_standard_snooker.sql`. Run that file in the Supabase SQL editor. The app uses the anon key only. Add `potiq://login-callback` as an Authentication redirect URL for email confirmation.

## Checks

```sh
flutter analyze
flutter test
```
