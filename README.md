# mobil-proje

Android Studio ile geliştirilen ekip mobil uygulama projesi.

## ShareSpace

ShareSpace is a Flutter and ASP.NET Core platform for secure peer-to-peer item rentals.

Production persistence uses PostgreSQL and Entity Framework Core. See
`docs/postgresql-setup.md` for local configuration. QR verification services are
implemented; authenticated QR HTTP endpoints and mobile scanning remain pending.

## Repository layout

- `backend/src/ShareSpace.Api`: ASP.NET Core API
- `backend/tests/ShareSpace.Api.Tests`: unit tests
- `mobile`: Flutter client
- `docs`: architecture and delivery notes

## Current module

Branch `feature/reservation-qr-image-processing` contains reservation creation,
lists, owner demo decisions, QR display/scanning, delivery/return lifecycle records,
photo evidence, damage reports and the FastAPI/OpenCV comparison prototype.
See `docs/module-handoff.md` for integration boundaries and deferred manual tests.
Real JWT/owner integration requires the other team's modules.

## Local verification

```powershell
dotnet test backend/ShareSpace.sln
```
