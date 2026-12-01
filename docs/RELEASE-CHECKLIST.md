# V1.0 release acceptance gates

Status: source release candidate, not production certification.

Passed locally: 48 Node unit tests, JavaScript syntax checks. New tests cover SQLite backup/restore and invalid backup, fractional cents, Sinhala translation, duplicate overlay and conflict classification. Tests do not exercise live SQL or Electron IPC. npm install failed (EAI_AGAIN registry DNS), so Vite build, Windows installer, browser and Electron runtime could not be run. SQL reviewed and new hardening migration written but not executed against PostgreSQL/Supabase. No printer or real payment gateway tests.

Required before go-live:
- Apply migrations to fresh and upgraded staging databases; run verify-v10.sql. Check RLS, disabled account, anonymous RPC denial, Cashier/Waiter permissions, Manager cancellation and Chef status transition. Confirm finalized orders cannot be edited/deleted via snapshot RPC, catalog duplicates rejected, shifts remain protected. Confirm older clients are stopped. Validate role projections and sensitive fields. Snapshot architecture still allows privileged inventory/expense/settings edits; it is not a full immutable accounting ledger.
- Two devices: offline create and pay, simulate lost acknowledgment, reconnect and verify one order/payment and one stock deduction; compare server ledger. Test price change, insufficient stock, expired session, deactivated account, FIFO conflict pause and manager reconciliation. Do not delete command ledger.
- Restore a local backup in isolated test environment and reconcile print queue; restore cloud database and image storage to separate staging project. Confirm backup retention and disk capacity.
- Install dependencies, audit dependency versions, create and commit lockfile, build web and Windows installer, test install/uninstall, sign installer, run browser/Electron smoke test across roles and languages. Verify no service key in bundle. Test all printer scenarios in user manual. Check physical cash count and sales reports.
- Verify all 84 menu items, prices, recipes and food images with restaurant owner. Only 10 photos bundled. Remaining products may have placeholders or zero price; confirm real values. Sinhala coverage still partial for dynamic messages and custom values. Confirm every screen manually.

Known limitations: JSON snapshot design, no fully offline authentication or stock reservation, no offline cold start, no payment gateway, browser storage limitations, local backup is not cloud backup, automatic cloud backup not provisioned, translations incomplete, printer output not hardware-verified. Do not use live sales until acceptance gates pass.
