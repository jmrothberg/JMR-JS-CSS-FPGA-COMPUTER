// Exercise the actual game callbacks with a counting CopyBits backend.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const path = require("node:path");
const filename = process.argv[2] || path.join(__dirname, "../storage/CBPACFAST.HTML");
const noop = () => {};
const context = new Proxy({}, {get: () => noop, set: () => true});
const canvas = {getContext: () => context};
const frames = [];
const env = {
    document: {getElementById: () => canvas},
    tbSessionFrame: fn => frames.push(fn), tbSessionProgram: noop,
    tbSessionListen: noop, tbSessionProperty: noop, tbSessionMenus: noop,
    tbRect: noop, tbPlace: noop, tbScreen: noop, tbSurface: noop, stgWrite: noop,
    tbGameScaleY:78917/65536, tbCopyBits: () => 1, tbGameCopy: () => 1, toolbox: () => 1, joy: () => 0, sound: noop,
};
vm.createContext(env);
for (const [,src] of fs.readFileSync(filename,"utf8").matchAll(/<script>([\s\S]*?)<\/script>/gi)) {
    vm.runInContext(src.replace("game.init();", "globalThis.testGame=game; _titleGone=1; game.init();"),env);
}
let captures=0;
const capture=env.noteChange;
env.noteChange=(...args)=>{captures++;return capture(...args);};
const stage=env.testGame.setStage(1);
stage.status=2;
const frame=()=>frames.splice(0,frames.length).forEach(fn=>fn());
frame();
const beans=stage.maps[1], player=stage.items.find(item=>item.type===1);
const cells=[];
beans.data.forEach((row,y)=>row.forEach((v,x)=>{if(v===0)cells.push([x,y]);}));
assert.equal(beans.remaining,cells.length);
for (const [x,y] of cells) {
    player.coord={x,y,offset:1};
    player.update();
    captures=0;
    frame();
    assert.equal(captures,1,"each pellet updates one cached cell");
    captures=0;
    frame();
    assert.equal(captures,0,"consumed pellets must never be recopied on idle frames");
    assert.equal(beans.data[y][x],3);
}
assert.equal(beans.remaining,0);
console.log("PASS",cells.length,"pellets; exactly one background update per eat, zero on every following idle frame");
