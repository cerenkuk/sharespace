# Cloud integration validation

Backend: https://sharespace-integration-api.onrender.com
Image comparison: https://sharespace-image-comparison.onrender.com
Source branch: `integration/sharespace`. Git `main` was not changed.

## Verified on 2026-12-19

- Render deployment `dep-dcj60lgn74is73ap1l30` became live. HTTPS health returned 200.
- Startup PostgreSQL migrations completed against Supabase with verified TLS.
- Three synthetic users registered and logged in; unauthenticated profile access was rejected.
- Profile updates and profile photos persisted through private Supabase storage.
- Three clearly marked DEMO listings with actual sample photographs are available in the cloud database.
- AI-assisted listing search, favorites, reservations and owner approval worked.
- Delivery and return photo uploads were validated by the cloud image service. Evidence could be retrieved by a participant; anonymous and unrelated-user access was rejected.
- QR tokens were issued and verified through the API; token replay was rejected. Rental reached Completed. Physical camera scanning remains deferred.
- Photo comparison returned a result. Completed-rental reviews and trust calculation worked.
- Messages persisted, retries with the same ID produced one message and one notification, and notification read state persisted.
- A real SignalR `MessageAdded` event was received through a WSS connection.

## Cloud client preparation

Free services can sleep. API request budgets were extended to tolerate startup latency without automatically retrying writes. Image validation/comparison gets a 90-second backend budget and a 120-second mobile budget.

Use `scripts/build-cloud-apk.ps1` to build the arm64 ShareSpace Test APK with the HTTPS backend embedded. It does not install the app. No database password or Supabase server key is embedded in the APK.

The cloud database is separate from previous local phone-test accounts. Register an account in the cloud app; local accounts are not automatically migrated. Network access remains required for server-backed features. Free-service startup can take 50 seconds or longer.

Firebase device push is not configured or verified yet. In-app notifications and WSS messaging were verified. This debug-signed APK is a test artifact, not a store release.
