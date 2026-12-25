// Renders the home-screen / app icon from the live page: spiked clock at 10:09, blood pouring off the top,
// a red moon with a crow crossing it. Writes a 1024px master; resize with PIL or sips.
// Usage: NODE_PATH=$(npm root -g) node ios/tools/render-icon.cjs out.png
const path = require('path');
const { chromium } = require('playwright');
const root = path.resolve(__dirname, '../..');
const fonts = path.join(root, 'ios/MetalAlarm/Resources/Fonts');

(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1024, height: 1024 }, deviceScaleFactor: 1 });
  await p.clock.setFixedTime(new Date(2026, 9, 31, 10, 9, 36));
  await p.route(/fonts\.(googleapis|gstatic)/, (r) => r.abort());
  await p.goto('file://' + path.join(root, 'index.html'));
  await p.addStyleTag({ content: `
    @font-face { font-family: Cinzel; font-weight: 500 900; src: url("file://${fonts}/Cinzel.ttf"); }
    header, .readout, .actions, .panel, #display-exit, .lock-note, #omen-banner { display: none !important; }
    .wrap { padding: 0 !important; max-width: none !important; height: 100%; justify-content: center; }
    .stage { width: 100% !important; margin-top: 150px !important; }
    #clock { width: 70% !important; }
    #moon { top: -250px !important; right: -300px !important; width: 860px !important; height: 860px !important; }
    #crow { position: fixed; z-index: 120; right: 70px; top: 96px; width: 230px; filter: drop-shadow(0 0 7px rgba(230,40,50,.95)); }
  `});
  await p.evaluate(() => {
    document.body.classList.add('flock');
    document.body.insertAdjacentHTML('beforeend', `<svg id="crow" viewBox="-0.8 -1 1.6 1.2"><path fill="#030102" d="
      M.64 -.02 Q.52 -.11 .4 -.14 Q.2 -.13 0 -.09 Q-.2 -.06 -.34 -.05 L-.64 -.11 L-.7 0 L-.62 .08 L-.32 .07 Q0 .13 .28 .09 Q.42 .05 .5 0 Z
      M.2 -.08 Q.18 -.47 -.08 -.79 L-.1 -.72 L-.19 -.8 L-.22 -.69 L-.28 -.75 L-.3 -.63 L-.37 -.66 L-.37 -.54 L-.42 -.54 Q-.26 -.25 -.08 -.05 Z
      M.14 -.08 Q.12 -.55 -.14 -.88 L-.16 -.9 L-.2 -.8 L-.25 -.9 L-.28 -.77 L-.34 -.84 L-.36 -.7 L-.43 -.74 L-.43 -.6 L-.48 -.6 Q-.32 -.28 -.14 -.05 Z"/></svg>`);
    window.__metal.fx.resize();
    return document.fonts.load('700 20px Cinzel');
  });
  await p.waitForTimeout(7000);
  await p.screenshot({ path: process.argv[2] || 'icon-1024.png' });
  await b.close();
})();
