# Android V2.2.9 performance update
- Skip full business-state SQLite saves for navigation and non-persistent menu actions. Sales, stock, users and audit writes remain synchronous and durable as before.
- Cache small SQLite values in the current WebView session; update only after successful writes. Restore reloads the WebView and clears its cache.
- Native developer verification uses a dedicated worker with asynchronous result delivery. PBKDF2-SHA256 600,000 iterations and failed-attempt throttle unchanged. User login still uses Web Crypto PBKDF2.
- Automatic local backup uses a separate native worker; backup requests are coalesced. Explicit export/restore remain unchanged. Snapshot creation still takes a database lock.
- Login/verification show a busy label and prevent duplicate submits.
- V2.2.8 printing, KOT and UI settings retained.
- No physical device latency or APK build measured in this environment. Password hashing remains intentionally expensive. Test with a populated database on the target device.
