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
const env = { Image: class {},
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
    const maze=stage.maps[0];
    player.x=maze.x+(x+.5)*maze.size+2;
    player.y=maze.y+(y+.5)*maze.size;
    move(player,maze);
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

// A movement check must traverse a full junction. Merely checking that the
// sprite changed can also pass when only its mouth has moved.
function move(p, map) {
    p.coord=map.position2coord(p.x,p.y);
    p.update();
}
const maze=stage.maps[0];
env.testGame.setStage(1);
for(let tick=0;tick<60;tick++){
    if(tick===3) player.control.orientation=3;
    move(player,maze);
    assert.equal(player.x,Math.max(233,251-2*(tick+1)), "early turn left the lane");
    assert.equal(player.y,Math.max(391,445-2*Math.max(0,tick-8)), "missed turn or crossed a wall");
}
const dirs=[[1,0],[0,1],[-1,0],[0,-1]];
const stages=env.testGame.getStages();
for(let level=1;level<stages.length-1;level++){
    const s=env.testGame.setStage(level), map=s.maps[0], p=s.items.find(i=>i.type===1);
    for(let y=0;y<map.y_length;y++)for(let x=0;x<map.x_length;x++){
        if(map.data[y][x]!==0)continue;
        const cx=map.x+(x+.5)*map.size, cy=map.y+(y+.5)*map.size;
        for(let dir=0;dir<4;dir++){
            const [dx,dy]=dirs[dir];
            let nx=x+dx,ny=y+dy;
            const tunnel=nx<0||nx>=map.x_length;
            if(tunnel)nx=(nx+map.x_length)%map.x_length;
            const open=map.data[ny]?.[nx]===0;
            p.x=cx;p.y=cy;p.orientation=dir;p.control.orientation=-1;
            move(p,map);
            const ex=!open?cx:tunnel?map.x+(nx+.5)*map.size:cx+dx*p.speed;
            assert.equal(p.x,ex, "horizontal wall or tunnel on level "+level);
            assert.equal(p.y,cy+(open?dy*p.speed:0),"vertical wall on level "+level);
            if(!open||tunnel)continue;
            for(let turn=0;turn<4;turn++){
                p.x=cx+dx*8;p.y=cy+dy*8;p.orientation=dir;p.control.orientation=turn;
                move(p,map);
                const dist=8+(turn===(dir+2)%4?-p.speed:p.speed);
                assert.equal(p.x,cx+dist*dx, "off-center horizontal turn");
                assert.equal(p.y,cy+dist*dy, "off-center vertical turn");
            }
        }
    }
}
console.log("PASS buffered turn, stop, reversals, walls and paired tunnels across",stages.length-2,"mazes");
