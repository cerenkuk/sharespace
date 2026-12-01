# Reservation module handoff

## Implemented development workflow

Flutter creates/lists/cancels reservations and exposes an owner demo inbox.
Approved reservations can issue a five-minute one-use delivery QR, upload delivery
photos, and transition to Active when verified. Active rentals can upload return
photos, report damage, compare images and complete through a return QR.
Lifecycle records and photos/reports are persisted through EF Core/PostgreSQL.

All `/api/demo/*` routes return 404 outside Development. They use the fixed demo
item and renter and DO NOT provide authentication or real owner verification.
Do not expose this development API to the public Internet.

## Local services

- API: `http://localhost:5125`
- Android emulator host alias: `http://10.0.2.2:5125`
- PostgreSQL host port: `55432` (container `5432`)
- Comparison service: `http://localhost:8001`
- `docker compose up -d --build` starts the comparison service and PostgreSQL.
- Supply `SHARESPACE_DB_PASSWORD` through the shell; never commit passwords.
- Start the API with `ConnectionStrings__ShareSpace` supplied in its environment.
- API startup applies EF migrations. Existing data is preserved by additive migrations.
- The PostgreSQL overlap guard requires `btree_gist` extension privileges. If old
  data already overlaps, resolve those records before applying the constraint.
  The migration deliberately fails rather than deleting conflicting data.

Images live outside the web root under API `uploads/`, with generated names.
The demo accepts JPEG/PNG files up to 10 MB. Before storage, the Python validation
endpoint decodes the image and checks dimensions (minimum side 64 pixels,
maximum 30 million pixels). Uploads require the image service to be available.
Production integration needs authenticated file access, retention and storage backups.

## Integration work requiring the other branches

Replace demo identities with verified JWT claims. Resolve owners from the listing
module, not a client-supplied owner ID. Restrict reads and status actions to the
appropriate party. Agree the user/item ID types, owner permissions, database
context and migration ownership with the team. Existing reservation endpoints
still need this authorization before production.

FCM/SignalR are the fourth member's integration: publish reservation decisions and
delivery/return events through their agreed notification contracts.

## Image comparison limitations

ORB + RANSAC aligns textured images; SSIM detects visible differences within shared
coverage. Weak texture, viewpoint, lighting, moved backgrounds or occlusion can
produce inconclusive or false-positive results. Red boxes support human review;
the service never decides liability or deducts deposits. Use controlled photo
angles and a labeled evaluation set before reporting accuracy.

## Manual test pack (partially completed)

1. Create, reject/approve, cancel and rebook through mobile.
2. Capture the delivery photo while Approved. In Rezervasyonlarım, show the QR
   on one screen. In Gelen talepler, open the scanner for that reservation on
   the other device and scan it once.
3. Confirm Active, DeliveryRecord and RentalTransaction; reject QR replay.
4. Capture return photo, add damage report and compare paired images.
5. Repeat the two-screen workflow for the return QR and confirm Completed
   and ReturnRecord.
6. Test expired/invalid QR, rejected camera permission, offline API, missing
   comparison service, invalid upload and oversized image.
7. Repeat on a real Android phone; iOS build requires macOS/Xcode.

QR camera testing needs a second screen showing the issued QR. Development
identity handling is a single-demo-party prototype, not two-party authorization.

## Automated verification of this package

- Backend: 13 tests, including persisted delivery/return and QR replay checks.
- Flutter: 3 tests (reservation form state and HTTP request/conflict behavior).
- Image comparison: 5 tests (identical, changed, textureless, corrupt and valid uploads).
- Dart analysis: no issues.
- Android debug APK built successfully on 2026-11-28 using the Windows Flutter
  and Android SDK toolchain. Output: `mobile/build/app/outputs/flutter-apk/app-debug.apk`.
  Physical Android camera capture, photo upload, delivery QR and return QR were
  manually exercised on OPPO Reno5 Lite (Android 13) on 2026-11-28.
- iOS: platform files and camera/photo usage descriptions included; build not
  executed on Windows and requires macOS/Xcode.
- All four PostgreSQL migrations and the overlap exclusion constraint were verified
  in the local container on 2026-11-28.
- A live API/PostgreSQL/FastAPI check completed reservation creation, approval,
  delivery photo, single-use delivery QR, return photo, damage report, image
  comparison and return QR. Persisted status was Completed with delivery/return
  records and a closed rental transaction. Invalid JPEG data was rejected.
- Two concurrent requests for the same item and dates returned 201 and 409.
- Physical-phone checks also confirmed Completed status, retained delivery/return
  photos, and persisted damage-report descriptions after completion.
- A live mismatched-reservation QR request was rejected with HTTP 404 without
  modifying rental state. Automated tests cover replay, expiry, wrong user,
  purpose and token. Backend 13, Flutter 3 and Python 5 tests passed again.
- QR verification now reconciles rental status after a failed response, avoiding
  a misleading failure when the server has already completed the transition.
  Invalid QR payloads still fail before submission. The earlier phone error's
  exact cause was not established; Completed status was verified separately.
- USB testing requires `adb reverse tcp:5125 tcp:5125` after a disconnected or
  restarted debugging session. QR connection failures now identify connectivity.
- Actual scene comparison displayed background/hand differences on an undamaged
  mouse. The new selected-region workflow below reduces outside-background
  influence; accuracy evaluation on labeled real scenes remains outstanding.

## Selected-region image comparison (2026-11-28)

- Flutter now asks the user to draw an object rectangle in each photo before
  comparison. The displayed image excludes letterboxing from normalized coordinates;
  reverse drags and out-of-bounds drags are supported. Select the same complete
  object face in both images, with as little hand/background as possible.
- `POST /api/demo/evidence/{reservationId}/compare` accepts an optional JSON body:
  `beforePhotoId`, `afterPhotoId`, `before` and `after`. Each region contains
  normalized `x`, `y`, `width`, `height` in [0,1]. A missing body retains legacy
  whole-image comparison. Flutter always sends selected regions and both IDs.
- The API checks bounds and both latest photo IDs; stale selections return 409.
  Regions are forwarded as `before_region` / `after_region` multipart JSON fields.
  Python checks a minimum 64-pixel side after resizing the whole image to max 1200.
  Original photos are never modified; no database migration is needed.
- ORB/RANSAC now operates on cropped regions. Inlier spatial coverage, projected
  quadrilateral geometry and overlap are checked. Small global exposure shifts are
  compensated; large lighting or scene changes yield `inconclusive`, requiring
  manual review. Large damage can also produce this result; it is not cleared.
- `boxes`, `imageWidth` and `imageHeight` refer to the cropped delivery coordinate
  frame. `annotatedImageBase64` is the aligned cropped return photo.
  `comparisonScope=selected_regions` identifies successful scoped results.
- This is user-assisted region selection, not automatic object segmentation.
  Background or hands left inside a selected rectangle can still cause false
  positives. No similarity value is a calibrated probability of damage.
- Regression checks: 18 backend, 5 Flutter and 13 Python tests passed. New checks
  cover changed backgrounds with unchanged objects, preserved object changes,
  independent crop positions, exposure shifts, large changes, invalid/tiny regions,
  coordinate mapping and stale photo IDs. Dart analysis is clean.
- Live API/PostgreSQL/Python checks verified selected comparisons and 400/409
  rejection paths; actual multipart parsing excluded a synthetic changed background.
  An existing mouse photo pair with a trial crop returned `localized_matches`
  rather than unreliable boxes. Phone verification of the new selector is pending.
- Alignment reference: [OpenCV feature matching and homography](https://docs.opencv.org/4.x/d7/dff/tutorial_feature_homography.html).

## Mobile usability update (2026-11-28)

- Shared navy/lavender theme with a gradient home card, consistent cards, distinct
  success/waiting/error status colors, and human-readable
  Turkish dates replace raw status names and ISO timestamps. Official Flutter
  localizations also translate the date picker and system dialogs into Turkish.
- Home separates renter actions (Kiralamalarım ve fotoğraflarım) and the owner
  demo inbox (Gelen talepler ve QR okutma). The current listing remains an explicit
  demo item; real listing metadata still requires integration with the listing module.
- Rental cards open the photo/workflow page directly, with an optional active-only
  filter. Reservation details and cancellation remain separate actions.
- The workflow page shows latest delivery/return thumbnails, lifecycle progress,
  comparison results and a separate QR step. Notes/history live in expandable
  sections. Delivery comparison is hidden until return is relevant; renter QR
  display requires a photo for that stage in the UI. Existing backend rules are
  unchanged: this UI requirement is not a server-side evidence policy.
- QR pages explicitly distinguish renter code display from owner camera scanning.
  Owner scanning refreshes the reservation first and shows a result message.
  Completed rentals have no QR action. This remains a development role simulation,
  not implemented JWT owner authorization.
- Region selection now shades the excluded area, offers reset and uses plain
  language instead of pixel-size instructions. Comparison results scroll into view.
  Canceling photo selection no longer displays an incorrect upload success message.
- Seven Flutter tests passed, including narrow-screen/large-text completed-rental
  notes and disabled delivery QR before a photo exists. Dart analysis is clean.
  The UI APK was built and installed on the physical Android phone. New comparison
  accuracy was not claimed from the user's screenshot, which showed a QR page.

## Widespread-difference quality guard (2026-11-28)

- A subsequent real comparison screenshot showed boxes around the mouse outline,
  wheel and reflective surface despite full-object selection. Region selection
  alone cannot make a single homography valid for a curved reflective object.
- Before annotation, a bounding rectangle covering over 60% of the crop, or
  changes occupying over 10% of valid pixels in at least six cells of a 3x3 grid,
  now yields `inconclusive` / `distributed_differences`. No red-box image is
  returned. This is a conservative heuristic, not a calibrated damage classifier.
- Large or multiple genuine defects can also trigger this guard. The UI explicitly
  asks for manual inspection and never treats an inconclusive result as no damage.
- Fifteen Python tests pass, including thin outline changes and widespread changes
  becoming inconclusive while localized changes remain marked.
- Local evaluation of the existing mouse pair used 16 full-object crop variants:
  11 prior boxed outputs became inconclusive; four were already inconclusive for
  localized matches and one for large scene change. These crops approximate full
  object selection; the exact phone selection was not logged. This is a regression
  observation on one pair, not an accuracy estimate or a labeled evaluation set.
- Real user photos were kept outside the repository and were not committed.

## Illumination-resistant structure comparison (2026-11-28)

- `photometry.py` removes smooth log-intensity shading at two relative spatial
  scales, with normalized convolution restricted to common valid pixels. A robust
  single global contrast scale reduces gamma differences; fitting a per-pixel warp
  or per-pixel intensity mapping is deliberately avoided to preserve local marks.
- CLAHE stabilizes feature matching. Candidate regions require both normalized
  structural dissimilarity and local-detail contrast. Connected pixel components
  replace contour-area/opening filtering so thin scratches are retained.
- Extreme changes in clipped dark/bright pixels yield `lost_surface_detail`:
  normalization cannot reconstruct missing image information. Existing spatial,
  overlap, geometry and widespread-difference review gates remain enabled.
- Successful results include `comparisonMethod=multiscale_log_structure_v1`.
  `similarity` now measures normalized structure, while `rawSimilarity` reports
  uncorrected grayscale SSIM. Neither is a damage probability; clients must not
  compare similarity scores across method versions as if they were equivalent.
- Twenty Python tests pass. Controlled regressions cover exposure, smooth shading,
  a soft hotspot, gamma, 2/3-pixel dark lines, 25-pixel dark patches and clipping.
  Those synthetic defects do not establish performance on physical scratches.
- A before/after benchmark on a generated texture and a cropped real mouse photo,
  each with four synthetic lighting transforms, improved box-free comparison of
  unchanged surfaces from 5/8 to 8/8 and synthetic scratch localization from 6/8 to
  8/8. These are local regression counts, not population accuracy. Real photos stay
  outside the repository. Broader labeled evaluation is still required.
- The original pair of independently captured mouse images still returns
  `distributed_differences` for the trial crop: illumination handling improved, but
  viewpoint/curved-surface registration is not solved. Strong reflections, sharp
  cast shadows, smooth stains and color-only damage remain important limitations.
  A box-free result means no detected structural candidate, never damage-free.
- Docker packaging includes the new module. No database/API credential changes
  or external AI service are introduced.
- Method background: [MIT Computational Photography: illumination effects](https://people.csail.mit.edu/fredo/comp-photo-book/08-single-image-computational-photography-09-illumination-related-effects-in-a-single-image.html).

## QR error-message follow-up (2026-11-28)

- A reported verification failure was followed by a read-only check showing the
  latest demo reservation Active and its delivery token consumed at 22:34 local.
  Delivery therefore persisted; the exact cause of the reported UI message was
  not established. No rental status was manually changed during diagnosis.
- QR API calls now distinguish missing-record (404), invalid-input (400) and
  used/expired/state-conflict (409) responses with actionable Turkish messages.
  `ReservationApiException.statusCode` retains the response code without exposing
  QR contents. The existing status reconciliation after verification is retained.
- Nine Flutter tests pass, including HTTP 404/409 QR message checks; analysis clean.

## Low-texture registration follow-up (2026-11-28)

- The latest fixed-background mouse pair is a different pair from the earlier
  hand-held images. It was inspected separately. Both new photos compare with
  themselves without boxes. Approximate full-object crops of the independent
  pair still have surface differences, despite a strong whole-area appearance match.
- `alignment.py` retains ORB/RANSAC and adds selected-region-only affine ECC when
  feature evidence is insufficient or localized. ECC must converge above 0.97
  correlation, pass intensity-variation, bounded scale/shear/translation and overlap
  checks. The surface comparison also requires mean normalized SSIM >= 0.96 for
  fallback registration; otherwise it returns `surface_alignment_uncertain`.
  These are conservative engineering gates, not calibrated accuracy/confidence.
- No local deformation is fitted. New-mark tests verify that the global affine
  registration does not erase the tested localized defect.
- When whole-area ECC supports appearance similarity but surface comparison is
  still inconclusive, `overallAppearance=similar` distinguishes general appearance
  from surface-condition certainty. This is not an identity or damage-free verdict.
- Flutter explains that localized feature evidence does not mean a small selection.
  Inconclusive results lead to the existing photo previews rather than repeated
  instructions to resize the crop. A similar-appearance result has its own heading.
- Twenty-five Python tests pass, including identical low-texture shapes, translation
  plus exposure, preservation of a new mark, rejection of uniform/unrelated images,
  and the previous lighting checks. Docker includes `alignment.py`.
- The real photo checks used approximate full-object crops, not logged exact phone
  coordinates. Surface-condition evaluation on independent captures is still limited.
- Algorithm reference: [OpenCV ECC registration](https://legacy-docs.opencv.org/4.x/dc/d6b/group__video__track.html).

## Repeatable evaluation (2026-12-01)

Use `services/image-comparison/evaluation.example.json` as the manifest format.
Store real photos and the working manifest outside the repository. Photo paths
are resolved relative to that manifest. Labels are user-supplied `unchanged`,
`changed` or `unlabeled`; `beforeRegion` and `afterRegion` are optional normalized
regions using the same contract as the service.

From the image-comparison service directory, run:

```text
python evaluate.py --manifest C:/path/to/dataset.json --output C:/path/to/report.json
```

The report separates compared cases, inconclusive cases, input errors, unchanged
pairs with/without candidates and changed pairs with/without candidates. An
inconclusive pair is never counted as an unchanged success. Candidate presence is
only a pair-level observation: it does not establish correct defect localization
or real-world damage accuracy. Missing files fail with a nonzero exit code and
are not treated as clean comparisons. Reports exclude image data and file paths.

All 28 Python tests pass, including evaluation-count integrity checks. A local
three-case report for the saved mouse photos contains two self-comparisons without
candidates and one independent capture pair that remains inconclusive. Its
`unchanged` label reflects the user's report, not an independently measured truth.
Experiments with foreground separation and tolerant edges were kept outside the
application: neither reliably solved the independent-pair case. The deployed
comparison algorithm was not changed by those experiments.
