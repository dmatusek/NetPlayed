// Renders the icon SVG to PNG (CurseForge) and a square 64x64 TGA (WoW TOC icon).
// Usage: npm i @resvg/resvg-js@2.6.2 && node tools/render-icon.js media/icon.svg media
const { Resvg } = require('@resvg/resvg-js');
const fs = require('fs');
const [svgPath, outDir] = process.argv.slice(2);
const svg = fs.readFileSync(svgPath, 'utf8');
const render = (src, size) => new Resvg(src, { fitTo: { mode: 'width', value: size } }).render();

fs.writeFileSync(`${outDir}/icon-400.png`, render(svg, 400).asPng());

// WoW masks icons itself, so the in-game version uses a square background.
const square = svg.replace('rx="96" fill="#1f2631"', 'rx="0" fill="#1f2631"')
                  .replace(/<rect x="10"[^>]*\/>/, '');
const img = render(square, 64);
const w = img.width, h = img.height, px = img.pixels; // RGBA, top-down
const header = Buffer.alloc(18);
header[2] = 2;                    // uncompressed true-color
header.writeUInt16LE(w, 12);
header.writeUInt16LE(h, 14);
header[16] = 32;                  // bits per pixel
header[17] = 0x28;                // 8 alpha bits, top-left origin
const body = Buffer.alloc(w * h * 4);
for (let i = 0; i < w * h; i++) { // RGBA -> BGRA
  body[i*4] = px[i*4+2]; body[i*4+1] = px[i*4+1];
  body[i*4+2] = px[i*4]; body[i*4+3] = px[i*4+3];
}
fs.writeFileSync(`${outDir}/icon.tga`, Buffer.concat([header, body]));
console.log('done', w, h);

// Transparent variant for the CurseForge project page (if present).
const transparentPath = svgPath.replace(/icon\.svg$/, 'icon-transparent.svg');
if (fs.existsSync(transparentPath)) {
  fs.writeFileSync(`${outDir}/icon-400-transparent.png`,
    render(fs.readFileSync(transparentPath, 'utf8'), 400).asPng());
}
