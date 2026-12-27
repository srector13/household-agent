// render_dc.js <board.dc.html> <out.png> [scale]: plain local render of one artboard (not the real canvas viewer).
// Takes the <helmet> contents and the markup inside <x-dc>, drops {{holes}} support (static boards only).
const { chromium } = require('playwright');
const fs = require('fs');
(async () => {
  const [src, out, scale] = process.argv.slice(2);
  const html = fs.readFileSync(src, 'utf8');
  const xdc = html.match(/<x-dc>([\s\S]*?)<\/x-dc>/);
  if (!xdc) { console.error('no <x-dc> in ' + src); process.exit(2); }
  let body = xdc[1];
  const helmet = (body.match(/<helmet>([\s\S]*?)<\/helmet>/) || [,''])[1];
  body = body.replace(/<helmet>[\s\S]*?<\/helmet>/, '');
  const props = html.match(/data-props='([^']*)'/);
  let w = 390, h = 844;
  try { const p = JSON.parse(props[1].replace(/&amp;/g, '&').replace(/&#39;/g, "'")); w = p.$preview.width; h = p.$preview.height; } catch (e) {}
  const page_html = `<!doctype html><html><head><meta charset="utf-8">${helmet}</head><body>${body}</body></html>`;
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: w, height: h }, deviceScaleFactor: Number(scale || 2) });
  const errors = [];
  page.on('pageerror', e => errors.push(String(e)));
  await page.setContent(page_html, { waitUntil: 'load' });
  await page.waitForTimeout(400);
  // report overflow: elements whose text is clipped or that stick out of the root frame
  const report = await page.evaluate(({ w, h }) => {
    const bad = [];
    for (const el of document.querySelectorAll('body *')) {
      const cs = getComputedStyle(el);
      const r = el.getBoundingClientRect();
      if (!r.width || !r.height) continue;
      const own = [...el.childNodes].some(n => n.nodeType === 3 && n.textContent.trim());
      if (own && (el.scrollWidth > el.clientWidth + 1) && cs.overflow !== 'visible') bad.push('clipped text: "' + el.textContent.trim().slice(0, 50) + '"');
      if (own && (r.right > w + 0.5 || r.left < -0.5)) bad.push('outside frame horizontally: "' + el.textContent.trim().slice(0, 50) + '" x=' + Math.round(r.left) + '..' + Math.round(r.right));
      if (cs.textOverflow === 'ellipsis') bad.push('ellipsis style on: "' + el.textContent.trim().slice(0, 50) + '"');
    }
    const root = document.body.firstElementChild;
    return { bad: [...new Set(bad)].slice(0, 40), rootH: root ? Math.round(root.getBoundingClientRect().height) : 0, scrollH: document.documentElement.scrollHeight };
  }, { w, h });
  await page.screenshot({ path: out, clip: { x: 0, y: 0, width: w, height: h } });
  await browser.close();
  console.log(JSON.stringify({ out, w, h, ...report, errors }));
})();
