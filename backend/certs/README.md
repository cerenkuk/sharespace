# Supabase database CA

Public Supabase Root 2021 CA, used only for PostgreSQL certificate verification.

Source: https://supabase-downloads.s3-ap-southeast-1.amazonaws.com/prod/ssl/prod-ca-2021.crt
Official dashboard source: https://github.com/supabase/supabase/blob/c5fa32799e22bbef6f812ac7ef575a43e513486d/apps/studio/hooks/custom-content/custom-content.json
Official usage: https://supabase.com/docs/guides/database/psql

SHA-256 fingerprint:
`80:70:25:AD:50:D4:ED:21:9D:2C:9C:7D:29:9C:00:4F:82:4E:B0:0C:F7:F6:5A:FE:F6:07:D0:7B:72:E6:CA:FA`

The image sets `PGSSLROOTCERT=/app/certs/supabase-ca.crt`. Keep `SSL Mode=VerifyFull`; do not use Trust Server Certificate or disable certificate validation. OpenSSL verified the shared pooler's chain and hostname with this CA. This is a public certificate, not a private key or credential.
