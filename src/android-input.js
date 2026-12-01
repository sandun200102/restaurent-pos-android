// Suppress browser autofill and keyboard text assistance throughout Android POS.
if (document.documentElement.dataset.android === 'yes') {
  const selector = 'form,input,textarea,[contenteditable=true]';
  function configure(el) {
    if (el.matches('form,input,textarea')) el.setAttribute('autocomplete','off');
    if (!el.matches('form')) {
      el.setAttribute('autocorrect','off');
      el.setAttribute('autocapitalize','off');
      el.setAttribute('spellcheck','false');
    }
  }
  function configureTree(root) {
    if (root.matches?.(selector)) configure(root);
    root.querySelectorAll?.(selector).forEach(configure);
  }
  configureTree(document);
  new MutationObserver(records=>{
    for(const record of records) for(const node of record.addedNodes)
      if(node.nodeType===1) configureTree(node);
  }).observe(document.documentElement,{childList:true,subtree:true});
  document.addEventListener('focusin',e=>{if(e.target.matches?.(selector))configure(e.target)},true);
}
