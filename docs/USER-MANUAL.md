# New Royal Cafe POS — User manual / භාවිත මාර්ගෝපදේශය

## Admin / පරිපාලක
Sign in, open Config → Users, assign roles to existing Auth accounts. Set products, variants, SKU/barcode, recipe and stock. Configure billing and kitchen printers separately. Toggle Sinhala/English in header. Keep a separate account per cashier. Use Backup device before configuration changes.

## Cashier / මුදල් අයකැමි
Open Settlements and enter opening cash. Select Menu → Dine In, Take Away or Delivery; choose a table for dine-in. Search by name, Sinhala name or SKU/barcode, select portion and quantity, then Place Order. Orders → Pay: record cash/card/QR amounts matching total. These are manual payment records, not payment processing. Print receipt from Orders. At shift end sync all pending payments, count drawer cash and close shift. Withdrawals and cash expenses are not automatically reflected in expected cash.

## Kitchen / මුළුතැන්ගෙය
Open KOT Board. Move Pending → Preparing → Ready → Served. Automatic KOT prints only from the originating desktop with kitchen printer configured. Check physical output before retrying.

## Stock and finance / තොග හා මුදල්
Admin/Manager: add suppliers and inventory, record GRN/GIN, assign recipes per portion. Reports: select date range, review confirmed sales and estimated profit, export Excel or CSV, or Print / Save as PDF. Stock valuation is quantity × current unit cost, not FIFO. Check missing recipes and historic estimated costs before interpreting margin. Manager cancellations may return ingredients; cooked food wastage needs separate reconciliation.

## Offline / අන්තර්ජාලය නොමැති විට
Sign in online and complete initial sync. If connection drops, provisional order/payment commands persist locally; do not treat them as cloud confirmed. Reconnect, check queue and resolve conflicts with manager. Never delete pending commands to hide an error. Offline cold start requires online sign-in; session limited to eight hours. Keep the same account and terminal. Check provisional cash receipts against confirmed sales.

## Printer test / මුද්‍රණ පරීක්ෂණය
1. Install Windows printer drivers and print Windows test page. For LAN use actual printer IPv4/port (normally 9100) on trusted local network; do not expose it publicly.
2. Admin/Manager → Config → Printer settings, choose Billing and Kitchen separately. For USB RAW select exact spooler name and ESC/POS-compatible device. For A4 select driver mode and correct Windows paper size. For Sinhala install Nirmala UI/Iskoola Pota support, choose Sinhala in printer settings, verify 384/576-dot raster compatibility.
3. Print test, English and Sinhala receipt and KOT, check widths, cut, logo, QR order reference and actual readable Sinhala. Scan QR; it is not a payment QR.
4. Test drawer only when authorized, on compatible printer. Disconnect printer and send test job; inspect uncertain status. Reconnect and check physical output before manual retry. Sent means handed to transport, not proof of paper output.
5. Test simultaneous receipt/KOT and restart with pending jobs; inspect queue before reopening a drawer or duplicating a ticket.
