// Renders the icon SVGs to PNG (CurseForge) and 64x64 TGA (in-game textures).
// Usage: npm i @resvg/resvg-js@2.6.2 && node tools/render-icon.js media/icon.svg media
const { Resvg } = require('@resvg/resvg-js');
const fs = require('fs');
const [svgPath, outDir] = process.argv.slice(2);
const svg = fs.readFileSync(svgPath, 'utf8');
const render = (src, size) => new Resvg(src, { fitTo: { mode: 'width', value: size } }).render();

// Uncompressed 32-bit TGA, top-left origin (readable by the WoW client).
function writeTga(file, img) {
  const w = img.width, h = img.height, px = img.pixels; // RGBA, top-down
  const header = Buffer.alloc(18);
  header[2] = 2;                  // uncompressed true-color
  header.writeUInt16LE(w, 12);
  header.writeUInt16LE(h, 14);
  header[16] = 32;                // bits per pixel
  header[17] = 0x28;              // 8 alpha bits, top-left origin
  const body = Buffer.alloc(w * h * 4);
  for (let i = 0; i < w * h; i++) { // RGBA -> BGRA
    body[i * 4] = px[i * 4 + 2]; body[i * 4 + 1] = px[i * 4 + 1];
    body[i * 4 + 2] = px[i * 4]; body[i * 4 + 3] = px[i * 4 + 3];
  }
  fs.writeFileSync(file, Buffer.concat([header, body]));
}

// CurseForge project image with dark rounded background.
fs.writeFileSync(`${outDir}/icon-400.png`, render(svg, 400).asPng());

// TOC icon: WoW masks icons itself, so this one uses a square background.
const square = svg.replace('rx="96" fill="#1f2631"', 'rx="0" fill="#1f2631"')
                  .replace(/<rect x="10"[^>]*\/>/, '');
writeTga(`${outDir}/icon.tga`, render(square, 64));

// Transparent variant: CurseForge image and in-game texture (title, minimap).
const transparentPath = svgPath.replace(/icon\.svg$/, 'icon-transparent.svg');
if (fs.existsSync(transparentPath)) {
  const t = fs.readFileSync(transparentPath, 'utf8');
  fs.writeFileSync(`${outDir}/icon-400-transparent.png`, render(t, 400).asPng());
  writeTga(`${outDir}/icon-transparent.tga`, render(t, 64));
}
// Small gear for the settings button (white, tinted in game).
const gearPath = svgPath.replace(/icon\.svg$/, 'gear.svg');
if (fs.existsSync(gearPath)) {
  writeTga(`${outDir}/gear.tga`, render(fs.readFileSync(gearPath, 'utf8'), 32));
}
console.log('done');
