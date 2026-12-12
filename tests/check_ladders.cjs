// Exercise game input and collision against the actual girder and ladder coordinates.
const fs = require("node:fs");
const vm = require("node:vm");
const assert = require("node:assert/strict");
const file = process.argv[2] || __dirname + "/../storage/CBDNKF.HTML";
const noop = () => {};
const ctx = new Proxy({}, {get: () => noop});
const events = {};
const env = vm.createContext({
    document: {getElementById: () => ({getContext: () => ctx})},
    Image: class {}, sound: noop, joy: () => 0,
    tbSessionListen: (type,fn) => (events[type] ??= []).push(fn),
    tbSessionProperty: noop, tbSessionProgram: noop, tbSessionMenus: noop,
    tbSessionFrame: noop, tbSessionTransform: noop, tbSessionUnlisten: noop
});
vm.runInContext(fs.readFileSync(file,"utf8").match(/<script>([\s\S]*?)<\/script>/)[1],env);
const game = vm.runInContext("game",env), m = game.mario;
function key(code,down){
    for(const fn of events[down?"keydown":"keyup"])fn({keyCode:code});
}
function step(n=1){
    for(let i=0;i<n;i++)game.updateMario(16);
}
for(const l of game.ladders){
    for(const offset of [-20,1,24]){
        game.resetGame();
        m.x=l.x+offset;
        m.y=l.bottom-m.height;
        step(3);
        key(38,true);
        step(l.bottom-l.top+8);
        key(38,false);
        assert.ok(Math.abs(m.y+m.height-l.top)<=5,
            'missed ladder '+l.x+','+l.bottom+' from offset '+offset+' (feet '+(m.y+m.height)+')');
        key(40,true);
        step(l.bottom-l.top+8);
        key(40,false);
        assert.ok(Math.abs(m.y+m.height-l.bottom)<=5, 'cannot descend '+l.x+','+l.bottom+' from '+offset+' (feet '+(m.y+m.height)+')');
    }
}
console.log("PASS climbing and descending all ladders from both edges and the middle");
// Approach the first ladder after landing and while still airborne. The
// actual game listeners receive overlapping movement and jump key presses.
for(const held of [false,true]){
    for(const start of [930,990,1030,1080,1100]){
        game.resetGame();
        m.x=start;m.y=596;
        key(39,true);key(32,true);
        step();
        if(!held) key(32,false);
        for(let i=0;i<210 && m.x<1126;i++)step();
        assert.ok(m.x>=1126);
        key(39,false);key(38,true);
        step(90);
        assert.ok(Math.abs(m.y-523)<1 && !m.isJumping,'missed upper deck after jump');
        key(38,false);key(32,false);
        step();
    }
}
console.log("PASS climbing after a jump with Space tapped or held, without a hammer");
