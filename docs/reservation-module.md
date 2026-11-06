# Reservation, QR and image-processing module

## Scope

1. Reservation request and date selection
2. Incoming request approval or rejection
3. Cancellation and rental lifecycle
4. Opaque, expiring single-use QR hand-off verification
5. Delivery and return photo evidence
6. Damage reports
7. Image alignment and difference-analysis prototype

## Ownership boundaries

This module references users and items by ID only. It does not modify authentication,
profile, listing, messaging or trust-score ownership. Integration contracts will be
introduced through APIs and stable identifiers.

## Delivery order

1. Reservation domain rules and API - complete
2. PostgreSQL mapping and initial EF migration - implemented; live database verification pending
3. Flutter reservation form - in progress
4. QR token lifecycle
5. Delivery/return evidence upload
6. Image comparison worker and review result
7. Integration, security and end-to-end tests
