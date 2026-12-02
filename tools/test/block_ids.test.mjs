import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';

const shaders = path.resolve(import.meta.dirname, '..', '..', 'shaders');
const read = rel => fs.readFileSync(path.join(shaders, rel), 'utf8');

const ids = new Map([...read('include/block_ids.glsl').matchAll(/^#define BLOCK_ID_(\w+) (\d+)$/gm)].map(m => [m[1], Number(m[2])]));
const entries = new Map([...read('block.properties').matchAll(/^block\.(\d+)\s*=\s*(.+)$/gm)].map(m => [Number(m[1]), m[2].trim().split(/\s+/)]));

// The word that one of the blocks of an id must contain, where the name of the define is not a block name.
const WORD = {
  LIT_FURNACE: 'furnace', REDSTONE_WIRE_HIGH: 'redstone_wire', REDSTONE_WIRE_LOW: 'redstone_wire', GROUND_PLANT: 'grass',
  FLOWER: 'dandelion', CROP: 'wheat', TALL_PLANT_LOWER: 'tall_grass', TALL_PLANT_UPPER: 'tall_grass', CLIMBING_PLANT: 'vine',
  TALL_SEAGRASS_LOWER: 'tall_seagrass', TALL_SEAGRASS_UPPER: 'tall_seagrass', STILL_PLANT: 'leaf_litter', DRIFT_SAND: 'sand',
  DRIFT_SNOW: 'snow',
};

test('every named id exists in block.properties and is used once', () => {
  assert.ok(ids.size >= 60, `only ${ids.size} ids found`);
  for (const [name, id] of ids) assert.ok(entries.has(id), `BLOCK_ID_${name} = ${id} has no block.${id} entry`);
  assert.equal(new Set(ids.values()).size, ids.size, 'two names share one id');
});

test('the blocks of an id carry the name of the define', () => {
  for (const [name, id] of ids) {
    const word = WORD[name] ?? name.toLowerCase();
    const blocks = entries.get(id).map(t => t.replace(/^minecraft:/, ''));
    assert.ok(blocks.some(b => b.includes(word)), `BLOCK_ID_${name} = ${id}: none of ${blocks.slice(0, 4).join(' ')} contains "${word}"`);
    if (name.endsWith('_LOWER')) assert.ok(entries.get(id).every(t => t.includes('half=lower')), `${name} is not the lower half`);
    if (name.endsWith('_UPPER')) assert.ok(entries.get(id).every(t => t.includes('half=upper')), `${name} is not the upper half`);
  }
});

test('the light table has one named emitter per id, in the order of block.properties', () => {
  const count = Number(read('include/lighting/lightfield.glsl').match(/#define LF_TABLE_COUNT (\d+)/)[1]);
  const emitters = [...ids].filter(([, id]) => id >= 1 && id <= count).sort((a, b) => a[1] - b[1]);
  assert.deepEqual(emitters.map(([, id]) => id), Array.from({ length: count }, (_, i) => i + 1));
});

test('the shaders compare block ids by name, not by number', () => {
  for (const file of ['include/emitter.glsl', 'include/foliage_wind.glsl']) {
    const bare = [...read(file).matchAll(/\bid\s*(?:==|!=|>=|<=|<|>)\s*\d/g)];
    assert.deepEqual(bare.map(m => m[0]), [], `${file} compares an id with a number`);
  }
});

test('every BLOCK_ID name that a shader uses is defined once', () => {
  const defined = new Set([...ids.keys()].map(n => `BLOCK_ID_${n}`));
  const derived = new Set(['BLOCK_ID_FOLIAGE_MIN', 'BLOCK_ID_FOLIAGE_MAX']);
  const walk = dir => fs.readdirSync(dir, { withFileTypes: true }).flatMap(e => (e.isDirectory() ? walk(path.join(dir, e.name)) : [path.join(dir, e.name)]));
  for (const file of walk(shaders).filter(f => /\.(glsl|fsh|vsh|csh|gsh)$/.test(f))) {
    const text = fs.readFileSync(file, 'utf8');
    const rel = path.relative(shaders, file).split(path.sep).join('/');
    for (const m of text.matchAll(/\bBLOCK_ID_[A-Z0-9_]+\b/g)) assert.ok(defined.has(m[0]) || derived.has(m[0]), `${rel} uses ${m[0]}, which is not defined`);
    if (rel !== 'include/block_ids.glsl') {
      for (const m of text.matchAll(/^#define (BLOCK_ID_[A-Z0-9_]+)/gm)) assert.ok(derived.has(m[1]), `${rel} defines ${m[1]} again`);
    }
  }
});
