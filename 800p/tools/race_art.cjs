// Deterministic 8-bit racing sprite ROMs. The same body, glazing, wheels,
// lamps and number plate are projected for every steering angle.
const fs=require('node:fs'),path=require('node:path');
const storage=path.join(__dirname,'../storage');
let palette,seed;
const random=()=> (seed=seed*16807%2147483647)/2147483647;
function ink(rgb) {
    if(typeof rgb==='number')return rgb;
    const v=parseInt(rgb.replace('#',''),16);
    let i=palette.indexOf(v);
    if(i===-1)i=palette.push(v)-1;
    if(i>255)throw Error('palette overflow');
    return i;
}
function mix(a,b,t) {
    let n=0;
    for(const s of [0,8,16])n+=Math.round(((a>>s)&255)*(1-t)+((b>>s)&255)*t)<<s;
    return n.toString(16).padStart(6,'0');
}
function sheet(w,h) {
    const pixels=Buffer.alloc(w*h);
    function rect(x,y,width,height,c) {
        const l=Math.max(0,Math.round(x)),r=Math.min(w,Math.round(x+width)),v=ink(c);
        if(l>=r)return;
        for(let j=Math.max(0,Math.round(y));j<Math.min(h,Math.round(y+height));j++)pixels.fill(v,j*w+l,j*w+r);
    }
    function oval(x,y,rx,ry,c) {
        for(let j=Math.ceil(y-ry);j<=y+ry;j++) {
            const span=rx*Math.sqrt(Math.max(0,1-((j-y)/ry)**2));
            rect(x-span,j,2*span+1,1,c);
        }
    }
    function poly(points,c) {
        const ys=points.map(p=>p[1]);
        for(let y=Math.ceil(Math.min(...ys));y<Math.max(...ys);y++) {
            const hits=[];
            for(let i=0,j=points.length-1;i<points.length;j=i++) {
                const [x1,y1]=points[j],[x2,y2]=points[i];
                if((y1>y)!==(y2>y))hits.push(x1+(x2-x1)*(y-y1)/(y2-y1));
            }
            hits.sort((a,b)=>a-b);
            for(let k=0;k<hits.length;k+=2)rect(hits[k],y,hits[k+1]-hits[k],1,c);
        }
    }
    return {w,h,pixels,rect,poly,oval};
}
const paints=[
    ['700d34','b71139','eb1d32','ff5136','ff9869'],
    ['132967','244aa8','287cda','4dc8ff','a4f4ff'],
    ['81301a','cb5b1b','ff9f1f','ffdc54','fff5a0'],
    ['174650','1c7874','1cbfa5','55eac6','ccfff5'],
    ['333c5a','596383','a1b0c6','e6ecf5','ffffff']
];
function vehicle(s,slot,yaw,color,wing) {
    const [shade,low,body,hot,lit]=paints[color];
    const {oval,rect,poly}=s;
    const black='0a0b1c',tire='151429',chrome='bdcbe1';
    const k=1-0.075*Math.abs(yaw);
    // Project the four transverse sections at increasing depth. The two
    // rear quarters stay planted while the cabin turns into the bend.
    const X=(x,z=0)=>slot*192+96+(x-96)*k+yaw*(z-11);
    const Y=(x,y)=>y+yaw*(x-96)*0.046;
    const shape=(pts,c)=>poly(pts.map(([x,y,z])=>[X(x,z),Y(x,y)]),c);
    const bar=(x,y,w,h,c,z=0)=>shape([[x,y,z],[x+w,y,z],[x+w,y+h,z],[x,y+h,z]],c);
    oval(slot*192+96,88,87,9,'181528');
    for(const side of [-1,1]) {
        const x=96+side*61;
        bar(x-11,56,22,36,black);bar(x-9,72,18,18,tire);
        for(let i=-7;i<=7;i+=4)bar(x+i,76,1,12,'26273a');
        const m=96+side*72;
        shape([[m-3,29,28],[m+3,29,28],[96+side*57,39,14],[96+side*51,37,14]],black);
        bar(m-6,26,12,6,black,28);bar(m-5,26,10,3,hot,28);
    }
    shape([[19,63],[20,42],[34,34,20],[53,12,39],[66,8,39],[126,8,39],[139,12,39],[158,34,20],[172,42],[173,63]],black);
    shape([[21,61],[22,43],[38,33,19],[55,13,38],[66,10,38],[126,10,38],[137,13,38],[154,33,19],[170,43],[171,61]],body);
    shape([[40,35,20],[56,14,38],[65,12,38],[127,12,38],[136,14,38],[152,35,20]],black);
    shape([[45,33,20],[59,16,37],[68,14,37],[125,14,37],[134,16,37],[147,33,20]],'30466a');
    shape([[51,26,26],[59,16,37],[134,16,37],[139,23,29]],'74a3c3');
    shape([[55,26,26],[62,16,37],[85,16,37],[73,22,29]],'bcdef0');
    bar(66,10,60,2,lit,38);
    for(const x of [62,111])bar(x,24,19,10,'171932',25);
    shape([[22,45],[36,33,20],[156,33,20],[170,45]],hot);
    shape([[39,43],[53,33,20],[139,33,20],[153,43]],black);
    for(let j=0;j<3;j++)bar(48-j*3,34+j*3,96+j*6,1,'61647b',17-j*5);
    shape([[18,48],[23,42],[169,42],[174,48],[172,79],[157,84],[35,84],[20,79]],black);
    shape([[20,48],[24,43],[168,43],[172,48],[170,74],[22,74]],low);
    bar(23,43,146,5,hot);bar(32,43,128,1,lit);
    bar(23,49,146,15,black);bar(22,64,148,3,hot);bar(22,67,148,6,body);
    bar(24,73,144,3,shade);bar(28,77,136,4,tire);
    for(const x of [35,51,141,157]) {
        oval(X(x),Y(x,56),7,6,shade);
        oval(X(x),Y(x,56),6,5,'f72a33');
        oval(X(x),Y(x,56),4,3,'ff974e');
        bar(x-3,54,6,2,'fff2ab');
    }
    for(let i=0;i<4;i++)bar(65,51+i*3,62,1,'3b354e');
    bar(84,49,24,15,black);bar(86,51,20,11,'fff1bb');
    for(let j=0;j<3;j++){
        const digits=wing?[7,2,0]:[0,6,3],x=88+6*j;
        const mask=[63,6,91,79,102,109,125,7,127,111][digits[j]];
        [[0,0,4,1],[3,0,1,4],[3,3,1,4],[0,6,4,1],[0,3,1,4],[0,0,1,4],[0,3,4,1]]
          .forEach(([u,v,w,h],i)=>{if(mask&(1<<i))bar(x+u,53+v,w,h,black);});
    }
    for(let x=64;x<=128;x+=8)bar(x,77,3,6,'464253');
    for(const x of [44,54,138,148]) {
        oval(X(x),Y(x,77),5,4,chrome);oval(X(x),Y(x,77),3,3,black);
    }
    if(wing){
        for(const x of [43,143])bar(x,22,6,21,shade,8);
        bar(14,18,164,8,black,8);bar(16,19,160,4,body,8);bar(20,19,152,1,lit,8);
        bar(14,16,5,12,low,8);bar(173,16,5,12,low,8);
    }
}
function vista(coast) {
    const s=sheet(960,256),{rect,poly,oval}=s;
    const ramp=coast?[0x502068,0xd23565,0xff9147,0xffdc88]:[0x164b9d,0x3788cd,0x83cdf2,0xfff4d8];
    for(let y=0;y<256;y++){
        const p=Math.min(2.99,Math.floor(y/5)*15/220),i=Math.floor(p);
        rect(0,y,960,1,mix(ramp[i],ramp[i+1],p-i));
    }
    if(coast){
        oval(535,160,74,74,'ffdf72');
        for(let y=137;y<210;y+=11)rect(460,y,150,Math.floor((y-117)/20),'ff9848');
    }
    for(let i=0;i<24;i++){
        const x=random()*960,y=30+random()*95,w=12+random()*61;
        const a=coast?'ee6170':'fff9e9',b=coast?'b9466a':'c0e4f6';
        oval(x,y,w,4,a);oval(x-w*.2,y-5,w*.46,10,a);oval(x+w*.17,y-2,w*.36,7,a);
        oval(x,y+2,w+11,3,b);rect(x-w,y+8,w*.8,1,a);
    }
    if(coast){
        rect(0,198,960,58,'663784');
        for(let y=199;y<256;y+=3){
            rect(0,y,960,1,y<226?'b85489':'864893');
            const w=100-random()*73;
            rect(535-w,y,w*2,1,'ffac5d');
            for(let i=0;i<16;i++)rect(random()*960,y,random()*25,1,'f37a86');
        }
        for(const [x,ht] of [[60,128],[165,76],[876,127],[940,92],[782,68]]){
            const top=256-ht,dx=x<480?23:-23;
            const c='1b163b',cx=x+dx;
            poly([[x-9,256],[cx-2,top],[cx+2,top],[x+9,256]],c);
            for(let j=0;j<12;j++){
                const angle=j*Math.PI/6;
                for(let i=0;i<18;i++){
                    const t=i/18,px=cx+Math.cos(angle)*t*ht*.53,py=top+Math.sin(angle)*t*ht*.34+t*t*ht*.24;
                    oval(px,py,Math.max(1,4-t*3),2,c);
                    if(i%2===0)poly([[px-3,py],[px+3,py],[px-4,py+11*(1-t)+3]],c);
                }
            }
        }
    }else{
        for(let layer=0;layer<3;layer++){
            const base=157+layer*43;
            for(let x=-130;x<1100;x+=91){
                const y=base-random()*(layer===0?90:47),l=x-100-random()*60,r=x+80+random()*90;
                const bright=['89aacb','50759b','2e567b'][layer],dark=['57759e','354f78','213f61'][layer];
                poly([[l,256],[x,y],[r,256]],bright);
                poly([[x,y],[r,256],[x+15,256],[x+7,y+47],[x+23,y+57]],dark);
                if(!layer)poly([[x,y],[x+(r-x)*.28,y+(256-y)*.28],[x+16,y+19],[x+12,y+33],[x-2,y+14],[x-32,y+36],[x-22,y+22],[x-(x-l)*.26,y+(256-y)*.26]],'f7faff');
            }
        }
        for(let x=0;x<960;x+=4){
            const h=10+random()*20+24*(1+Math.sin(x*.026))*.5;
            poly([[x-9,256],[x,256-h],[x+9,256]],x%8?'153747':'114956');
        }
    }
    return s;
}
function roadside(coast){
    const s=sheet(80,120),{rect,poly,oval}=s;
    if(coast){
        poly([[31,120],[36,73],[40,26],[44,26],[44,80],[46,120]],'612943');
        for(let y=40;y<120;y+=7)rect(37,y,7,2,'d57449');
        for(let i=-2;i<=2;i++)for(const side of [-1,1]){
            const dx=side*(34-3*Math.abs(i)),dy=i*10;
            poly([[42,31],[42+dx*.55,16+dy*.8],[42+dx,32+dy],[42+dx*.54,24+dy*.8]],i%2?'15514a':'0c333b');
            poly([[42,31],[42+dx*.55,16+dy*.8],[42+dx,32+dy]],'31a068');
        }
    }else{
        rect(33,90,13,30,'332939');
        for(let j=0;j<4;j++){
            const y=4+j*19,w=19+j*6;
            poly([[40,y],[40+w,y+43],[40-w,y+43]],'103739');
            poly([[40,y],[38,y+35],[40-w,y+43]],'21835b');
            poly([[40,y],[34,y+21],[40-w,y+43]],'59ab5b');
        }
    }
    return s;
}
// Each strip is a full road cross-section. Scaling one scanline draws
// the surface, kerbs, paint and tire tracks in one native sprite call.
function track(coast) {
    const s=sheet(512,8), {rect}=s;
    for(let i=0;i<8;i++){
        const base=coast?'625273':'49506a';
        rect(0,i,512,1,i&2?base:coast?'695a79':'4c546e');
        for(const x of [66,151,216,296,361,446])rect(x-10,i,20,1,coast?'604f6e':'464d66');
        for(const x of [0,488])rect(x,i,24,1,i&2?'fff4cf':'ef3949');
        for(const x of [24,482])rect(x,i,6,1,'292a4c');
        for(const x of [30,478])rect(x,i,4,1,'ffda6a');
        if(i<4)for(const x of [181,327])rect(x,i,5,1,'fff6df');
        for(let j=0;j<28;j++)rect(37+random()*437,i,2,1,base);
    }
    return s;
}
function pack(name,coast) {
    palette=[0,0xffffff,0xff0000,0xff00,0xff,0xffff00,0xffff,0xff00ff];seed=163;
    const src=fs.readFileSync(path.join(storage,name+'.HTML'),'utf8');
    for(const [color] of src.matchAll(/#[a-fA-F0-9]{6}/g))ink(color);
    const player=sheet(960,100),rivals=sheet(768,100);
    [-1,-.5,0,.5,1].forEach((turn,i)=>vehicle(player,i,turn,0,!coast));
    for(let i=0;i<4;i++)vehicle(rivals,i,0,i+1,i%2===0);
    const sheets=[player,rivals,vista(coast),roadside(coast),track(coast)];
    const hdr=Buffer.alloc(12+sheets.length*8),rgb=Buffer.alloc(768);
    hdr.write('ARTX');hdr.writeUInt16LE(1,4);hdr.writeUInt16LE(sheets.length,6);
    palette.forEach((c,i)=>rgb.writeUIntBE(c,i*3,3));
    let offset=768;
    sheets.forEach(({w,h,pixels},i)=>{
        hdr.writeUInt16LE(w,8+8*i);hdr.writeUInt16LE(h,10+8*i);hdr.writeUInt32LE(offset,12+8*i);
        offset+=pixels.length;
    });
    hdr.writeUInt32LE(offset,hdr.length-4);
    fs.writeFileSync(path.join(storage,name+'.ARTX'),Buffer.concat([hdr,rgb,...sheets.map(s=>s.pixels)]));
    console.log(name,palette.length,'colors');
}
pack('OUTRUN63',true);
pack('RIDGERAC',false);
