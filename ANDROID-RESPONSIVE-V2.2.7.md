# Android V2.2.7 — management responsiveness

Base: V2.2.6 Workflow-Fix. Application ID, local database, printing, developer verification and menu actions unchanged.

- Orders: responsive filter grid; phone order cards retain existing action buttons and localized header labels; desktop/tablet retain tables.
- Config: compact tiles, flexible forms, stacked permission panels and stock/supplier/HR/report/printer settings. Direct directory lists and HR attendance use cards on phones when the table has a simple header and ordinary rows; complex tables stay horizontally scrollable inside their own wrapper.
- Existing Products cards preserved. Print CSS and receipt/print markup excluded from management table transformation. Existing top and bottom navigation retained.
- Phone breakpoint 800 CSS px. For narrow widths <=360 CSS px filters use one column.
- GitHub Actions workflow uses preinstalled SDK with explicit packages; version and artifact labels updated to V2.2.7.

Verification: 153 existing Node tests passed; JavaScript syntax, new CSS rules, YAML and Bash syntax validated. Chromium isolated Orders layout fixture at 320, 360, 412, 768 and 1024 CSS px had no document-level horizontal overflow, card layout through 768 px and table layout at 1024 px. Full application browser navigation was blocked by environment URL policy. No APK compile, physical device or printer tests performed. Verify all module screens and dialogs on the target device before production use.
