// Site types editor, shared by list-your-lot.html and host-dashboard.html.
//
// A listing can offer different kinds of sites at different prices, e.g.
// "Dry gravel site" free, "20-amp hookup" $10, "50-amp hookup" $20. Saved to
// partners.site_types as [{id, name, count, price}]; price 0 = free. The
// database trigger rvnb_normalize_site_types fills spots_available,
// price_per_night and stay_type from it.
(function(){
  const css = `
    .st-rows{display:flex; flex-direction:column; gap:8px; margin-top:8px;}
    .st-row{display:grid; grid-template-columns:minmax(0,1fr) 72px 92px 32px; gap:8px; align-items:end;}
    .st-row label{font-size:10px; margin-bottom:3px;}
    .st-row input{width:100%; box-sizing:border-box;}
    .st-row .st-remove{background:none; border:none; color:#a4472b; font-size:20px; line-height:1; cursor:pointer; padding:8px 0; width:auto;}
    .st-add{margin-top:10px; background:none; border:1.5px dashed #b9c0c8; color:inherit; border-radius:10px; padding:9px 12px; font:inherit; font-size:14px; cursor:pointer; width:100%;}
    .st-hint{font-size:12px; opacity:0.75; margin-top:6px; line-height:1.45;}
    @media (max-width:420px){ .st-row{grid-template-columns:minmax(0,1fr) 60px 80px 28px; gap:6px;} }
  `;
  const style = document.createElement('style');
  style.textContent = css;
  document.head.appendChild(style);

  const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
  let n = 0;
  const newId = () => 's' + Date.now().toString(36) + (n++).toString(36);

  function rowHtml(t){
    return `
      <div class="st-row" data-id="${esc(t.id || newId())}">
        <div><label>Site type</label><input class="st-name" type="text" maxlength="60" placeholder="e.g. 50-amp hookup" value="${esc(t.name)}"></div>
        <div><label># sites</label><input class="st-count" type="number" min="1" max="200" step="1" value="${t.count ?? 1}"></div>
        <div><label>$ / night</label><input class="st-price" type="number" min="0" max="1000" step="1" placeholder="0"value="${t.price ?? ''}"></div>
        <button type="button" class="st-remove" aria-label="Remove this site type">×</button>
      </div>`;
  }

  // Draws the editor into `container` with the given types (or two blank rows).
  window.renderSiteTypesEditor = function(container, types){
    const start = (types && types.length) ? types : [{ name: '', count: 1, price: '' }, { name: '', count: 1, price: '' }];
    container.innerHTML = `
      <div class="st-rows">${start.map(rowHtml).join('')}</div>
      <button type="button" class="st-add">+ Add a site type</button>
      <div class="st-hint">One row for each kind of site, with its own nightly price. Put 0 for a free site; free sites are one night, like a free stay. Guests pick a site when they book.</div>`;
    const rows = container.querySelector('.st-rows');
    container.querySelector('.st-add').addEventListener('click', () => {
      rows.insertAdjacentHTML('beforeend', rowHtml({ name: '', count: 1, price: '' }));
      container.dispatchEvent(new Event('input', { bubbles: true }));
    });
    rows.addEventListener('click', e => {
      if(!e.target.classList.contains('st-remove')) return;
      if(rows.children.length <= 1) return;
      e.target.closest('.st-row').remove();
      container.dispatchEvent(new Event('input', { bubbles: true }));
    });
  };

  // Returns { types, error }. Blank rows are skipped.
  window.readSiteTypesEditor = function(container){
    const types = [];
    for(const row of container.querySelectorAll('.st-row')){
      const name = row.querySelector('.st-name').value.trim();
      const countRaw = row.querySelector('.st-count').value;
      const priceRaw = row.querySelector('.st-price').value;
      if(!name && priceRaw === '') continue;
      if(!name) return { error: 'Give each site type a name, like "50-amp hookup".' };
      const count = parseInt(countRaw, 10);
      if(!(count >= 1 && count <= 200)) return { error: `Enter how many "${name}" sites you have.` };
      if(priceRaw === '') return { error: `Enter a nightly price for "${name}" (0 if it's free).` };
      const price = Math.round(parseFloat(priceRaw) * 100) / 100;
      if(!(price >= 0 && price <= 1000)) return { error: `The price for "${name}" must be between $0 and $1,000.` };
      types.push({ id: row.dataset.id, name, count, price });
    }
    if(types.length < 2) return { error: 'Add at least two site types, or turn off "different prices" and use one price.' };
    if(types.length > 12) return { error: 'A listing can have up to 12 site types.' };
    return { types };
  };

  // What the trigger will store, for showing and for the payload.
  window.siteTypesSummary = function(types){
    const paid = types.map(t => Number(t.price)).filter(p => p > 0);
    return {
      spots: types.reduce((a, t) => a + t.count, 0),
      minPaid: paid.length ? Math.min(...paid) : null,
      anyPaid: paid.length > 0,
    };
  };
})();
