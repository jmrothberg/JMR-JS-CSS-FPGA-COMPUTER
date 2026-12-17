// Exercise the game through the same listeners used by the resident session.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const html = fs.readFileSync(path.join(__dirname, "../storage/MINDCRFT.HTML"), "utf8");
const handlers = {};
const noop = () => {};
let frame, drawings = 0;
const ctx = {
  fillRect: noop, fillText: noop,
  drawImage(image, ...coords) {
    assert(coords.every(Number.isFinite));
    assert(coords[2]>0 && coords[3]>0 && coords[6]>0 && coords[7]>0);
    drawings++;
  }
};
const game = {
  Image: function() {},
  document: {getElementById: () => ({getContext: () => ctx})},
  tbSessionListen: (key, fn) => { handlers[key] = fn; },
  tbSessionFrame: fn => { frame = fn; },
  tbSessionProperty: noop, tbSessionMenus: noop, tbSessionProgram: noop, sound: noop,
};
vm.runInNewContext(html.match(/<script>([\s\S]+?)<\/script>/)[1], game);
function press(keyCode) {
  handlers.keydown({keyCode});
  frame();
  handlers.keyup({keyCode});
}
frame();
assert.equal(game.hit,1);
assert(drawings>0);
drawings=0;
frame();
assert.equal(drawings,0);
const {hx,hy,hz,px,pz}=game;
const pitch=game.pitch;
press(38);
assert(game.pz>pz && game.pitch===pitch);
const forward=game.pz;
press(40);
assert.equal(game.pz,pz);
press(87);
assert.equal(game.pz,forward);
press(83);
assert.equal(game.pz,pz);
press(73);
assert(game.pitch>pitch && game.pz===pz);
press(75);
assert.equal(game.pitch,pitch);
const stock=game.inv[1];
press(70);
assert.equal(game.get(hx,hy,hz),0);
assert.equal(game.inv[1],stock+1);
press(50);
press(88);
assert.equal(game.get(hx,hy,hz),4);
assert.equal(game.inv[4],5);
press(39);
press(87);
assert(game.px>px && game.pz>pz);
assert.equal(game.quality,16);
frame();
assert.equal(game.quality,8);
press(86);
const y=game.py;
press(32);
assert(game.py>y);
press(78);
assert.equal(game.night,1);
press(67);
press(49);
assert.equal(game.inv[5],7);
assert.equal(game.inv[8],12);
press(13);
press(82);
assert.equal(game.get(hx,hy,hz),1);
assert.equal(game.mode,0);
// Removing a supporting block separates canopy and ground. Filling it
// joins them again without a rescan of unrelated columns.
game.put(hx,hy+1,hz,6);
game.put(hx,hy,hz,0);
const index=hz*20+hx;
assert.equal(game.floors[index],hy);
assert.equal(game.heights[index],hy+2);
game.put(hx,hy,hz,5);
assert.equal(game.floors[index],hy+2);
console.log("PASS Minecraft targeting, placement, view updates, flight, crafting and terrain cache");
