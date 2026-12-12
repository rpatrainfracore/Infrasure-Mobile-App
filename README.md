# Infrasure-Mobile-App
Infrasure Mobile App

## Run and build

The app reads the central ERP's origin (`ERP_BASE_URL`, e.g. `https://erp.infracore-tech.com`; the API paths are
in `lib/core/network/erp_endpoints.dart`) and its token at build time from `env/erp.json` (gitignored; copy
`env/erp.example.json` and ask the ERP team for the token). A debug run without it stops at startup and says so.

```sh
flutter run --dart-define-from-file=env/erp.json
flutter build apk --release --dart-define-from-file=env/erp.json --obfuscate --split-debug-info=build/symbols
```

### Release build: sync the client icons first

Android cannot make a launcher icon from an image downloaded at run time, so each client's home-screen icon is baked
in at build time from the same `logo_url` the app shows inside. List the clients in `env/clients.json` (gitignored;
copy `env/clients.example.json`, e.g. `["1004"]`), then, for every release:

```sh
pip install pillow numpy                     # once
python tool/sync_client_icons.py             # ERP -> icons, manifest aliases, lib/tenant/client_icons.g.dart
flutter build apk --release --dart-define-from-file=env/erp.json --obfuscate --split-debug-info=build/symbols
```

Commit what the script writes (icons, manifest block, `client_icons.g.dart`; no token is written). The app shows a
client's icon only while the ERP's `logo_path` still equals the one the icon was made from; if the client changes their
logo, Infrasure's icon stays until the next sync + build (the debug log says "icon outdated, rebuild APK"). A client
with no `logo_url` has no icon. The label under the icon is the ERP's `app_label` if it ever sends one, else the text in
the brackets of `client_name` ("… (Dhruvi)" → "Dhruvi"), else the name cut to 12 characters at a word end
(`python tool/sync_client_icons.py --selftest` checks this). On Android 12+ the system splash draws the launched entry's
own icon (the client's from its alias, else Infrasure's) on a neutral page. The icon switches only when the app goes to the background, and goes back to
Infrasure's on logout / Change society.

Keep `build/symbols` from each release to read its crash stack traces (`flutter symbolize`).
VS Code: the launch configurations in `.vscode/launch.json` pass the same flags.
