// Renders the logo glyphs alone (no tile, transparent) for use inside the app and the share sheet.
//   node ios/icon-src/render-marks.js
// LogoMark-<Mark>.imageset: "any" uses the white-tile ink, "dark" the black-tile ink, at 1x/2x/3x of 60 pt.
// No purple, on purpose (hue 232–335 is banned).
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const HERE = __dirname;
const APP_ASSETS = path.join(HERE, '..', 'SecondBrain', 'Assets.xcassets');
const SHARE_ASSETS = path.join(HERE, '..', 'SecondBrainShare', 'Assets.xcassets');

// Same geometry as render.js (100×100 box); cropped to the glyph so it fills the image.
const MARKS = {
  Caught: '<path d="M75.6 47.5A26 26 0 1 1 54.5 26.4" fill="none" stroke="G" stroke-width="7" stroke-linecap="round"/>' +
          '<circle cx="50" cy="52" r="9" fill="G"/>',
  Minds: '<circle cx="39" cy="50" r="19" fill="none" stroke="G" stroke-width="7"/>' +
         '<circle cx="61" cy="50" r="19" fill="none" stroke="G" stroke-width="7"/>',
  Loop: '<g transform="translate(0 3)"><path d="M78 50A28 28 0 0 0 22 50A22 22 0 0 0 66 50A16 16 0 0 0 34 50" ' +
        'fill="none" stroke="G" stroke-width="6.5" stroke-linecap="round"/><circle cx="34" cy="50" r="6.5" fill="G"/></g>',
  Orbit: '<circle cx="50" cy="51" r="24" fill="none" stroke="G" stroke-width="6.5"/>' +
         '<circle cx="67" cy="34" r="8.5" fill="G"/>',
};
const INK = { light: ['#0A6CFF', '#0FB5A8'], dark: ['#2E8BFF', '#2FE0D2'] };
const BASE = 60;

function svg(mark, ink, px) {
  const body = MARKS[mark].replace(/"G"/g, '"url(#ink)"');
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="16 16 68 68" width="${px}" height="${px}">
  <defs><linearGradient id="ink" x1="22" y1="78" x2="78" y2="22" gradientUnits="userSpaceOnUse">
    <stop offset="0" stop-color="${ink[0]}"/><stop offset="1" stop-color="${ink[1]}"/></linearGradient></defs>
  ${body}
</svg>`;
}

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage();
  const targets = [[APP_ASSETS, Object.keys(MARKS)], [SHARE_ASSETS, ['Caught']]];
  for (const [root, marks] of targets) {
    if (!fs.existsSync(root)) {
      fs.mkdirSync(root, { recursive: true });
      fs.writeFileSync(path.join(root, 'Contents.json'), JSON.stringify({ info: { author: 'xcode', version: 1 } }, null, 2) + '\n');
    }
    for (const mark of marks) {
      const dir = path.join(root, `LogoMark-${mark}.imageset`);
      fs.mkdirSync(dir, { recursive: true });
      const images = [];
      for (const [look, ink] of Object.entries(INK)) {
        for (const scale of [1, 2, 3]) {
          const px = BASE * scale;
          const file = `logomark-${mark.toLowerCase()}-${look}@${scale}x.png`;
          await page.setViewportSize({ width: px, height: px });
          await page.setContent(`<html><body style="margin:0;background:transparent">${svg(mark, ink, px)}</body></html>`);
          await page.locator('svg').screenshot({ path: path.join(dir, file), omitBackground: true });
          const img = { filename: file, idiom: 'universal', scale: `${scale}x` };
          if (look === 'dark') img.appearances = [{ appearance: 'luminosity', value: 'dark' }];
          images.push(img);
        }
      }
      fs.writeFileSync(path.join(dir, 'Contents.json'), JSON.stringify({
        images, info: { author: 'xcode', version: 1 },
        properties: { 'template-rendering-intent': 'original', 'preserves-vector-representation': false },
      }, null, 2) + '\n');
      console.log('wrote', path.relative(path.join(HERE, '..'), dir));
    }
  }
  await browser.close();
})();
