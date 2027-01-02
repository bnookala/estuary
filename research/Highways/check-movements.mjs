// Run with node research/Highways/check-movements.mjs. This checks the
// geometry returned to the explorer, not vertical clearance or traffic.
import assert from 'node:assert/strict';
import './Service.js';
import './System.js';

const services = serviceTypes(), systems = systemTypes();
const types = [...services, ...systems];
const ids = new Set(types.map(t => t.id));
assert.equal(services.length, 36);
assert.equal(systems.length, 29);
assert.equal(ids.size, types.length, 'Repeated junction ID');

// Independent movement requirements, in the left-driving frame.
// An omitted turn must stay unavailable even when geometry changes.
const tees = new Set([
  'directional-t', 'semi-t', 'flying-y', 'trumpet-in', 'trumpet-out',
  'double-loop', 'fork', 'flyover-fork', 'trunk-to-spur'
]);
const partial = {
  half: 'WN WS NW SW', exit: 'WN WS', entrance: 'NE SE',
  paired: 'WN WS NE SE', exits: 'WN WS EN ES', entrances: 'NE SE NW SW',
  'three-ramp': 'WN WS NE SE EN ES', directional: 'WN NE ES SW', 'no-access': '',
  fork: 'WN NW', 'flyover-fork': 'WN NW', 'trunk-to-spur': 'WN EN',
  'one-quadrant': 'WN NW', 'half-stack': 'WS SW NE EN',
  slips: 'WN NE ES SW', 'three-quadrant': 'WN NW NE EN ES SE', overpass: ''
};
for (const id of [...tees, ...Object.keys(partial)]) assert(ids.has(id), id);

function movements(type) {
  const arms = tees.has(type.id) ? ['W','E','N'] : ['W','E','N','S'];
  const full = !Object.hasOwn(partial, type.id);
  assert.equal(type.legs, arms.length, type.id);
  assert.equal(type.complete, full, type.id);
  if (full) return arms.flatMap(a => arms.filter(b => b !== a).map(b => a+b));
  const through = arms.length === 3 ? ['WE','EW'] : ['WE','EW','NS','SN'];
  return through.concat(partial[type.id].split(' ').filter(Boolean));
}

// The generators emit one continuous absolute SVG path per movement. A
// second M would teleport a vehicle even if both endpoints were correct.
function coordinates(d, label) {
  const points = [];
  const sizes = { M:2, L:2, Q:4, C:6 };
  for (const command of d.split(/(?=[MLQC])/)) {
    const op = command[0], args = command.slice(1).trim().split(/\s+/).map(Number);
    assert.equal(op === 'M', points.length === 0, label);
    assert.equal(args.length, sizes[op], label);
    for (let k = 0; k < args.length; k += 2) {
      const x = args[k], y = args[k+1];
      assert(Number.isFinite(x) && Number.isFinite(y), label);
      assert(x >= 0 && x <= 1000 && y >= 0 && y <= 650, label);
      points.push([x,y]);
    }
  }
  assert(points.length > 1, label);
  return points;
}

// The side switch mirrors the geometry and relabels west and east. Check
// the result against the actual inbound and outbound lane on each side.
const incoming = { W:[45,310], E:[955,340], N:[515,40], S:[485,610] };
const outgoing = { W:[45,340], E:[955,310], N:[485,40], S:[515,610] };
const reflect = key => key.replace(/[WE]/g, c => c === 'W' ? 'E' : 'W');
const shear = ([x,y], skew) => [x + skew*(y-325), y];

let paths = 0, layouts = 0, trips = 0;
const scales = [.85, 1, 1.15];
for (const type of types) {
  const expected = movements(type);
  trips += expected.length;
  const shapes = new Set();
  for (const spread of scales) for (const reach of scales) for (const loop of scales) {
    // Skew acts on the whole diagram after the paths have been fitted.
    const p = Object.freeze({spread, reach, loop, skew:0});
    const label = type.id + ' ' + JSON.stringify(p);
    const geometry = type.build(p);
    assert.deepEqual(type.build(p), geometry, label + ' replay');
    const keys = Object.keys(geometry.paths);
    assert.deepEqual(keys.sort(), expected.slice().sort(), label);
    assert(geometry.roads.length > 0, label);
    for (const road of geometry.roads) {
      assert(['main','local','ramp'].includes(road.kind), label);
      assert(Number.isInteger(road.level) && road.level >= 0, label);
      coordinates(road.d, label + ' ' + road.kind);
    }
    shapes.add(JSON.stringify(geometry.paths));
    const routes = keys.map(key => [key, coordinates(geometry.paths[key], label + ' ' + key)]);
    for (const right of [false,true]) for (const skew of [-.15,0,.15]) {
      layouts++;
      for (const [key, points] of routes) {
        const [src,dst] = right ? reflect(key) : key;
        const project = ([x,y]) => shear([right ? 1000-x : x, y], skew);
        const msg = label + ' ' + src + dst + (right ? ' right' : ' left');
        assert.deepEqual(project(points[0]), shear((right ? outgoing : incoming)[src],skew), msg);
        assert.deepEqual(project(points.at(-1)), shear((right ? incoming : outgoing)[dst],skew), msg);
        paths++;
      }
    }
  }
  // The straight no-access crossing has only the global skew control.
  if (type.id !== 'no-access') assert(shapes.size > 1, type.id + ' ignores geometry controls');
}
console.log(types.length + ' cases (' + services.length + ' service, ' + systems.length +
  ' system), ' + trips + ' movements per side, ' + layouts + ' layouts, ' + paths + ' path checks passed');
