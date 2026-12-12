// Run with node tests/check_starwars.cjs. No real clock or display required.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const path = require("node:path");

const html = fs.readFileSync(path.join(__dirname, "../storage/STARWARS.HTML"), "utf8");
const script = html.match(/<script>([\s\S]*?)<\/script>/)[1];
const noop = () => {};
const canvas = new Proxy({}, {
  get(target, key) {
    return target[key] ?? ((...args) => {
      for (const n of args) {
        if (typeof n === "number") assert(Number.isFinite(n), key + " received " + n);
      }
    });
  }
});
const events = {};
let seed = 44;
const game = {
  Image: function() {},
  Math: Object.create(Math),
  document: { getElementById: () => ({ getContext: () => canvas }) },
  tbSessionFrame: noop, tbSessionProgram: noop, tbSessionProperty: noop, sound: noop,
  tbSessionListen: (event, callback) => { events[event] = callback; }
};
game.Math.random = () => (seed = seed * 16807 % 2147483647) / 2147483647;
vm.runInNewContext(script, game);

events.keydown({keyCode: 37});
game.frame();
assert(game.px<0);
events.keyup({keyCode:37});
events.keydown({keyCode:80});
game.frame();
assert.equal(game.state.dist,13);
events.keydown({keyCode:82});
events.keydown({keyCode:32});
for (let i=0;i<40;i++) game.frame();
assert.equal(game.state.lives,3);
assert(game.state.score>=250 && game.chain===1);
events.keydown({keyCode:82});
for (let i = 0; i < 650; i++) game.frame();
assert(game.state.won || game.state.over);
events.keydown({keyCode: 82});
assert.equal(game.state.dist, 0);
assert.equal(game.finishGate, null);

// Fly the real course on the starting shields, using only player inputs.
events.keydown({keyCode:32});
for(let i=0;i<650;i++) {
  const target=game.patrol.find(p=>p.z>game.state.dist);
  if (target) {
    const aim=target.active && target.z-game.state.dist<500?target.dx:target.x;
    const error=aim-game.px-2*game.v;
    for (const [keyCode, down] of [[37,error< -5],[39,error>5]]) {
      events[down?"keydown":"keyup"]({keyCode});
    }
  }
  game.frame();
}
assert.equal(game.chain,12);
assert.equal(game.state.won, 1);
assert.equal(game.state.finishSpawned, 1);
const score = game.state.score;
game.frame();
assert.equal(game.state.score, score);
events.keydown({keyCode: 82});
game.frame();
assert.equal(game.state.won, 0);
assert.equal(game.state.dist, 13);
console.log("PASS steer, pause, fire, idle, 12 gates, win and restart");
