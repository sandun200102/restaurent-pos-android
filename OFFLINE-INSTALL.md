# New Royal Cafe POS — Full Offline v2.0

Windows, Node.js 22.13+ (Node 22 LTS recommended). In the extracted project folder:

```powershell
npm install
npm run desktop
```

To create Windows NSIS setup EXE:

```powershell
npm run dist
```

Find the installer under `release`. Initial installation/build needs internet to download dependencies. Installed desktop POS needs no internet or Supabase credentials. The browser `npm run dev` is only a preview using browser storage; do not use it for live business.

First launch: enter your chosen username and password (minimum 12 characters) to create the first Super Admin. There is no default password. Existing desktop local storage keys are imported once into SQLite if present in the same Electron user profile. Existing cloud accounts and data are not automatically migrated. Existing seeded menu is retained.

Config > Developer Settings: enter current Super Admin password, then choose Database information, Backup database (choose destination), Open backup folder, or Restore database (select a full SQLite backup and confirm restart). Restore replaces the entire database, including accounts. A safety backup is taken before restoring. Automatic snapshots run on startup (after first login for new installations) and every 24 hours while running. Copy backups to a separate external drive regularly. Backups contain confidential business information and password hashes; they are not encrypted. Keep them secure. Older queue-only backups cannot restore full data.

SQLite file: Electron userData/pos-v05.sqlite (exact path displayed in Developer Settings). This is a single workstation database, storing existing business documents as JSON values in SQLite, not a normalized multi-terminal database. Do not edit directly or copy the live database file while running; use Backup database instead. Local role permissions are application-level controls, not protection against someone with operating-system access to the database or app developer tools. Use restricted Windows accounts and disk encryption. WhatsApp sharing requires internet; LAN printers require local networking. External image URLs are blocked; upload local photos.

Run `npm test` for automated tests. Windows installation and physical printer verification are required before production use.
