# Vendor App Security Audit — Prod Backend Merge (2026-07-05)

Scope: `unieats_vendor` after the prod-schema refactor (branch
`feat/prod-backend-refactor`, uncommitted). Original reference:
`Uni Eats/app_restaurant-main`.

## Fixed during the merge

| # | Finding | Severity | Fix |
|---|---------|----------|-----|
| 1 | **Plaintext password persisted to Firestore.** Original signup wrote `ownerModel.password = password` into `owner/{uid}` (signup_screen_controller.dart L125/L454); `owner_model`/`vendor_model`/`user_model` carried a `password` field through `fromJson`, and owner's `toString()` interpolated it into log-able output. | Critical | Field deleted from all ported models (`lib/data/models/`); no write path exists. **Residual: prod `owner` docs already contain passwords — purge server-side + rules must never allow reading them.** |
| 2 | **Hardcoded Google Maps API key** in original `constant.dart` L59 (`googleMapKey = "AIza…"`), plus a `notificationServerKey` slot. | High | Not ported. Keys belong in platform config with API-key restrictions. |
| 3 | **Wallet read-then-write races.** `updateUserWallet` / `updateOwnerWallet(Debited)` read a profile, added, wrote back — concurrent settlements could lose money; debits could overdraw. | High | Rewritten as Firestore `runTransaction`s in `lib/data/firestore_service.dart`; owner debits reject overdraw. Payout request rolls the debit back if the withdrawal doc write fails. |
| 4 | **Customer PII + raw order docs printed to logs.** Original `getOrderListForStatement` printed vendor id, raw order documents (names, addresses, phone), and the accept flow printed customer id + FCM token. | High | All PII prints stripped in the ported service; error logs carry no document data. (Side-effect bug also fixed: the original's debug `break` meant statements only ever parsed 5 orders.) |
| 5 | **Vendor identity from a compile-time constant.** v2's `kVendorId = 'r001'` selected which restaurant a build represented; mock mode used it as identity. | High | Removed. Restaurant identity now derives only from the authenticated `owner/{uid}` doc (`vendorId`), per session. Mock repositories deleted. |
| 6 | **Mutable collection-name globals** (`static String vendors = …`) — any code could reassign a collection name at runtime. | Medium | Ported as `static const` (`lib/data/collection_name.dart`). |
| 7 | **Env-prefix routing (`AppEnv`) removed** — test/live prefix switching is superseded by the single prod backend; a routing bug can no longer flip datasets mid-session. | Medium | Deleted; all collections are the prod names. |
| 8 | Disabled accounts could still restore a session: `tryAutoSignIn` only checked doc existence. | Medium | `_loadSession` now rejects `owner.active != true` and inactive vendors on every path (password, Google, auto). |

## Residual risks (need action before launch)

1. **CRITICAL — Firebase service-account JSON ships in the APK.**
   `assets/push/service_account.json` (bundled via pubspec `assets/push/`) is
   used for client-side FCM v1 sends (`lib/services/push/`). Git-ignored, but
   anyone can unzip a release APK and extract it. The original app is no
   better (downloads a service account from `settings.jsonFileURL`).
   → Move sends to a Cloud Function (orders `onUpdate` trigger); until then,
   do NOT distribute builds containing this asset outside the team.
2. **Prod data purge:** existing `owner`/`vendors`/`customers` docs in prod
   contain `password` fields written by the original apps. Delete the fields
   server-side and deny them in rules.
3. **Firestore rules must enforce** (client can't be trusted):
   - vendor writes scoped to own `vendors/{vendorId}` (`ownerId == uid`) and
     own `product` docs; no vendor writes to `customers` except via
     controlled paths; wallet/`wallet_transaction`/`withdrawal_history`
     amount validation; `orders` status transitions limited to the vendor's
     own orders and legal transitions.
   - The signup "restaurant already claimed" check is client-side only
     (query by `vendorName`); rules must reject a second vendor doc claiming
     an existing name/owner.
4. **Cloudinary unsigned upload preset** (onboarding docs): unsigned by
   design; abuse limited to uploads into `vendor-docs/`. Consider signed
   uploads via a function later.

## Grep evidence (post-merge)

- `grep -rn "password" lib/` → only Firebase Auth API params, the boolean
  `passwordSet` flag, and policy prose. Zero Firestore password fields.
- `grep -rnE "AIza|BEGIN PRIVATE KEY|client_secret" lib/ android/` → none
  (Firebase client keys in `firebase_options.dart` are not secrets).
- Silent catches → one benign JSON-parse fallback in
  `onboarding_repository.dart` (error still thrown with default message).
- `print(` outside `debugPrint` → none.
- `flutter analyze` → 49 issues (baseline 50), 0 errors/warnings.
  `flutter build apk --debug` → succeeds.

## Feature parity (original × v2 → merged)

| Feature | Original | v2 | Merged status |
|---|---|---|---|
| Email/Google login, signup | ✔ (+Apple, phone OTP) | ✔ | ✔ prod `owner`+`vendors` docs. Apple/phone-OTP deferred (no v2 UI; iOS out of scope) |
| Orders live board, accept/reject/ready/complete | ✔ | ✔ | ✔ prod statuses (`order_accepted`+`acceptedAt`, `order_on_ready`+`foodIsReadyToPickup`, `order_complete`+settlement, `order_rejected`+reason) |
| Wallet settlement on completion (commission debit + order credit) | ✔ | ✖ | ✔ ported, now transactional |
| Menu CRUD incl. availability | ✔ | ✔ | ✔ prod `product` collection; read-modify-write preserves variations/addons v2's UI doesn't model |
| Offers/coupons | ✔ | ✔ (vouchers) | ✔ v2 UI → prod `coupon` (`isVendorOffer: true`, doc id = CODE) |
| Withdraw/payout | ✔ wallet + `withdrawal_history` | ✔ payoutRequests | ✔ prod `withdrawal_history` + transactional wallet debit |
| Statements/analytics | ✔ (statement PDF) | ✔ analytics screens | ✔ v2 analytics computed from prod orders. PDF statement export deferred |
| Push notifications (accept/ready/reject, driver alerts) | ✔ client-side sends | ✔ client-side sends | ✔ kept, **flagged critical** (see residual #1) |
| Vendor onboarding + document verification | ✔ prod `documents` | ✔ registrations/magic-link | ✔ v2 flow kept (additive `registrations` collection); prod `isVerified` respected at signup |
| Open/Busy status | isOnline | ✔ | ✔ `vendors.isOnline`/`isBusy` + owner `isOpen` sync |
| Delivery-capacity signal, multi-device FCM tokens, name-change approval queue | ✖ | ✔ | ✔ kept as additive reads/fields/collections |
| Self-delivery driver assignment (`add_driver`, `driver_order_assign`) | ✔ | ✖ | Deferred — platform drivers only (per scope); prod `isSelfDelivery` respected as false |
| Payment gateways (PayPal/Stripe/Xendit/…) | template code | ✖ | Dropped by decision (card + wallet only) |
| Multi-language (en/ar/hi) | ✔ | ✖ | Deferred — v2 UI is English-only |
