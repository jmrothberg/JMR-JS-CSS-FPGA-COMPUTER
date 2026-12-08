// Run with node tests/check_canal_run.cjs. No real clock or display required.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const path = require("node:path");

const html = fs.readFileSync(path.join(__dirname, "../storage/STARWARS.HTML"), "utf8");
const script = html.match(/<script data-ku5p-canvas>([\s\S]*?)<\/script>/)[1];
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
  Math: Object.create(Math),
  document: { getElementById: () => ({ getContext: () => canvas }) },
  tbSessionFrame: noop, tbSessionProgram: noop, tbSessionProperty: noop, sound: noop,
  tbSessionListen: (event, callback) => { events[event] = callback; }
};
game.Math.random = () => (seed = seed * 16807 % 2147483647) / 2147483647;
vm.runInNewContext(script, game);

for (let i = 0; i < 650; i++) game.frame();
assert(game.state.won || game.state.over);
events.keydown({keyCode: 82});
assert.equal(game.state.dist, 0);
assert.equal(game.finishGate, null);

// Keep the player alive to exercise the finish even if a drone hits.
game.state.lives = 100;
events.keydown({keyCode: 32});
for (let i = 0; i < 650; i++) game.frame();
assert.equal(game.state.won, 1);
assert.equal(game.state.finishSpawned, 1);
const score = game.state.score;
game.frame();
assert.equal(game.state.score, score);
events.keydown({keyCode: 82});
game.frame();
assert.equal(game.state.won, 0);
assert.equal(game.state.dist, 13);
console.log("PASS idle, finish coordinates, win and restart");
