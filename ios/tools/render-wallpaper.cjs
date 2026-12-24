// Renders a lock-screen wallpaper (no hands; the iPhone's own clock shows the time on top).
// Usage: NODE_PATH=$(npm root -g) node ios/tools/render-wallpaper.cjs out.png
const path = require('path');
const { chromium } = require('playwright');
const root = path.resolve(__dirname, '../..');
const fonts = path.join(root, 'ios/MetalAlarm/Resources/Fonts');

(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 430, height: 932 }, deviceScaleFactor: 3 });
  await p.route(/fonts\.(googleapis|gstatic)/, (r) => r.abort());
  await p.goto('file://' + path.join(root, 'index.html'));
  await p.addStyleTag({ content: `
    @font-face { font-family: Cinzel; font-weight: 500 900; src: url("file://${fonts}/Cinzel.ttf"); }
    header, .readout, .actions, .panel, #display-exit, .lock-note,
    #hand-hour, #hand-min, #hand-sec, #sh-hour, #sh-min, #sh-sec { display: none !important; }
    .wrap { padding-block: 0 !important; height: 100%; justify-content: flex-start; }
    .stage { margin-top: 330px !important; width: 100% !important; }
  `});
  await p.evaluate(() => { window.__metal.fx.setHandDrips(false); window.__metal.fx.resize(); return document.fonts.load('700 20px Cinzel'); });
  // let the blood run for a while so the stains build up
  await p.waitForTimeout(9000);
  await p.screenshot({ path: process.argv[2] || 'wallpaper.png' });
  await b.close();
})();
