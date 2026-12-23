# Physical Android test — 2026-12-18

Debug builds use package `com.sharespace.sharespace_mobile.integrationtest` and label **ShareSpace Test**, allowing installation beside the existing app. Local HTTP is enabled in the debug manifest only.

Build from `mobile`:

```powershell
flutter build apk --debug --dart-define=API_BASE_URL=http://127.0.0.1:5127
adb -d install -r build/app/outputs/flutter-apk/app-debug.apk
```

Run a development API on a local port with a separate test PostgreSQL database, then from the repository root:

```powershell
./scripts/connect-phone-usb.ps1 -HostApiPort 5125
```

Use the actual API port. Reapply forwarding after reconnecting USB. The APK reaches phone loopback port 5127 through ADB; it requires USB and the computer/backend to remain running. This is a development setup. An independently usable APK needs a reachable HTTPS backend.

## Observed device results

OPPO CPH2205, Android 13, real USB device. Dedicated PostgreSQL database and synthetic accounts; existing application and existing database were preserved.

- Installed and launched the separate debug app.
- Registered a user from the phone; verified persisted user through API login.
- Saved phone and biography from profile UI; verified persisted values through API.
- Searched listings, opened an owner-linked item and created a dated reservation from the phone.
- Approved with the actual fixture owner account through API; phone showed delivery readiness.
- Captured delivery and return photos through the device camera, uploaded them and loaded the authenticated delivery reference for the return camera.
- Decoded both QR codes from phone screenshots; confirmed each using the owner JWT through API (HTTP 200). Phone polling automatically left the QR page after confirmation.
- A repeated delivery confirmation returned HTTP 409, as expected for an already used code.

Not verified in this session: owner camera scanner, two simultaneous physical devices, external Firebase push, phone messaging UI, visual comparison result and offline/reconnect scenarios. QR confirmation by API does not establish camera scanner success.

Test photos, JWTs, database credentials, device identifier and local runtime state are excluded from this report and repository.
