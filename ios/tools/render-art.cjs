// Renders the web clock's SVG artwork into PNG layers for the iOS app.
// Every layer shares one square viewBox (-250..250) centered on the pivot, so the app can stack them
// and rotate each hand image around its center. One unit = image width / 500.
// Usage: NODE_PATH=$(npm root -g) node ios/tools/render-art.cjs
const path = require('path');
const { chromium } = require('playwright');
const root = path.resolve(__dirname, '../..');
const fonts = path.join(root, 'ios/MetalAlarm/Resources/Fonts');
const out = path.join(root, 'ios/MetalAlarm/Resources/Art');

(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1200, height: 1200 }, deviceScaleFactor: 1 });
  await p.route(/fonts\.(googleapis|gstatic)/, (r) => r.abort());
  await p.goto('file://' + path.join(root, 'index.html'));
  await p.addStyleTag({ content: `@font-face { font-family: "Cinzel"; font-weight: 500 900; src: url("file://${fonts}/Cinzel.ttf"); }` });
  await p.evaluate(() => document.fonts.load('700 30px Cinzel'));
  await p.waitForTimeout(500);
  await p.evaluate(() => {
    window.__clock = document.querySelector('#clock').cloneNode(true);
    document.body.innerHTML = '<div id="stage-out"></div>';
    const st = document.createElement('style');
    st.textContent = 'html, body { background: transparent !important; margin: 0; padding: 0; overflow: visible !important; } #stage-out svg { display: block; } canvas, #wall, #moon { display: none !important; }';
    document.head.appendChild(st);
  });

  // Which top-level pieces of the SVG go in each layer.
  const layers = {
    'face.png': 'face', 'hand-hour.png': 'hour', 'hand-min.png': 'min', 'hand-sec.png': 'sec', 'cap.png': 'cap', 'glass.png': 'glass'
  };
  for (const [name, spec] of Object.entries(layers)) {
    await p.evaluate(({ spec }) => {
      const s = window.__clock.cloneNode(true);
      s.removeAttribute('id'); s.setAttribute('viewBox', '-250 -250 500 500');
      s.setAttribute('width', 1200); s.setAttribute('height', 1200); s.style.width = s.style.height = '1200px';
      const kids = [...s.children].filter((c) => c.tagName !== 'defs');
      const shadows = s.querySelector('#sh-hour').parentNode;
      const hands = ['#hand-hour', '#hand-min', '#hand-sec'].map((q) => s.querySelector(q));
      const cap = kids.filter((c) => c.tagName === 'circle' && (c.getAttribute('r') === '12' || c.getAttribute('r') === '4'));
      const glass = kids.filter((c) => (c.tagName === 'path' && c.getAttribute('fill') === 'url(#glass)') || (c.tagName === 'circle' && c.getAttribute('r') === '171'));
      let keep;
      if (spec === 'face') keep = kids.filter((c) => c !== shadows && !hands.includes(c) && !cap.includes(c) && !glass.includes(c));
      else if (spec === 'cap') keep = cap;
      else if (spec === 'glass') keep = glass;
      else keep = [s.querySelector('#hand-' + spec)];
      kids.forEach((c) => { if (!keep.includes(c)) c.remove(); });
      const o = document.querySelector('#stage-out'); o.innerHTML = ''; o.appendChild(s);
    }, { spec });
    await p.waitForTimeout(200);
    await p.locator('#stage-out svg').screenshot({ path: path.join(out, name), omitBackground: true });
    console.log('wrote', name);
  }

  // App icon: full-bleed, opaque, 1024px
  await p.setViewportSize({ width: 1024, height: 1024 });
  await p.goto('file://' + path.join(root, 'icon.svg'));
  await p.evaluate(() => {
    const s = document.querySelector('svg');
    s.setAttribute('width', 1024); s.setAttribute('height', 1024);
    s.querySelector('rect').setAttribute('rx', 0);
    document.documentElement.style.background = '#070405';
  });
  await p.screenshot({ path: path.join(root, 'ios/MetalAlarm/Assets.xcassets/AppIcon.appiconset/icon-1024.png'), omitBackground: false });
  console.log('wrote icon-1024.png');
  await b.close();
})();
