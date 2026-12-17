// Run the shipped JS with a deterministic clock and keyboard. Rendering is
// checked separately on the card programs by check_game_launches.py.
const fs = require('node:fs');
const vm = require('node:vm');
const assert = require('node:assert/strict');

function exercise(name, play) {
    const noop = () => {};
    const events = {}, frames = [], timers = new Map(), audio = [], memory = {};
    let time = 0, seed = 129, id = 0;
    const math = Object.create(Math);
    math.random = () => (seed = seed * 16807 % 2147483647) / 2147483647;
    function listen(type, fn) { (events[type] ??= []).push(fn); }
    function key(code, down) {
        const label = {13:'Enter',32:' ',37:'ArrowLeft',38:'ArrowUp',39:'ArrowRight',40:'ArrowDown'};
        const k = label[code] || String.fromCharCode(code).toLowerCase();
        for (const fn of (events[down ? 'keydown' : 'keyup'] || []).slice()) {
            fn({key:k, keyCode:code, which:code, preventDefault:noop, stopPropagation:noop,
                code:code===32 ? 'Space' : k.length===1 ? 'Key'+k.toUpperCase() : k});
        }
    }
    const ctx = new Proxy({
        measureText: s => ({width:String(s).length*8}),
        getImageData: () => ({data:[]}),
        createLinearGradient: () => ({addColorStop:noop})
    }, {get(o,k) {
        return o[k] ?? ((...args) => {
            for (const a of args) if (typeof a === 'number') assert(Number.isFinite(a), name+' '+k);
        });
    }});
    const elements = {};
    const element = tag => elements[tag] ??= {
        style:{}, width:800, height:600, getContext:()=>ctx, addEventListener:listen,
        getBoundingClientRect:()=>({left:0,top:0,width:800,height:600})
    };
    const env = {
        Math:math, console:{log:noop}, performance:{now:()=>time},
        document:{querySelector:element, getElementById:element, createElement:element, addEventListener:listen},
        Image:class {width=512; height=512; complete=true; set src(v){this.onload?.();}},
        addEventListener:listen, localStorage:{getItem:k=>memory[k]??null, setItem:(k,v)=>memory[k]=v},
        tbSessionListen:listen, tbSessionUnlisten:(k,f)=>events[k]=events[k].filter(x=>x!==f),
        tbSessionFrame:f=>frames.push(f), requestAnimationFrame:f=>frames.push(f),
        setTimeout(f,d){timers.set(++id,{f,t:time+d}); return id;},
        clearTimeout:i=>timers.delete(i),
        joy:()=>0, sound:(...args)=>audio.push(args), toolbox:()=>1, tbCopyBits:()=>1,
        strByte:(s,i)=>i>=0 && i<s.length ? s.charCodeAt(i) : -1, stgWrite:noop, stgRead:()=>0
    };
    env.window = env;
    const file = fs.readFileSync(__dirname+'/../storage/'+name+'.HTML','utf8');
    let src = Array.from(file.matchAll(/<script(?: data-ku5p-canvas)?>([\s\S]*?)<\/script>/g),m=>m[1]).join('\n');
    for (const match of src.matchAll(/\b(tb\w+)\(/g)) env[match[1]] ??= noop;
    // These programs keep their state inside a closure. Only instrument
    // this in-memory test copy, at the point where it registers its loop.
    if (['BOMBFAST','GAUNT','CBCENTIPED','MISSILE','2DFANTA2'].includes(name)) {
        const i = src.lastIndexOf('tbSessionFrame(');
        assert(i > 0, name);
        src = src.slice(0,i)+'globalThis.observe = e => eval(e);'+src.slice(i);
    }
    vm.runInNewContext(src,env,{filename:name,timeout:3000});
    const read = e => env.observe ? env.observe(e) : vm.runInContext(e,env,{timeout:2000});
    function frame(n=1) {
        for (let i=0; i<n; i++) {
            time += 1000/60;
            for (const [k,t] of [...timers]) if (time>=t.t && timers.delete(k)) t.f();
            assert.equal(frames.length,1,name+' frame callback');
            frames.shift()(time);
        }
    }
    function hold(code,n=1){key(code,true); frame(n); key(code,false); frame();}
    frame();
    play({read,frame,hold,key,audio,memory,check:e=>assert(read(e),name+' '+e)});
    assert.equal(frames.length,1,name+' stopped');
    console.log('PASS',name);
}

exercise('2DFANTA2',({hold,frame,check})=>{
    hold(13); check('state.selected && state.legal.length===2');
    frame(10); hold(38); hold(32); frame(100);
    check('state.board[6][4]===0 && state.board[5][4]===1 && !state.animating');
});
exercise('ASTEROI9',({hold,check,read})=>{
    hold(13); hold(32); hold(38,10);
    check('state.bullets.length && state.player.y < 311');
    const pos = read('var testPoint={x:W,y:BOT}; wrap(testPoint); testPoint');
    assert.equal(pos.x,0); assert.equal(pos.y,22);
});
exercise('ASTEROID',({hold,check})=>{
    hold(13); check('mode===PLAY && ship.hyper===0 && ship.x===W/2 && ship.y===H/2');
    hold(32); check('shots.length===1');
    hold(72); check('ship.hyper>0');
});
exercise('AURORA',({read,hold,frame,check})=>{
    read('pw=120; px=714'); hold(39,3); check('px+pw<=800');
    read('lives=1; spawn(); spawn(); gems[1].y=GEMKILL+1');
    frame(); check('lives===3 && score===0 && gems.length===0 && pw===72');
    frame(300); check('lives>0 && lives<=3');
});
exercise('BOMBFAST',({hold,frame,check})=>{
    hold(13); hold(32); check('state.bombs.length===1 && !state.bombs[0].done');
    frame(152); check('state.bombs[0].done && state.explosions.length>0 && state.lives===2');
    hold(82); check('state.lives===3 && state.player.alive');
});
exercise('BOXES',({frame,check})=>{frame(6); check('n===7 && _boxesOnce');});
exercise('BOXES2',({frame,hold,read,check})=>{
    frame(330); check('by.every(y=>y>=TOP && y+CH<=BOT) && bx.every(x=>x>=0 && x+CW<=W)');
    const x=read('bx[0]'); hold(32); frame(12); assert.equal(read('bx[0]'),x);
});
exercise('CBCENTIPED',({read,check})=>{
    const n=read('state.chains[0].segs.length');
    read('damageChain(0,4)');
    check('state.chains.length===2 && state.score===10');
    assert.equal(read('state.chains[0].segs.length+state.chains[1].segs.length'),n-1);
});
exercise('CBFLDF',({hold,frame,check})=>{
    hold(13); hold(32); frame(40);
    check('state.running && state.wave===1 && state.enemies.length>0 && state.towers.length===1');
});
for (const name of ['CBMKBA','CBMKCA']) exercise(name,({hold,frame,check,read})=>{
    hold(13);
    if(name==='CBMKCA') {
        read('tick=2;cpuReact=0;iceShot.live=1;iceShot.x=p2.x-70;iceShot.vx=5');
        check('cpuKeys(p1).down'); read('iceShot.live=0');
    }
    frame(125); hold(68,140);
    const hp=read('p2.hp'); hold(70,26); assert(read('p2.hp')<hp,name+' attack missed');
});
exercise('CBMRDOF',({hold,frame,check,read,memory})=>{
    hold(13); hold(39,30); hold(38,94);
    check('pcx===16 && pcy===14 && score===900 && cherriesLeft===48');
    assert.equal(memory.MRDO_HI,undefined);
    read('lives=1;blink=0;killPlayer()'); frame(81);
    check('mode===OVER'); assert.equal(memory.MRDO_HI,'900');
    hold(13); check('mode===PLAY && score===0 && hi===900');
    for(let level=1; level<=10; level++){
        assert.equal(read('scene'),level);
        check('inb2(pcx,pcy) && appleOverlap(pcx,pcy,-1)===-1');
        check('apples.every(a=>a.dead || inb2(a.cx,a.cy))');
        check('cherriesLeft>0 && dirt.flat().filter(t=>t===2).length===cherriesLeft');
        read('nextScene()');
    }
    // Opening just one half of the floor cannot drop a two-cell apple.
    read('setApple(0,6,2); setCell(6,4,0); setCell(7,4,1)');
    check('!canFall(apples[0],0)');
    read('setCell(7,4,0)'); check('canFall(apples[0],0)');
});
// Check independent input lifetimes, including a handoff without a stop
// or doubled movement when W and Up are held together.
function walkKeys({key, frame, read}) {
    const x = () => read('state.player.x');
    const start = x();
    key(38,true); frame();
    const step = x()-start;
    assert(step>0);
    for (const [code,down,steps] of [[87,true,2],[38,false,3],[40,true,3],
            [87,false,2],[83,true,1],[40,false,0],[83,false,0]]) {
        key(code,down); frame();
        assert(Math.abs(x()-start-step*steps)<1e-6, 'movement after key '+code);
    }
}

function reachable(map, actors) {
    const seen=new Set(['1,1']);
    for (const cell of seen) {
        const [x,y]=cell.split(',').map(Number);
        for (const [a,b] of [[x-1,y],[x+1,y],[x,y-1],[x,y+1]]) {
            if (map[b][a]===0) seen.add(a+','+b);
        }
    }
    for (const {x,y} of actors) assert(seen.has(Math.floor(x)+','+Math.floor(y)), 'unreachable '+x+','+y);
}

for (const name of ['DOOM','DOOM3DFI']) exercise(name,controls=>{
    const {hold,read,check,frame}=controls;
    const classic = name==='DOOM';
    hold(classic?13:32);
    reachable(read(classic?'map':'MAP'),read(classic?'enemies.concat(pickups)':'state.monsters.concat(state.pickups)'));
    walkKeys(controls);
    const ammo=classic?'state.ammo':'state.player.ammo';
    const before=read(ammo);
    hold(32); assert.equal(read(ammo),before-1);
    check(classic?'enemies[0].hp===2 && enemies[0].flash>0':'!state.monsters[0].alive');
    hold(38,12); check('state.player.x>1.5');
    hold(39,9); frame(2);
    check('depth.length===100 && depth.every(d=>d>0 && isFinite(d))');
    check((classic?'isWall':'cellAt')+'(state.player.x,state.player.y)===0');

    // Shut a passage with an enemy directly ahead. Both the view ray
    // and the damage check should stop at the same wall.
    read(classic?'startGame(); map[1][3]=1':'reset(); skip(); MAP[1][3]=1');
    hold(32);
    check(classic?'enemies[0].hp===3 && !los(1.5,1.5,7.5,1.5)':
                  'state.monsters[0].alive && !inLos(6.5,1.5)');
    read(classic?'map[1][3]=0':'MAP[1][3]=0');

    // Give the attack time to start, then escape with Down before impact.
    read(classic?'startGame(); state.player.x=3.5; enemies[0].x=4.8; enemies[0].cooldown=0':
                 'reset(); skip(); state.player.x=3.5; state.monsters[0].x=4.8');
    frame(2);
    check(classic?'enemies[0].attackTimer>0':'state.monsters[0].atk>0');
    hold(40,26);
    check(classic?'state.player.health===100':'state.player.hp===100');
    // The same attack must still connect if you stay in reach.
    read(classic?'enemies[0].x=state.player.x+1; enemies[0].cooldown=0':
                 'state.monsters[0].x=state.player.x+1; state.monsters[0].cool=0');
    frame(26);
    check(classic?'state.player.health===93':'state.player.hp===92');
    if (classic) {
        read('startGame(); state.player.x=12.5; state.player.y=12.5; updatePickups(0)');
        check('state.key && !state.bossDead');
        read('state.player.x=13.5;state.player.y=13.5;updateExit()');
        check('!state.won');
        read('state.player.angle=-Math.PI/2');
        hold(32,110);
        check('state.bossDead && state.won && state.mode==="won"');
    } else {
        read('reset(); skip(); state.player.x=3.5; state.player.y=3.5; tickPickups()');
        check('!state.pickups[0].got');
        read('state.player.hp=68; tickPickups()');
        check('state.pickups[0].got && state.player.hp===93');
        read('state.monsters.forEach(m=>m.alive=m.boss); tickMonsters()');
        check('state.phase==="boss"');
        read('skip(); state.player.x=19.5; state.player.y=21.5');
        hold(32,80);
        check('state.over && state.phase==="win" && state.score===500');
    }
    // A pillar occludes the center of the monster but leaves both sides.
    read('var runs=[];ctx.drawImage=(...a)=>runs.push(a);depth.fill(5);depth.fill(1,48,52);'+
         'drawSprite({left:300,width:200,z:2},null,192,2,0.03)');
    check('runs.length===2 && runs[0][5]+runs[0][7]===384 && runs[1][5]===416');
    check('runs.every(a=>a[1]>=384 && a[1]+a[3]<=576 && a[2]+a[4]<=192)');
});
exercise('GAUNT',({hold,read,check})=>{
    hold(13); hold(32); hold(39,6); check('P.x>80');
    // A free leading corner must not allow the trailing edge through a wall.
    read('P.x=467; P.y=347; stepPlayer(4,0)');
    check('fitsHero(P.x,P.y)');
    for (const [dx,dy] of [[4,0],[-4,0],[0,4],[0,-4],[3,-3]]) {
        read('for(var j=0;j<1200;j++){P.x=40+(j*17)%810; P.y=36+j%810;'+
            'if(fitsHero(P.x,P.y)){stepPlayer('+dx+','+dy+');'+
            'if(!fitsHero(P.x,P.y))throw Error("corner "+P.x+","+P.y)}}');
    }
});
exercise('INVF',({hold,frame,read,check})=>{
    hold(32); check('game.active && grids.length>0');
    read('grids.length=0'); frame(3); check('waveCountdown===3');
    frame(122); check('level===2 && grids.length>0 && waveCountdown===0');
});
exercise('JOYDEMO',({hold,key,frame,check})=>{
    hold(39,220); hold(38,170); key(32,true); frame();
    check('x===W-48 && y===22 && fire'); key(32,false); frame(); check('!fire');
});
exercise('MISSILE',({hold,frame,check})=>{
    hold(39,8); hold(32);
    check('state.crosshair.x>400 && state.counterMissiles.length===1');
    frame(170); check('state.waveMissilesTotal>0 && state.cities.length===6');
});
function checkRoad(read) {
    // At either shoulder the nearest bands used to exceed the 10-bit
    // raster width, or scale the whole texture into a clipped band.
    for (const lane of [-1.1,0,1.1]) {
        for (const bend of [-232,0,232]) {
            const bands=read(`(function(){
                var saved=ctx.drawImage, rows=[];
                ctx.drawImage=function(img,...a){if(img===roadArt)rows.push(a);};
                road(1203,${lane},${bend});
                ctx.drawImage=saved;
                return rows;
            })()`);
            let top=278;
            for (const [u,v,w,h,x,y,dw,dh] of bands) {
                assert(u>=0 && w>0 && u+w<=512 && v>=0 && v<8 && h===1);
                assert(x>=0 && dw>0 && x+dw<=800 && y===top && dh>0);
                top+=dh;
            }
            assert.equal(top,600);
        }
    }
}
exercise('OUTRUN63',({hold,check,read})=>{
    checkRoad(read);
    hold(38,18); check('state.mode==="race" && state.speed>0 && state.dist>0');
    hold(65,5); check('state.turn<0 && state.playerX<0');
    hold(39,10); check('state.turn>0 && state.playerX>0');
    const pos=read('state.dist');
    read('state.playerX=1;state.speed=0;updateRace(1)');
    check('state.speed===0'); assert.equal(read('state.dist'),pos);
    read('state.cars=[{lane:0,d:260,v:300,hit:0}];state.speed=330;state.playerX=0;updateRace(3)');
    check('state.cars[0].hit===1 && state.speed<150 && state.flash>0');
    read('state.dist=state.finishAt-1;updateRace(1)');
    check('state.mode==="finish"');
});
exercise('PRINCEB',({hold,frame,check,read})=>{
    hold(13); frame(45); check('MODE===1 && GROUND===1');
    const x=read('X'); hold(39,12); assert.notEqual(read('X'),x);
    hold(72); check('HELPON===1'); hold(72); check('HELPON===0');
});
exercise('QUAKE',controls=>{
    const {hold,check,read,frame}=controls;
    hold(13); walkKeys(controls); hold(87,6); check('state.player.x>3.5'); hold(32); check('state.ammo===39');
    // Face across the angle wrap. A wall between the two must stop damage.
    read('state.player.x=3.5;state.player.y=2.5;state.player.angle=2*Math.PI;'+
         'state.enemies=[{x:6.5,y:2.5,cool:0,anim:0}];state.map[2][5]=1; update(1)');
    check('state.health===100');
    read('state.map[2][5]=0;update(1)'); check('state.health===94');
    hold(82);
    // Walk from spawn through the narrow opening toward the first guard.
    hold(37,11); hold(87,80); hold(68,40); hold(87,54); hold(68,67);
    check('state.enemies[0].width>=100 && state.enemies[0].width<120');
    hold(87,34); check('state.enemies[0].width>=220 && state.enemies[0].width<230');
    hold(32); check('state.enemies[0].frame===2 && state.enemies[0].hp===2');
    frame(14); check('state.enemies[0].anim===0');

    // A single blit for an unobstructed sprite. Separate source rectangles
    // on either side of a pillar. Neither run may sample the adjacent pose.
    read('var runs=[];ctx.drawImage=(...a)=>runs.push(a);'+
         'var actor={left:300,width:200,z:2};depth.fill(5);'+
         'drawSprite(actor,atlas2,192,1,0.02)');
    check('runs.length===1 && runs[0][1]===192 && runs[0][3]===192 && runs[0][7]===200');
    read('runs.length=0;depth.fill(1,48,52);drawSprite(actor,atlas2,192,1,0.02)');
    check('runs.length===2 && runs[0][5]+runs[0][7]===384 && runs[1][5]===416');
    check('runs.every(r=>r[1]>=192 && r[1]+r[3]<=384 && r[6]>=22 && r[6]+r[8]<=600)');
    read('runs.length=0;depth.fill(1);drawSprite(actor,atlas1,192,2,0.055)');
    check('runs.length===0');
    read('depth.fill(5);drawSprite({left:-80,width:960,z:0.69},atlas1,192,2,0.055)');
    check('runs.length===1 && runs[0][5]===0 && runs[0][6]===22 && runs[0][7]===800 && runs[0][8]===578');
});
exercise('RIDGERAC',({hold,check,read})=>{
    checkRoad(read);
    hold(13); check('state.phase==="countdown"'); hold(38,260);
    check('state.phase==="race" && state.player.speed>0 && state.lap===1');
    read('state.rivals=[];state.nextCheckpoint=2;state.player.pos=TRACKLEN-45;state.player.speed=120;updateRace()');
    check('state.lap===2 && state.nextCheckpoint===0');
    read('state.nextCheckpoint=3;state.player.pos=TRACKLEN-80;state.player.speed=0;updateRace()');
    check('state.lap===2');
    read('state.player.speed=120;updateRace()');
    check('state.lap===3');
    read('state.nextCheckpoint=3;state.player.pos=TRACKLEN-40;updateRace()');
    check('state.phase==="finished"');
});
exercise('SNDDEMO',({hold,frame,read,audio})=>{
    for(let i=1;i<=14;i++){
        frame(12);
        const before=audio.length;
        hold(39); assert.equal(read('cur'),i%14);
        // The last two buttons test retriggering and silence.
        const voices = i===13 ? 0 : i===12 ? 2 : read('recs[cur].length')/5;
        assert.equal(audio.length-before,voices);
    }
});
exercise('SUPERMAR',({hold,frame,check})=>{
    hold(13); hold(32); check('!state.player.grounded && state.player.vy>0');
    frame(115); check('state.player.grounded && state.player.y===0');
});
exercise('TANK',({hold,check})=>{
    hold(13); hold(39,12); hold(38,11);
    check('px>220 && pz>200'); hold(32,5); check('pNext>0');
});
