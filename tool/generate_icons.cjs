// Requires Node.js and sharp on the module search path (or NODE_PATH).
// Run from any directory: node tool/generate_icons.cjs
// The SVG in assets/branding is the source of truth; no app build is needed.
const fs = require('node:fs/promises');
const path = require('node:path');
const sharp = require('sharp');

const root = path.resolve(__dirname, '..');
const densities = { mdpi: 1, hdpi: 1.5, xhdpi: 2, xxhdpi: 3, xxxhdpi: 4 };

async function save(relativePath, data) {
  const target = path.join(root, relativePath);
  await fs.mkdir(path.dirname(target), { recursive: true });
  await fs.writeFile(target, data);
}

async function main() {
  const source = await fs.readFile(path.join(root, 'assets/branding/laixin-icon.svg'), 'utf8');

  function replaceRequired(svg, pattern, replacement) {
    const result = svg.replace(pattern, replacement);
    if (result === svg) throw new Error(`Missing SVG element: ${pattern}`);
    return result;
  }

  // Keep the supplied artwork intact. Export separate variants for platforms
  // that mask their own icons, instead of filling baked-in rounded corners.
  const rounded = replaceRequired(source, /<rect\b[^>]*stroke="url\(#rim\)"[^>]*\/>/, '');
  const fullBleed = replaceRequired(rounded, '<g clip-path="url(#clip)">', '<g>');
  const foreground = replaceRequired(fullBleed, /<rect\b[^>]*fill="url\(#bg\)"[^>]*\/>/, '');
  const definitions = source.match(/<defs>[\s\S]*?<\/defs>/);
  if (!definitions) throw new Error('Missing SVG definitions');
  const backdrop = `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
${definitions[0]}
<rect width="1024" height="1024" fill="url(#bg)"/>
</svg>`;

  // Rasterize once at high resolution to preserve the gradients and shadows.
  async function raster(svg) {
    return sharp(Buffer.from(svg), { density: 192 }).png().toBuffer();
  }
  const masters = {
    rounded: await raster(rounded),
    fullBleed: await raster(fullBleed),
    foreground: await raster(foreground),
    backdrop: await raster(backdrop),
  };

  async function png(variant, size, opaque = false) {
    const image = sharp(masters[variant]).resize(size, size);
    return (opaque ? image.removeAlpha() : image).png().toBuffer();
  }

  async function adaptiveForeground(size, artworkSize) {
    const artwork = await png('foreground', artworkSize);
    const offset = Math.floor((size - artworkSize) / 2);
    return sharp({
      create: {
        width: size,
        height: size,
        channels: 4,
        background: { r: 0, g: 0, b: 0, alpha: 0 },
      },
    }).composite([{ input: artwork, left: offset, top: offset }]).png().toBuffer();
  }

  await save('web/favicon.svg', rounded);
  await save('web/favicon.png', await png('rounded', 32));
  await save('web/icons/apple-touch-icon.png', await png('fullBleed', 180, true));
  for (const size of [192, 512]) {
    await save(`web/icons/Icon-${size}.png`, await png('rounded', size));
    // Fill the canvas; the browser applies its own outer mask.
    await save(`web/icons/Icon-maskable-${size}.png`, await png('fullBleed', size, true));
  }

  const catalog = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
  const contents = JSON.parse(await fs.readFile(path.join(root, catalog, 'Contents.json'), 'utf8'));
  const generated = new Set();
  for (const icon of contents.images) {
    if (!icon.filename || generated.has(icon.filename)) continue;
    const size = Math.round(parseFloat(icon.size) * parseFloat(icon.scale));
    // Let iOS apply its own corner radius to an opaque, full-bleed image.
    await save(`${catalog}/${icon.filename}`, await png('fullBleed', size, true));
    generated.add(icon.filename);
  }

  const resources = 'android/app/src/main/res';
  for (const [density, scale] of Object.entries(densities)) {
    await save(`${resources}/mipmap-${density}/ic_launcher.png`, await png('rounded', 48 * scale));
    // The envelope reaches the visible 72 dp viewport; no rounded tile or inset
    // is baked into the foreground. The gradient fills the entire background.
    await save(`${resources}/mipmap-${density}/ic_launcher_foreground.png`, await adaptiveForeground(108 * scale, 72 * scale));
    await save(`${resources}/mipmap-${density}/ic_launcher_background.png`, await png('backdrop', 108 * scale, true));
  }
  await save(`${resources}/mipmap-anydpi-v26/ic_launcher.xml`, `<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>
`);
  console.log('Generated Android, iOS, and Web icons from assets/branding/laixin-icon.svg.');
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
