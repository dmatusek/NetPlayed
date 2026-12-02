// Renders the GitHub social preview (1280x640) from the transparent icon.
// Usage:
//   npm i @resvg/resvg-js@2.6.2 @expo-google-fonts/inter@0.2.3
//   node tools/render-social.js media node_modules/@expo-google-fonts/inter
const { Resvg } = require('@resvg/resvg-js');
const fs = require('fs');
const path = require('path');
const [mediaDir, fontDir] = process.argv.slice(2);

const icon = fs.readFileSync(path.join(mediaDir, 'icon-transparent.svg'), 'utf8');
const iconInner = icon.replace(/^[\s\S]*?<svg[^>]*>/, '').replace(/<\/svg>\s*$/, '');

const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1280 640" width="1280" height="640">
  <rect width="1280" height="640" fill="#1f2631"/>
  <svg x="90" y="110" width="420" height="420" viewBox="0 0 512 512">${iconInner}</svg>
  <g font-family="Inter">
    <text x="580" y="270" font-size="104" font-weight="700" fill="#f0e6d2">NetPlayed</text>
    <text x="584" y="336" font-size="40" font-weight="600" fill="#e0b450">AFK &amp; played time per level</text>
    <text x="584" y="404" font-size="28" fill="#9aa8b8">Net leveling time without AFK,</text>
    <text x="584" y="442" font-size="28" fill="#9aa8b8">plus flight, dungeon and gold.</text>
    <text x="584" y="520" font-size="24" fill="#6f7d8c">Addon for WoW Forever</text>
  </g>
</svg>`;

fs.writeFileSync(path.join(mediaDir, 'social-preview.svg'), svg);
const fontFiles = ['Inter_400Regular.ttf', 'Inter_600SemiBold.ttf', 'Inter_700Bold.ttf']
  .map((f) => path.join(fontDir, f));
const png = new Resvg(svg, {
  font: { fontFiles, loadSystemFonts: false, defaultFontFamily: 'Inter' },
}).render().asPng();
fs.writeFileSync(path.join(mediaDir, 'social-preview.png'), png);
console.log('done');
