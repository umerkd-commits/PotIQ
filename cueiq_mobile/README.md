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

## Checks

```sh
flutter analyze
flutter test
```
