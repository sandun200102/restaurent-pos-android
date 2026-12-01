# V1.0 installation and upgrade (release candidate)

## Before upgrading
Use a staging Supabase project and dummy data. Close all old clients, sync pending commands and confirm no conflicts, export pending commands if any cannot be reconciled, make a Supabase database backup, and copy Electron userData after closing POS. Keep the old browser origin and desktop userData. Preserve the old version ZIP. Do not restore stale cloud snapshots over production. This release is not certified for live sales.

## Supabase
1. Create a new Supabase project for testing. Disable public signups. SQL Editor: run `schema.sql`, `v04-sync.sql`, `v05-offline.sql`, `v06-finance.sql`, `v07-menu.sql`, `v10-hardening.sql` in that order. For an existing V0.9 database with V0.7 schema, run only `v10-hardening.sql`. Stop if any step fails. Run `verify-v10.sql`: RLS should be true, anon execute false, shared snapshot and command ledger should have no authenticated insert/update. Profiles are intentionally writable only by Admin under RLS. The bucket is public for product images only.
2. Create an Auth user in Dashboard; confirm email. Run the following after replacing the email with the actual account:
```sql
insert into public.profiles(id,email,role,active)
select id,email,'Admin',true from auth.users where email='admin@newroyalcafe.com'
on conflict(id) do update set role='Admin',active=true;
```
Check the affected row, then sign in. Provision other accounts in Auth and assign their profiles using Users. Do not enable public signups. Never put a service-role key in Vite or GitHub variables. Enable MFA for Supabase project administrators; POS user MFA is not implemented.
3. Copy `.env.example` to `.env` and set `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` (publishable/anon key only). Admin initializes cloud only if empty. Set real product prices, recipes, service charge, inventory, and printer settings. Existing SKU duplicates or empty SKUs need cleanup before the first catalog save under V1.0.

## Windows 10/11
Install Node.js 22.13+ and extract ZIP. In PowerShell inside project folder:
```powershell
npm install
npm test
npm run desktop
npm run dist
```
The unsigned NSIS installer is generated in `release/`, not included. Test installation, upgrade and uninstall on a spare PC. Verify old userData is preserved; do not uninstall with data deletion. Installer may show SmartScreen warnings; sign using your own code-signing certificate before distributing. `.github/workflows/release.yml` is an optional manual Windows build workflow; set the two public Vite variables before running it. No GitHub job was run here.

## Web
`npm run dev` for local testing. `npm run build` creates `dist/`. Deploy to Vercel (Vite preset, environment variables above, HTTPS) using included vercel.json. Do not publish `.env`, backups or source credentials. Browser cannot do direct printer hardware operations. Browser offline cold start is not supported.

## Backup and restore
Desktop automatically creates a consistent SQLite backup on startup and every 24 hours while running. Admin can click Backup device in the header. Location is the `backups` subdirectory of Electron userData (typically `%APPDATA%\\New Royal Cafe POS`, verify actual path). This covers SQLite outbox and print profiles/jobs only, NOT Supabase, browser local demo data, or Chromium storage. Backups are unencrypted; restrict Windows permissions, use disk encryption, and copy to secure external storage. Backups are not auto-deleted; monitor disk usage. For cloud data configure Supabase backups/PITR as available on your plan and separately export product image objects. Test restores in an isolated project. For browser data, preserve the browser profile and export pending commands; do not clear storage.

Restore only with all POS processes closed. Ensure there are no WAL/SHM files; if present do not delete them, open/close the original database safely first. With Node 22 and project source:
```powershell
node scripts/restore.cjs "C:\\backup\\pos-backup.sqlite" "C:\\Users\\YOURNAME\\AppData\\Roaming\\New Royal Cafe POS\\pos-v05.sqlite" --pos-closed
```
The script verifies SQLite integrity and the outbox table, backs up the existing target, then replaces it. Restore can resurrect previously sent print jobs and pending transactions: inspect them before printing/replaying; cloud command UUIDs protect against duplicate replay only if the server ledger is intact. Never restore local queue and cloud to mismatched times without reconciliation. Restore is a maintenance command, not a UI button.
