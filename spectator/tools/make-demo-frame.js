// Build a demo spectator frame from the real tileset config.
const fs = require('fs');
const root = process.argv[2] || 'Z:/workspace/Cataclysm/Cataclysm-BOYD-web';
const tileset = process.argv[3] || 'UltimateCataclysm';
const cfg = JSON.parse(fs.readFileSync(`${root}/gfx/${tileset}/tile_config.json`, 'utf8'));
const ids = [];
for (const group of cfg['tiles-new'] || []) {
  for (const entry of group.tiles || []) {
    const list = Array.isArray(entry.id) ? entry.id : [entry.id];
    for (const id of list) if (entry.fg !== undefined || entry.bg !== undefined) ids.push(id);
    if (ids.length > 60) break;
  }
  if (ids.length > 60) break;
}
if (!ids.length) throw new Error('no tile ids found');
const w = 40, h = 24, tiles = [];
for (let y = 0; y < h; y++) {
  for (let x = 0; x < w; x++) {
    tiles.push({ x, y, id: ids[(x * 7 + y * 3) % ids.length], light: (x + y) % 5 });
  }
}
const frame = {
  v: 1, turn: 1, w, h,
  tileWidth: (cfg.tile_info && cfg.tile_info[0].width) || 32,
  tileHeight: (cfg.tile_info && cfg.tile_info[0].height) || 32,
  cam: { x: 0, y: 0, z: 0 },
  tiles,
  messages: [{ turn: 1, text: 'Demo frame: world tiles rendered from the real tileset config.' }]
};
fs.writeFileSync(`${root}/spectator/demo-frame.json`, JSON.stringify(frame));
console.log(`wrote demo-frame.json with ${ids.length} distinct tile ids`);
