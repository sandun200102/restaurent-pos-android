# V1.1.0 — Swapped POS panels

Categories are on the left, products in the center, billing and checkout on the right. On mobile the panels stack in that same order. No SQL migration is required.

# New Royal Cafe POS V1.0 — source release candidate

Windows 10/11 + Web + Supabase + SQLite queue, single branch, LKR, English/Sinhala.

Start with [Installation and backup](docs/INSTALL.md), [User manual](docs/USER-MANUAL.md), and [Release acceptance checklist](docs/RELEASE-CHECKLIST.md). Existing V0.9 databases need `supabase/v10-hardening.sql` after backup and draining queues. New databases use the migration order in the installation guide.

V1.0 adds SQLite automatic backups and closed-app restore utility, paid/canceled order immutability in snapshot RPC, catalog uniqueness checks, stricter payment precision, additional Sinhala error translations, icon, Windows installer output configuration and Vercel/GitHub build configuration. 48 unit tests passed. Dependency installation failed due to registry DNS; SQL and full runtime not verified. This is a source release candidate, not a production-ready binary. See limitations below and the release checklist.

---

## Historical development notes (earlier versions; use V1.0 installation guide first)

# New Royal Cafe POS V0.5 — offline transaction outbox (development build)

Windows 10/11 Electron + Vite Web + Supabase, single branch, LKR, partial English/Sinhala, OS printing (58mm/80mm/A4). Extends V0.4 without replacing existing modules. Cloud order creation and payment now use durable commands instead of replacing the whole snapshot. Admin/Manager settings and other edits still use the V0.4 snapshot API; Chef uses its restricted status API.

## Upgrade (backup and stop old clients first)
- Back up Supabase and local application data. Use a test Supabase project first. Existing V0.4 shared snapshot is retained. V0.3 owner-only orders and local demo data are not migrated.
- Fresh project: execute `supabase/schema.sql`, then `supabase/v04-sync.sql`, then `supabase/v05-offline.sql` in SQL Editor, verifying success after each. Existing V0.4: execute only `v05-offline.sql`. If profiles missing, run schema first and then remaining migrations. Disable public signup. Create Auth users in dashboard and provision matching profiles. Example first admin:
```sql
insert into public.profiles(id,email,role,active)
select id,email,'Admin',true from auth.users where email='admin@newroyalcafe.com'
on conflict(id) do update set role='Admin',active=true;
```
- Copy `.env.example` to `.env`, set your Supabase URL and anon/public key (never service-role key). Node 22.13+ recommended (node:sqlite).
- `npm install`, `npm run dev` for browser; `npm run desktop` for Electron; `npm run dist` on Windows for installer; `npm test` for tests. No installer included.
- Admin sign in, initialize only if shared cloud is empty. Populate menu prices, recipes and inventory. Provision Cashier/Waiter test accounts with profiles. Do not use real money or live business data during validation.

## Offline workflow
1. Sign in online, pull initialized cloud data. Keep app running. Disconnect network.
2. Add items, place order; a UUID command is persisted before cart clears. Pay via Orders → Pay; a second command records split amounts. Pending payment is provisional (not processed by any card/QR gateway). Receipt marked provisional; confirmed-only sales totals exclude pending local payment.
3. Windows queue is `pos-v05.sqlite` in Electron userData, WAL and FULL synchronous. SQLite stores per-project/per-account JSON outbox rows, not the whole database. Browser fallback is LocalStorage (one tab/device per account; no service worker). Do not clear browser data. Keep the same application origin and account. Do not run multiple browser tabs on one device/account.
4. Reconnect; Realtime, online event or 15-second poll attempts ordered replay. UUID command ledger in Supabase prevents duplicate commit after lost acknowledgment. Atomic transaction locks the shared snapshot, validates prices, stock, service, discount, role and payment and records changes and audit. Successful commands are removed only after server acknowledgment and durable queue update.
5. Business rejection pauses FIFO queue. Header shows error and offers export and retry. Keep command UUID and original payload unchanged. Resolve stock/config conflict using another authorized account/device, then retry. Price or role conflicts may not be safely retryable; export and reconcile manually with manager. No automatic repricing, deletion or refund; pending cash must be reconciled before operational use. Do not manually delete the queue or ledger. Export contains business information; protect it.
6. If application restarts offline, queue survives but new cloud billing requires online sign-in/initial pull. After reconnect with same account, queue loads and replay resumes. Existing in-memory offline session allows provisional billing up to 8 hours since last successful pull. Auth revocation cannot be known offline; server rechecks active role when replaying.

## Integration checklist (not run here)
- New migration, RLS, cashier create/pay; cashier cannot discount or override service; waiter cannot pay; deactivated account rejected.
- Disconnect, place order and pay, check provisional receipt and persistent queue; restart online and confirm exactly one order/payment; verify inventory, audit, loyalty and KOT.
- Simulate server commit followed by lost response; replay identical UUID; verify no duplicate stock deduction or loyalty. Reuse same UUID with changed payload; expect rejection.
- Two devices, insufficient stock or changed price: verify queue pauses, other device sees confirmed orders only. Test retry after restock; test manual reconciliation for irreversible conflicts.
- Inspect `pos_commands` and `audit_events` in SQL Editor (admin-only DB tools). Do not expose command ledger to browser.

## Known limitations
- Still experimental V0.4 JSON snapshot architecture, not normalized tables; existing privileged snapshot writes bypass detailed order validation. Stop older clients. Offline support only for cloud create/pay, not kitchen, stock edits, refunds or user changes. Cashier cannot edit customer records in cloud. No offline stock reservation; cashiers receive no inventory projection; offline overselling is possible and rejected on replay. Manager/admin checks use last cloud stock and do not reserve it. Conflict queue requires manual reconciliation and can block subsequent commands. No automatic price conflict resolution.
- SQLite is unencrypted, local data is not a security boundary; protect Windows account and disk. Browser storage is not transactional across tabs. No offline cold-start or PWA caching. Local demo still uses LocalStorage. No fully offline authentication. No payment gateway, printer hardware, or production deployment.
- Unit tests cover business rules, command creation, queue overlay, persistence with Node SQLite and conflict classification; SQL, browser runtime, Electron runtime and Windows hardware are not integration-tested here. Do not use for real sales yet.

# V0.6 — Finance and analytics upgrade

For an existing V0.5 database, back up and stop older clients, then execute only `supabase/v06-finance.sql`. For a fresh project, execute schema.sql → v04-sync.sql → v05-offline.sql → v06-finance.sql. Preserve the existing .env configuration, browser origin and Electron userData (the v05 SQLite queue filename is intentionally unchanged). Drain pending transactions before upgrading. The SQL migration replaces the shared snapshot and transaction RPCs and adds `pos_shift`; no new table is required. Older V0.5 instructions above remain relevant except where superseded here.

- Reports: date range and daily/weekly (Monday start)/monthly/yearly grouping, sales trend, recorded recipe costs, expenses, estimated gross/net result, payment mix, item margins and historical order line costs. Business dates use Asia/Colombo; confirmed payment timestamp is preferred, legacy records use order date. Offline provisional orders are excluded. Product revenue excludes service charge; discounts are allocated proportionally. Older orders without line costs use proportional cost allocation and are flagged. New orders store line cost and cost-completeness flag. Current inventory quantity × current unit cost is a snapshot, not FIFO or historical valuation. Costs missing from recipes may overstate profit. Totals do not constitute statutory accounting or tax reports; no refund/returns ledger, accruals, depreciation or tax calculations.
- Expenses: name, category, payment method, amount and date. Admin/Manager/Accountant can edit expenses online. Accountant snapshot writes are limited to expenses; inventory read projection is provided for valuation. Existing expense records must have a name, valid date and nonnegative amount with two decimal places; repair invalid legacy records before saving.
- Settlements: Admin/Manager/Cashier can open/close their own shift online; one shift per account, opening float and counted closing cash. Cash/card/QR totals use confirmed paidBy and paidAt within the shift interval. Expected cash = opening float + confirmed cash; variance = counted − expected. Cash withdrawals and cash expenses are not included; record them separately. Shift does not enforce payment eligibility; transactions outside shifts are possible. Sync every device using the account before closing; offline payments replayed later are assigned by server confirmation time and will not retrospectively change closed shifts. Avoid sharing one account between cash drawers. Legacy settlements are read-only. Accountant can view shifts. Server protects shift records from snapshot edits. Shift history in reports/exports is all-time; stock is current; date filter applies to sales and expenses only.
- Excel export is a real .xlsx workbook with eight worksheets; CSV exports sales detail. PDF export opens system print dialog: choose Save as PDF / Microsoft Print to PDF, A4 landscape if needed. No separate PDF file generator. Report labels are English; existing partial Sinhala UI retained. No extra npm dependency for workbook export.
- Tests: npm test (27 unit tests); syntax checks and generated XLSX parsed by openpyxl. No live Supabase migration, Electron/browser runtime, Windows installer or physical printer test in this environment. Existing privileged snapshot writes can still modify historical orders; reports are not an immutable accounting ledger. Use test data only.

## V0.6 integration checklist
1. Run migration on a test database and verify `pos_pull`, `pos_commit`, `pos_transaction`, `pos_shift` functions exist. Verify accountant cannot write orders and cashier cannot edit expenses.
2. Open a shift with Rs 1,000 float, record confirmed Rs 500 cash + Rs 300 card, close counted Rs 1,490: expected Rs 1,500, variance −Rs 10. Check duplicate close rejection and separate cashier account. Check late offline payments.
3. Add a recipe with ingredient cost, sell a product, change ingredient cost and check old line cost remains unchanged. Check legacy records marked estimated; compare date range totals to confirmed orders and expenses.
4. Export Excel, open all sheets, print to PDF and compare report numbers. Verify expense category and amount save as Accountant. Recheck offline queue and KOT sync from V0.5.

## V0.7 menu and UI upgrade

Back up the database and synchronize all pending orders before updating. Stop old clients. Apply `supabase/v07-menu.sql` after V0.6 (fresh setup: schema.sql, v04-sync.sql, v05-offline.sql, v06-finance.sql, v07-menu.sql). This migration expands the transaction RPC variant whitelist and creates a public product-images bucket with authenticated Admin/Manager insert policy. Images are public, not private business documents. Existing image files are not removed automatically.

Fresh demo/cloud initialization contains 84 sample products (10 Kottu, 14 Fried Rice, 9 Macaroni, 7 Noodles, 4 Sandwiches, 4 Shawarma, 4 Soup, 3 Omelette, 2 Submarine, 5 Desserts, 6 Fresh Juices, 8 Beverages, 4 Snacks, 4 Extra Toppings). Only the visible screenshot prices are copied. All other prices are zero and must be configured before sale. Ten food photos are cropped from the supplied reference screenshot and bundled locally; other products have placeholders. Existing catalogs: Products > Import missing sample menu, which preserves existing items and prices. Manually select an image for existing products. Import can yield more than 84 total if custom products exist.

Products supports Small, Regular, Large, Family price slots; zero disables sale of that slot. Recipes must be assigned independently per variant. Toppings are independent priced products with their own recipe and order line, not linked modifiers. Enter a unique SKU or optional barcode in Products; focus POS search, scan with keyboard-wedge barcode scanner configured to send Enter. Exact unique match adds regular or first priced variant. No barcode generation/label printing. Duplicate checks are UI-side; server catalog constraints not added. Theme is device-local. Upload JPEG/PNG/WebP up to 5 MB to Supabase; local demo limit 250 KB and browser quota applies. Remote photos may not be available offline. A failed catalog commit can leave an unused uploaded photo. No image delete UI.

Source-level upgrade, not production release. Existing V0.6 limitations remain. Run `npm test`, `npm install`, `npm run dev` or `npm run desktop`; `npm run dist` on Windows. Live Supabase, browser/Electron UI and physical scanner not verified here. Product counts and sample categories outside the visible screenshot are illustrative, not the verified original restaurant menu.

## V0.8 — device printing (development release)

No new Supabase migration is required. For a fresh project use schema.sql, v04-sync.sql, v05-offline.sql, v06-finance.sql and v07-menu.sql in that order. Back up database and local SQLite data before upgrading. Keep your existing .env. Run npm install (new qrcode dependency), npm test, npm run dev or npm run desktop. On Windows npm run dist builds the NSIS installer; no EXE is bundled.

Admin/Manager: Config > Printer settings. Select driver (Windows installed printer, silent printing), usb (Windows RAW spooler queue; driver must support RAW ESC/POS), or lan (IPv4 TCP port, normally 9100). Set matching paper in Windows printer preferences for driver mode; receipt widths are 48/72/190 mm for 58/80/A4. A4 requires driver. Select exact Windows printer name. Upload PNG/JPEG logo under 250 KB (driver mode only). Test on actual hardware. Use Auto KOT for order creation at this terminal only, including offline provisional orders. One configured output per terminal: receipt and KOT share that output; separate simultaneous routing and remote auto KOT are not implemented. Manual receipt/KOT buttons are in order Print dialog. Cash drawer button requires pay permission and raw mode; compatible printer-connected drawer required. Drawer pulse is not automatically triggered on payment. QR contains order reference only, not payment QR. Raw output uses ASCII and native QR/cut commands; non-ASCII characters become question marks. Logo is not rasterized in raw mode. Browser retains original print dialog, not direct hardware support.

Print settings and queue live in existing pos-v05.sqlite in Electron userData. Pending jobs are sent automatically every two seconds. Interrupted or failed jobs become uncertain; check physical output before retrying to avoid duplicate receipts or drawer pulses. Sent means handed to transport, not physical printing confirmed. Queue jobs retain original printer settings; changing settings does not reroute old jobs. Manual reprints create a new job; automatic KOT uses stable order ID. Offline provisional KOT may still encounter cloud conflicts; reconcile manually. Order persistence and print enqueue are separate operations, so a crash between them may require manual KOT reprint. Local device settings and print job payloads are not cloud-synced. Local IPC validates sender and basic inputs, but is not an independent cloud role authorization boundary. Only trusted staff should access the workstation. No printer hardware, Windows RAW spooler, Electron runtime, dependency install, browser runtime or live Supabase tests were performed here. Unit tests cover formatting, QR command presence, drawer pulse and control-character sanitization, plus existing business tests; they do not certify printing. 

## V0.9 upgrade (development release)
- Existing V0.7 Supabase schema remains in use; no SQL migration required. Back up database and desktop userData before updating; sync pending orders first.
- English/Sinhala toggle on login and header. Language preference is stored per account on each device, not shared through Supabase. Common UI labels are localized; some dynamic notices, validation errors, status data and report explanatory text remain English. Canonical database keys, status values and numbers remain unchanged.
- All 84 sample products have Sinhala names. Products editor has nameSi; existing products use dictionary fallback for matching sample English names. Custom names can be entered manually. Sinhala search supported for saved nameSi. Existing historical product names are not rewritten. Print translation uses current product nameSi when available, so translated name is not a historical snapshot.
- Config > Printer settings: save Billing printer and Kitchen printer separately. Old billing profile is retained (row 1); kitchen is row 2. Configure kitchen explicitly and enable Auto KOT there. Drawer routes to billing. Each printer has independent language, paper, connection and logo. Existing queued jobs retain original settings; check the printer before retrying.
- Sinhala RAW output renders Unicode using Chromium and Windows Nirmala UI / Iskoola Pota fonts, captures raster, then sends GS v 0 bit image chunks at 384 or 576 dots. Verify printer supports these widths and raster command; install Sinhala fonts on Windows if missing. A4 uses driver mode. English RAW remains ASCII. Driver printing uses configured paper in Windows. QR contains order reference, not payment data. Sinhala RAW path includes logo and QR. No hardware verification performed.
- Reports translate sheet names and headers and summary labels; data values and amounts remain unchanged. PDF uses print dialog. Not every report annotation or custom data value is translated.
- Run npm install, npm run dev, npm run desktop, npm test. Windows installer: npm run dist. Actual browser/Electron build, live Supabase and physical printer integration are not verified in this environment.

## V1.0.1 UI refinement
- Compact icon navigation, gradient controls and responsive smaller product cards.
- Fixed desktop billing panel and menu toolbar; only cart contents and product list scroll independently. Mobile uses normal page scrolling with sticky toolbar.
- Customer search filters customer options; View Items opens a cart summary. Comment/discount controls are collapsible.
- Backup, cloud refresh, language, sign-out, Expenses and Settlements remain accessible through the top-right menu.
- No SQL migration required. Preserve the previous .env and back up local/cloud data before upgrade.
- 48 existing unit tests passed; visual browser/Electron and live cloud integration not verified in this release.

## V1.0.2 Active table checkout
Only tables with open dine-in orders appear in the shortcut row, with an order count. Click a table to see its active order cards, or use Active Dining / Active Takeaway for all active orders of that type. View Order, Print Bill and Pay & Close use existing permissions and checkout/printing. Empty tables remain selectable via Select Table. Existing-order amendment and payment without closure are not supported by the existing cloud transaction API and are intentionally disabled. No SQL migration. Automated unit tests: 50 passed; browser/Electron and live Supabase checkout not tested. Back up data and sync pending transactions before upgrading.

## V1.0.3 – Management UI
KOT board uses responsive ticket cards, live elapsed/remaining timers (20-minute default target), table/customer labels, order details and existing role-checked kitchen actions. Served, completed and canceled tickets are excluded. Cloud status reflects connectivity and last successful pull, not a guarantee of current data. Config uses three-column gradient cards with existing module links; permissions are a read-only matrix for the existing fixed roles, not a new editable policy system. No SQL migration needed. Browser and Electron visual/runtime tests remain pending.

## V1.0.4
Navy gradient theme, redesigned login, orders overview with filters and details, product list with filters and pricing modal, product editor and stock navigation cards. Existing data model retained; no SQL migration. Quantity tracking, brand/UOM and other unsupported product fields are not added by this UI release.

## V1.0.5 Catalog management
Back up and sync pending orders; close older clients. Apply supabase/v105-catalog.sql after v10-hardening.sql. Config → Catalog Management (Admin/Manager). Add/edit/delete unused categories, subcategories, brands and UOM; referenced names cannot be renamed/deleted, deactivate instead. Existing product references are derived automatically. Product form plus opens inline entry; saved together with product. Category selection filters subcategories. Catalog records are stored in settings.masters and synced by existing revision-based RPC. Inactive categories hide their menu products; existing records retained. Brand/UOM metadata does not perform inventory conversion. Sinhala names/icons stored as metadata, not fully rendered throughout menus. Existing legacy clients must not be used. SQL/live browser/Electron integration not tested.

## V1.0.6 Billing workflow
Back up data, sync pending transactions, stop old clients, then apply `supabase/v106-optional-table.sql` after v105-catalog.sql. Dine-in table is optional; assigned table IDs are still validated. Checkout is now inside the left menu panel. Chef selector removed from POS only; chef management remains. Hold Bill saves an unsubmitted draft in device/browser localStorage scoped by account and project; Held Bills resumes or deletes it. Held drafts do not reserve stock or create KOTs, are not cloud synced, and are not covered by SQLite backups. Resume requires an empty cart and unchanged prices. Pay & Close continues using the existing validated payment transaction. Card and QR are manual records. No existing-order amendments in this release. Browser/Electron/live SQL tests remain required.

## V1.0.7 — Detailed billing views and order actions

Apply `supabase/v107-order-actions.sql` after all previous migrations (including v106). Back up the cloud database, sync pending transactions, and close old clients first. New clients require this migration for Pay Only, append and close.

Held bills now show customer, date, table, comment, itemized prices and totals in a wide dialog. Held drafts remain local. Existing order details share the same presentation. Management tables receive general visual refinements.

Edit / Add Items adds one new line at a time to an unpaid, confirmed order. Existing lines are immutable; removals and amendments to discounted orders are not supported. Additions use current product prices and current service rate (unless the original recorded service is zero), preserve the earlier bill, deduct only additional recipe stock, reset kitchen status to Pending and attempt a KOT for the added line. Cloud amendments require connectivity and an empty sync queue; stale order snapshots are rejected. Verify printed tickets before retrying. Pay Only records the full payment as Completed for accounting, but retains a keepOpen flag so the table stays active. Close Paid Order releases the table without a second payment. Paid orders cannot receive additional items. Cloud closure requires connectivity. KOT does not continue tracking paid-only orders. Other status screens may show Completed rather than Paid / Open. Local demo remains a non-production mode.

Tests cover local queue overlay and occupied table behavior; live PostgreSQL, browser, Electron and hardware tests remain outstanding. Test in a staging database before deployment. This release does not provide a complete redesign of every individual management form.

## V1.0.8 — Kitchen item routing
Products → Add/Edit Product → Kitchen Item checkbox controls kitchen routing. New and existing unclassified products default to unchecked; review and mark food products before taking orders. Existing order lines without a saved kitchen flag are not shown on the new KOT board; finish outstanding kitchen tickets using the old client before upgrading. Receipts still include all items. New order lines snapshot the flag; cloud transaction validates it against the catalog and rejects stale flags. Mixed orders and append KOT printing include only flagged lines. Non-kitchen-only orders do not produce KOT jobs. Existing queued print jobs are unchanged; drain them first. Offline auto-print remains provisional before server confirmation. Apply supabase/v108-kitchen-items.sql after v107-order-actions.sql, with all older clients stopped and pending transactions synced. Existing historical sales are not rewritten. Tests: 65 unit tests passed; live Supabase, Electron, browser and printer testing not performed.

## V1.0.9 — Compact Home and checkout
Removed Chef Management navigation, configuration tile, editing schema, order assignment and order-list chef filters. The existing database chefs collection and Chef role identifier are retained for backwards compatibility with installed RPCs and historical data; the role is displayed as Kitchen Staff to preserve KOT access. No destructive SQL migration is required. Home shows compact cards for up to 24 orders, active first, with full references and itemized details in a modal. Checkout remains in the left panel with payment allocation, due and optional cash tender/change calculation. Cash allocation must equal the bill together with card and QR; tender is informational, not a recorded payment amount. Back up data and sync pending orders before replacing the application. Run prior migrations through v108 if not already installed. Tests: existing 65 unit tests passed; browser, Electron, live Supabase and hardware not tested.

## V1.1.1 panel fix
Explicit desktop grid placement: categories left, food center, billing/checkout right. Version marker in header. Stop old app/server, use this folder, rebuild desktop or restart Vite and hard refresh. No SQL changes. Mobile stacks panels. Browser fixture attempt timed out; visual verification pending.

## V1.1.2 — Product and production management (development release)
Backup cloud/local data; drain offline queues and stop older clients. Apply `supabase/v112-production.sql` after v108. Do not use for live sales until testing the migration and UI. Existing products default to Made to Order / Variable. Products > Edit: select Single (regular price only) or Variable; custom size button creates a size_ key, set unused prices to zero. Choose Pre-made or Resale to generate finished goods stock links. For Pre-made, Stock > Recipes: select Production: regular (or other portion), enter ingredients per ONE finished unit. Stock > Production: select product/portion, Produce quantity, manufacture and expiry dates. Resale uses Receive and unit purchase cost. Wastage removes finished goods. No overlapping active batches per portion; close active orders before opening next batch. Expired stock cannot be sold. Production and wastage cloud changes use existing Admin/Manager snapshot commit and revision guard, not dedicated server RPC. No FIFO, batch-level multi-lot returns, standalone variant master, or automatic expiry disposal. Existing financial reports include recorded sale cost but do not automatically include wastage cost in P&L. Existing local checkout and Supabase sale RPC use stock links. No live Supabase / Electron / browser verification performed.

## V1.1.3 – Dedicated product and stock workflows
Products toolbar has three creation buttons; sample import and generic add are removed from the visible toolbar. Made-to-order includes preparation minutes, estimated unit cost, portion prices and custom sizes. New pre-made and resale products use a single Regular price internally. Existing variable products retain their portions. Product type is fixed in the editor. SKU is generated, optional metadata and KOT selection remain available. Estimated cost is informational; actual stock costing still uses recipe or receiving cost. Stock toolbar opens raw-material GRN, pre-made production, resale receiving and wastage; finished stock is excluded from raw-material selection. Existing V1.1.2 batch limitations remain. No new migration; apply V1.1.2 migrations first. Browser/Electron/live Supabase not tested.

## V1.1.4 — Portion-specific metadata
Variable product editor and custom size rows now store separate selling price, preparation minutes and estimated cost for each size. The Prices dialog displays the saved values. Legacy product-level preparation and estimated cost are used as defaults until edited; actual recipe costing and KOT timing behavior are unchanged. Nested variantDetails is saved in the existing product JSON snapshot, no new SQL migration. Live cloud and browser testing not performed.

## V1.1.5 — Simplified Stock Management (supersedes previous Stock instructions)

Stock has three tabs: Made to Order / Raw Materials (add ingredient, receive quantities, current balances), Pre-made Product Stock (produce using batch recipes), Resale Product Stock (receive purchased units and cost). Recipe configuration is retained because automatic deduction depends on it. Remove damaged/expired units is nested inside the two finished-stock tabs to avoid permanently blocking new batches. No separate supplier, GIN, GRN, production dashboard or wastage screen. Supplier records and GIN movement history are removed from local state and cloud snapshot; existing balances, orders, recipes and other stock movements are preserved. Historical SQL migrations remain for upgrade compatibility.

**Destructive migration:** back up the Supabase database and local app data, synchronize all pending transactions, stop old clients, and apply `supabase/v115-stock-cleanup.sql` after v112. It deletes the supplier collection and GIN history and bumps revision; it does not restore quantities previously issued. Old clients must not be used. Backups and old copies are not erased. No live database was accessed. Existing inventory/recipe/production transaction logic remains necessary for sales. One active batch per variant remains. Browser, Electron and live SQL integration not tested.

## V1.1.6 — Financial reports and supplier purchases
- Reports: daily Colombo overview; independent Income, Expenses and Profit filters (daily, rolling seven days, month-to-date, custom inclusive dates).
- Resale receipts store supplier name and cash/card/credit allocation in FINISHED_GRN movement; print or reprint supplier voucher using system print dialog. Cash + Credit accepts any valid split, not just 50/50. Existing legacy receipts are unclassified.
- Purchases are inventory commitments separate from operating expenses; profit deducts recorded cost of sales, operating expenses and finished-goods wastage. Method-specific profit is an allocation, not cash balance. Credit customer sales and later supplier debt settlement are not implemented; original credit at purchase is shown. Raw material receipt historical purchase totals are not available in existing schema. Legacy Excel/PDF exports remain original full-history reports and exclude new purchase breakdown.
- Apply supabase/v116-purchase-finance.sql after v115-stock-cleanup.sql to validate purchase metadata. Backup and sync pending transactions; close old clients first. No live database changed. Browser/Electron/physical printing and SQL integration not tested.

### V1.1.7 report tabs
Daily overview remains visible above three report selection buttons. Only the selected report renders; independent date filters stay in memory during navigation. Daily payment breakdown and report notes/tools are expandable below the selected report. No SQL migration or accounting calculation change. Existing V1.1.6 limitations remain. Automated tests: 82 passed. Live browser/Electron/Supabase integration not verified.

### v1.1.8 Catalog management
Four selectable catalog cards show one list at a time. Category, Subcategory, Brand and UOM records support one or more product-type assignments, view, edit and deletion of unused records. Existing unscoped records remain available for all types. Parent category remains required for subcategories to preserve relational integrity. Existing referenced names cannot be renamed/deleted; deactivate or create a replacement. Product forms filter choices by type, including resale subcategory/UOM. Existing Sinhala names, icons and sort values are retained but not edited in the simplified form. Apply `supabase/v118-catalog-types.sql` after v116, after backup and synchronization; it validates scope metadata in the existing snapshot RPC. Product-type membership is checked by the client, not independently enforced by the server against every product. Live SQL/browser/Electron tests not performed. 86 unit tests passed.

## V1.1.9 — Workflow cards and supplier directory
Upgrade from v1.1.8: back up cloud and local state, synchronize pending transactions, close older clients, run `supabase/v119-suppliers.sql` in Supabase SQL Editor, copy your `.env` into this project and install/build as usual. Products and Stock now have three gradient selection cards. Products show the selected type and its Add button. Config → Supplier Management provides add, edit, view, search, delete unused/deactivate, purchase history and printable statement. Supplier directory lives in settings.supplierDirectory (not the retired suppliers collection). Resale receiving requires a selected active supplier; new purchases store supplier ID and name snapshot. Legacy purchases match exact supplier name; create matching profiles manually. Previously deleted supplier records are not recovered. Credit at purchase is historical, not a live payable balance; settlements and enforced credit limits are not implemented. Adding supplier from stock rerenders the receiving form; reenter pending values. Existing one-active-batch restriction remains. Browser, Electron, SQL execution and physical printing not tested. SQL validates directory and linked IDs, not full purchase immutability. Old clients must not write after upgrade.

## V1.2.0 — Gradient workspace
- Stock entry panels redesigned for raw materials, production and resale; existing input names and submit logic retained.
- Reports and Catalog selection cards use distinct gradients, with selected outlines.
- Header Back navigates to the last visited permitted page within the current login session. It does not undo transactions.
- Customer overview counts customers, phone/email presence and loyalty points. Table overview counts total, available, active dining (from open orders), and other table statuses.
- No new SQL migration. Apply previous migrations through v119 as appropriate. Existing data and finance calculations are unchanged.
- 89 existing unit tests passed; browser layout, Electron and live database not tested.

## V1.2.1 — Orders and Home overview gradients
Orders and Home metric cards use individually colored gradients with white text in both themes. Existing metrics, responsive layouts and database logic are unchanged. No new SQL migration. Browser/Electron visual testing not performed.

## v1.2.2 — Kitchen routing & active order UI
- Removed redundant food-card ADD button; use portion +/− controls.
- Config → Printer Settings: board toggle is independent, stored per browser/terminal, defaults on. Desktop Kitchen printer settings: enable automatic KOT print and save. Automatic jobs use existing persistent desktop queue; web cannot silently print to kitchen hardware. Existing cloud offline flow prints after durable local enqueue, before server confirmation.
- Existing catalog products marked non-kitchen do not route. Admin/Manager can explicitly enable all Made to Order products from Printer Settings, or edit individual product flags. Existing orders retain snapshots and are not retroactively routed. Pre-made/resale flags are unchanged by bulk action.
- Active order cards list all item lines, quantities and amounts. Compact editor has top Add to Existing Order and Close buttons; after adding a line it reopens the updated order. Existing append restrictions remain: unpaid, undiscounted, online for cloud. Previously served items may reappear on the order-level KOT board after a kitchen addition; the automatic print includes only the added kitchen item.
- No new SQL migration; prior migrations required. 91 unit tests and syntax/ZIP checks; no live browser, Supabase or physical printer verification.

## V1.2.3 checkout layout
Compact subtotal, discount and service rows, separate full-width total, container-width payment layout and scrollable checkout. Payment logic and database schema unchanged. Browser and Electron visual checks not performed.

## V1.2.4 automatic customer receipts

Config > Printer Settings > Billing printer: configure the device, check **Enable automatic customer bill after successful payment (Pay & Close / Pay Only)**, then Save device settings. Off by default on existing terminals. Desktop only; web uses manual printing. Kitchen settings remain independent.

Local payment saves the order and a pending receipt intent together before handing off to the SQLite printer queue. Cloud payment waits for a successful idempotent pos_transaction and confirmed order pull before handoff; offline orders print after successful synchronization on the originating desktop. If receipt handoff fails the cloud command remains in the outbox and is safely replayed using the same command ID. A persistent automatic receipt job ID per order prevents repeat automatic queue insertion. Existing server validation rejects payment on completed orders; closing a paid open order does not pay again or auto-print. No new SQL migration. Payment and print are not a single database transaction across devices. If the terminal is lost before receipt handoff, use manual printing from the confirmed order.

In Printer Settings > Persistent print queue, pending jobs are dispatched automatically by the desktop worker; uncertain jobs require checking the physical output before Retry. Retry uses current printer settings, not the failed device's old configuration, and never records payment. A retry or manual reprint can physically duplicate a receipt if the printer already printed it; sent means transport accepted, not paper confirmation. Queue status is local to the terminal. Settings are evaluated at receipt handoff, including delayed offline payments.

Tests: unit tests and syntax checks only; no live Supabase, Electron/Windows hardware or browser UI verification. Existing V1.1.9 and earlier required migrations must already be applied.

## V1.2.5 — Installed printer selection
Config → Printer Settings → Billing printer / Kitchen printer. For Driver or USB choose an installed Windows printer from Available Windows printers and save separately. Refresh rescans installed devices and discards unsaved edits. Settings persist in device SQLite. New jobs use the saved selection; already queued jobs retain their original routing, and uncertain jobs use current settings when manually retried after checking paper. LAN mode continues to use IP/port. No Supabase migration. Actual Windows printer hardware not tested.

## V1.2.7 printer recovery
Back up device data and check Windows spooler/paper before starting the upgrade: pending jobs now use the latest saved destination and can print automatically. For M58-L, try USB RAW mode, 58mm, English, cutter off, and select the exact installed printer. ESC/POS compatibility and physical output are not verified. Driver mode now supplies explicit paper sizes (thermal length based on content). A 30-second timeout marks uncertain jobs and allows the queue to continue; restart also recovers interrupted sends. Pending jobs can be canceled; canceled or uncertain jobs can be explicitly retried after checking paper. No payment is repeated. Queue status polls every two seconds; it reflects application/spooler handoff, not physical device health. LAN fields appear only in LAN mode. No SQL migration. Source tests pass; Electron/Windows hardware build not verified.

## V1.2.8 — Receipt and KOT design

The receipt and KOT show a stable eight-digit numeric display reference derived from the existing order ID. This is not a guaranteed unique sequence: collisions are possible; the original full ID remains the transaction identity and receipt QR payload. Existing cloud schema is unchanged. The KOT prints order reference, type, Colombo date/time and item quantities/portions without prices or branding. The receipt includes configured shop details, thank-you text and POS designer footer. For a configured receipt logo, RAW printing uses raster rendering; text-only RAW remains available without a logo. Physical printer and Windows Electron rendering have not been tested here.

## V1.2.9 — Professional USB / LAN thermal output

English and Sinhala receipt and KOT jobs now default to a dedicated black-and-white ESC/POS raster layout (384 dots for 58mm, 576 dots for 80mm). This changes actual RAW output, not just the browser preview. USB still uses the Windows RAW spooler; no new execution-policy changes or SQL migration are required. In Config > Printer Settings, choose Professional raster for each printer. Older saved settings without a rendering preference default to raster. Upload the billing logo (PNG/JPEG, up to 250 KB) and save; shop name/address/contact and POS company come from Business Details. Receipt shows a bold eight-digit reference, item quantities/unit prices/amounts, totals, payments, QR, thank-you and company footer. KOT only shows reference, type, Colombo date/time and kitchen items (plus provisional warning when applicable). Existing order IDs and payment idempotency remain unchanged; eight-digit references are deterministic, not guaranteed unique.

The Test Printer button still tests basic text transport. To test the new design, open an existing paid order and use Direct receipt, or use Direct KOT for an existing kitchen order. Do not record another payment just to reprint. Cancel unwanted old pending jobs before updating. If the physical printer does not support GS v 0 raster commands, select Compatibility text (English, without logo); no automatic fallback is attempted because a partially printed ticket may duplicate. Sinhala always uses raster. The browser preview and Windows driver path retain their existing layouts; this release specifically changes USB/LAN RAW rendering. Actual M58-L raster support, Windows Electron build and physical print quality are not verified here. 108 Node tests pass; syntax checks pass.

## V1.3.0 — Clean KOT printing
KOT tickets omit the provisional cloud-confirmation warning in English and Sinhala text, driver and professional raster output. Customer receipts retain the warning when unconfirmed. No changes to cloud sync, order IDs, payment logic or database migrations. Existing queued KOT jobs use the updated formatter when printed.

### V1.3.1 — Clean KOT, logo upload and dialog close
- KOT omits cloud confirmation warnings in raster, driver and RAW text; receipts retain their warning when unconfirmed.
- Receipt logo accepts PNG/JPEG/WebP up to 10 MiB, detects actual image format and normalizes to a bounded PNG for the existing printer settings storage. No reliance on file MIME metadata. SVG and unsupported/corrupt files are rejected.
- Shared popup dialogs now include a sticky top-right Close button, including product editors. Closing a dialog does not save unsaved changes.
- No new Supabase migration. 110 automated tests passed; physical printing, browser image decoding and Windows desktop visual testing not performed here.

## V1.3.2 — Compact bill and cash change
- Apply `supabase/v132-cash-tender.sql` after the existing v119 migration (cloud only). Back up first, drain pending commands and stop other terminals before migration. Only replaces the transaction function; no historical sales rewritten.
- Cash tendered is optional; when entered, it is validated and stored separately from cash/card/QR allocations. Server computes change from the cash portion, not the full total on split payments. Existing orders without tender data omit these fields. Both Pay Only and Pay & Close support it.
- Receipt raster, text, driver and browser preview include the saved tender/change. Raster receipt spacing, logo height and QR dimensions are reduced; KOT unchanged. Actual printer output and live Supabase migration not tested here.

### V1.3.3 — Receipt paper feed
Receipt raster top padding reduced from 5 to 1 dot; RAW receipt trailing feed increased from three to four line feeds, before cutting. KOT feed unchanged. Driver mode unchanged; physical top margin and feed distance depend on the printer firmware and mechanism. No new SQL migration; V1.3.2 cash-tender migration remains required.

## V1.3.4 HR preview upgrade
Run `supabase/v134-hr.sql` after v132 (backup first). New HR tables use owner/admin RLS and are not stored in the POS snapshot. Existing Admin is the HR administrator. Employees submit today's attendance and overtime for approval; Admin records advances and approves records. Monthly salary is the full rate; daily is approved days times rate; overtime and advances are applied before statutory deductions. Estimates use current profile rates even for historical months; no payroll finalization or statutory deductions. WhatsApp opens a prefilled message for manual sharing. Local demo supports username and custom roles, with no security boundary. Cloud still requires Supabase Auth user provisioning and built-in roles; cloud custom role enforcement and in-app Auth provisioning are not implemented. No live Supabase or Windows tests performed.

## V1.3.5
Admin (Super Admin) no longer sees or opens My Dashboard. Employee self-service and Admin HR access remain unchanged. No new SQL migration. Existing v134-hr.sql is still required for HR in cloud mode.

## V1.3.6 — User account workspace

Config → User Management has gradient overview cards, a username/email and password creation form, staff directory, edit access, account status and grouped individual permission checkboxes. Super Admin accounts retain full administrator access and no personal employee dashboard. Other accounts can be restricted within their chosen role. Existing accounts with `permissions = null` retain role defaults; an empty list disables all selectable access. The employee must sign out and sign back in after changing access. Local custom roles remain device-local. The cloud role names remain fixed; the per-user ticks are application-level restrictions, not a replacement for Supabase RLS or RPC authorization. The existing cloud role can still access data or operations allowed by that server role directly through Supabase; do not rely on these ticks as a security boundary. The legacy shared snapshot architecture needs a separate backend permission redesign for full granular enforcement. Local mode is a demo and is not a security boundary either.

### Cloud setup (required before starting V1.3.6)

1. Back up Supabase and synchronize/close all POS terminals. Apply `supabase/v136-user-access.sql` in SQL Editor after the previous v134 HR migration. It adds a nullable permissions field; existing profiles remain unchanged.
2. Deploy the bundled Edge Function `supabase/functions/pos-create-user/index.ts` to the **same** Supabase project with the name `pos-create-user`. The function checks the caller's actual access token using Supabase Auth and confirms the active Admin role in the database before using the service role to provision accounts. Never put the service role key in `.env`, the browser or desktop app. The hosted Edge Function environment supplies the server-side `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY`. For CLI deployment from this project folder after logging into Supabase CLI: `supabase functions deploy pos-create-user --project-ref YOUR_PROJECT_REF --no-verify-jwt`. The function itself verifies the JWT via `auth.getUser(token)` (also works with new signing keys); unauthenticated/non-admin calls are rejected. Alternatively use the Supabase dashboard Edge Functions editor, paste the file, name the function `pos-create-user`, and deploy. If the gateway rejects a valid JWT due to its legacy verification setting, disable gateway verification only for this function, which verifies the caller itself.
3. Copy the existing client `.env` into the new folder, `npm install`, `npm run desktop`. Sign in as the existing Admin and use Config → User Management.
4. Create an employee with a real email or a username of 2–64 letters/numbers/dots/underscores/hyphens and a password of at least 12 characters (server maximum 128). Username-only accounts use a deterministic internal alias `username@royal-pos.example.com`; these cannot receive email password recovery. Existing real email accounts continue to sign in as before. An already-existing Auth-only user without a profile is not automatically linked; resolve that account separately through Supabase Admin rather than creating duplicate Auth users.
5. To modify access, select Edit beside an existing staff account, choose a role and tick the permitted modules and actions. Disabled checkboxes are outside that role's available access. The current Super Admin cannot edit their own account here. Existing password reset is not included in this update; use the appropriate Supabase admin workflow.

Cloud migrations, Edge Function deployment, actual Windows UI and physical printing have not been tested against a live project. Node unit tests cover account identity normalization, manual permission intersection, legacy access, and creation/edit HTML.

## V1.3.7 — separate Permissions workspace (partial upgrade)
- User Management creates/edits accounts; permission controls moved to Config → Permissions.
- Local mode: edit existing role defaults or create a named role, and assign individual permission overrides independently of role defaults. Use role defaults resets the override. Existing account overrides are preserved unless the account role is changed. Local mode is not a security boundary.
- Cloud mode: individual ticks remain restricted to existing server role capabilities; role editing/custom cloud roles and server-side dynamic permissions are NOT implemented. Existing v136 migration and pos-create-user Edge Function are still required. No new SQL migration in this release.
- Super Admin management is not delegable. Sign out/in after changes. Existing hard-coded feature checks may still limit some operations.
- Node automated tests: 124 passed. Windows UI, live cloud and physical printer not tested.

## Product photo and account creation fixes

- Choose a JPG, PNG or WebP file up to 5 MB in the product editor. A preview appears before saving. Local mode resizes larger photos to keep storage use down. Cloud mode uploads the original and checks the public URL before saving.
- If Cloud reports that the product image bucket is missing, private or blocked by its upload policy, run `supabase/repair-product-images.sql` in the same project's SQL Editor. This restores the public image bucket and Admin/Manager upload policy. Re-select and save photos whose original upload failed.
- For Cloud user creation, make sure `supabase/v136-user-access.sql` has been applied. Redeploy the updated `pos-create-user` Edge Function to the same Supabase project using the deployment instructions under V1.3.6. New accounts start with their role defaults. Individual access can be changed under Config → Permissions.

## Set up a Cloud Super Admin from environment variables

1. Put the POS project's existing `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` in `.env`. The project schema must already exist.
2. Copy `.env.admin.example` to `.env.admin`. Set `POS_ADMIN_EMAIL`, `POS_ADMIN_PASSWORD` (12–128 characters) and the same project's `SUPABASE_SERVICE_ROLE_KEY`. Keep these values in the private setup file on the administrator's computer.
3. Run `npm install` and then `npm run setup:admin` from the project folder. Sign in to the POS using that email and password.
4. Remove `.env.admin` after setup. The POS continues using Supabase Auth and the active Admin profile. In-app staff account creation still uses `pos-create-user`.

The command reuses an existing account when its credentials match and provisions a missing POS profile. It refuses to change the role or active status of an existing profile.

## Cloud permissions upgrade

1. Synchronize the pending outboxes on all terminals, close the POS, and back up Supabase.
2. In the existing Supabase SQL Editor, run `supabase/v138-cloud-permissions.sql` after v136 and the previous required POS migrations.
3. Use this updated POS build on each terminal. In Config → Permissions, select a staff account, use **Select all available** or choose individual boxes, and save. The employee signs out and back in. **Use role defaults** removes the individual override.
4. Account management and permission management remain reserved for Super Admin. Existing permission arrays still apply. An unset array uses the account role's defaults. A saved empty array turns off all assignable access.

The Supabase migration authorizes snapshot reads and updates, order commands, HR operations, audit reads, shift management and image upload using the saved access. Related screens may share data, for example the order screen and reports both need order data. Update the database and desktop clients together because the new client submits only changed snapshot collections and the new database handles cancellation stock returns. The existing Edge Function deployment can be reused.
