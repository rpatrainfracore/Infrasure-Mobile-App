# Infrasure-Mobile-App
Infrasure Mobile App

## Run and build

The app reads the central ERP's origin (`ERP_BASE_URL`, e.g. `https://erp.infracore-tech.com`; the API paths are
in `lib/core/network/erp_endpoints.dart`) and its token at build time from `env/erp.json` (gitignored; copy
`env/erp.example.json` and ask the ERP team for the token). A debug run without it stops at startup and says so.
`PROJECT_ID` (optional, default `3` = Infrasure) is the ERP project the app serves: clients of any other project are "not found".

```sh
flutter run --dart-define-from-file=env/erp.json
flutter build apk --release --dart-define-from-file=env/erp.json --obfuscate --split-debug-info=build/symbols
```

Keep `build/symbols` from each release to read its crash stack traces (`flutter symbolize`).
VS Code: the launch configurations in `.vscode/launch.json` pass the same flags.
