// Screen-only management layout enhancement. Never alter receipts or printed reports.
export function prepareManagement(root) {
  if (document.documentElement.dataset.android !== 'yes' || !root) return;
  const scopes = root.matches('.management-page,dialog') ? [root] : root.querySelectorAll('.management-page,dialog');
  for (const scope of scopes) {
    for (const table of scope.querySelectorAll('table')) {
      if (table.closest('.receipt,.finance-print,.official-print,.product-management-table')) continue;
      if (!table.parentElement.classList.contains('mobile-table-scroll')) {
        const wrap = document.createElement('div');
        wrap.className = 'mobile-table-scroll';
        table.before(wrap); wrap.append(table);
        wrap.tabIndex = 0;
        wrap.setAttribute('role','region');
        wrap.setAttribute('aria-label','Scrollable table');
      }
      // Only ordinary flat tables become cards; complex/spanning tables retain their grid.
      if (!table.closest('.orders-workspace,.directory-listing,.hr-grid')) continue;
      const rows = Array.from(table.rows);
      const header = rows[0];
      if (!header || !Array.from(header.cells).every(c => c.tagName === 'TH' && c.colSpan === 1 && c.rowSpan === 1)) continue;
      if (rows.slice(1).some(r => r.cells.length !== header.cells.length && !(r.cells.length === 1 && r.cells[0].colSpan === header.cells.length))) continue;
      if (rows.slice(1).some(r => r.cells.length > 1 && Array.from(r.cells).some(c => c.colSpan !== 1 || c.rowSpan !== 1))) continue;
      table.classList.add('mobile-record-table');
      header.classList.add('mobile-record-header');
      rows.slice(1).forEach(row => {
        row.classList.toggle('mobile-record-empty', row.cells.length === 1);
        if (row.cells.length > 1) Array.from(row.cells).forEach((cell,i) => {cell.dataset.mobileLabel = header.cells[i].textContent.trim();});
      });
    }
  }
}
