
function _ku_canvas(c) {
    if(c._kuState===undefined){
        c._kuState={m:[1,0,0,1,0,0],stack:null,path:null,last:null,sub:null,opacity:1,composite:"source-over"};
    }
    return c._kuState;
}
function _ku_composite(c,value){
    var mode=value==="source-over"?0:value==="lighter"?1:value==="destination-out"?2:-1;
    if(mode>=0){
        if(toolbox(20,9,mode,0)!==1)runtimeFault(5);
        _ku_canvas(c).composite=value;
    }
    return value;
}
function _ku_alpha(c,value){
    if(value>=0 && value<=1)_ku_canvas(c).opacity=Number(value);
    return value;
}
function _ku_coord(c,x,y) {
    var m=_ku_canvas(c).m,view=_ku_view();
    return [(m[0]*x+m[2]*y+m[4])*view[0]+view[2],(m[1]*x+m[3]*y+m[5])*view[1]+view[3]];
}
function _ku_hex(s,i){var b=strByte(s,i);return b>=48&&b<=57?b-48:(b|32)-87;}
function _ku_rgbByte(v){return Math.max(0,Math.min(255,Math.round(v)));}
function _ku_hslChannel(h, s, l, offset){
    var k=(offset+h/30)%12;
    return _ku_rgbByte(255*(l-s*Math.min(l,1-l)*Math.max(-1,Math.min(k-3,Math.min(9-k,1)))));
}
function _ku_hsl(h,s,l,a){
    h=((h%360)+360)%360;
    s=Math.max(0,Math.min(1,s/100));
    l=Math.max(0,Math.min(1,l/100));
    return {rgba:_ku_rgbByte(a*255)*16777216+_ku_hslChannel(h,s,l,0)*65536+
        _ku_hslChannel(h,s,l,8)*256+_ku_hslChannel(h,s,l,4)};
}
// Strings kept in palettes and gradient stops reach the painter at runtime.
function _ku_hslString(s){
    var parts=s.slice(s.indexOf("(")+1,-1).split(",");
    if(parts.length!==3 && parts.length!==4)return 4278190080;
    var alpha=parts.length===4?parseFloat(parts[3]):1;
    if(parts.length===4 && parts[3].indexOf("%")>=0)alpha/=100;
    return _ku_hsl(parseFloat(parts[0]),parseFloat(parts[1]),parseFloat(parts[2]),alpha).rgba;
}
function _ku_solidColor(style){
    return style && typeof style==="object" && style.rgba!==undefined ? style.rgba : _ku_rgba(style);
}
function _ku_rgba(value){
    if(typeof value==="number")return (toolbox(22,value&255,0,0)&16777215)+4278190080;
    if(typeof value!=="string")return 4278190080;
    if(strByte(value,0)===35){
        var n=value.length,r,g,b,a=255;
        if(n===4||n===5){r=17*_ku_hex(value,1);g=17*_ku_hex(value,2);b=17*_ku_hex(value,3);if(n===5)a=17*_ku_hex(value,4);}
        else if(n===7||n===9){r=16*_ku_hex(value,1)+_ku_hex(value,2);g=16*_ku_hex(value,3)+_ku_hex(value,4);b=16*_ku_hex(value,5)+_ku_hex(value,6);if(n===9)a=16*_ku_hex(value,7)+_ku_hex(value,8);}
        else return 4278190080;
        return a*16777216+r*65536+g*256+b;
    }
    if(value==="transparent")return 0;
    if(value.slice(0,3)==="rgb"){
        var start=value.indexOf("("),parts=value.slice(start+1,-1).split(",");
        if(parts.length>=3){
            var alpha=parts.length>3?Math.max(0,Math.min(1,Number(parts[3]))):1;
            return Math.round(alpha*255)*16777216+_ku_channel(parts[0])*65536+_ku_channel(parts[1])*256+_ku_channel(parts[2]);
        }
    }
    return _ku_namedColor(value);
}
function _ku_channel(v){return Math.max(0,Math.min(255,Math.round(parseFloat(v)*(v.indexOf("%")<0?1:2.55))));}
function _ku_gradient(c,x0,y0,x1,y1){
    var a=_ku_coord(c,x0,y0),b=_ku_coord(c,x1,y1),dx=b[0]-a[0],dy=b[1]-a[1],den=dx*dx+dy*dy;
    var g={gradient:1,x:a[0],y:a[1],dx:den?dx/den:0,dy:den?dy/den:0,valid:den>0,stops:null,rev:0};
    g.addColorStop=function(pos,color){
        if(!(pos>=0&&pos<=1)){runtimeFault(4);return;}
        var stop={t:Number(pos),rgba:_ku_rgba(color),next:null},before=null,cur=g.stops;
        while(cur && cur.t<=pos){before=cur;cur=cur.next;}
        stop.next=cur;if(before)before.next=stop;else g.stops=stop;g.rev++;
    };
    return g;
}
// Map device pixels back to the coordinate system of the two circles.
function _ku_radial(c,x0,y0,r0,x1,y1,r1){
    if(r0<0 || r1<0){runtimeFault(4);return;}
    var g=_ku_gradient(c,x0,y0,x1,y1),m=_ku_canvas(c).m,view=_ku_view();
    var det=m[0]*m[3]-m[1]*m[2];
    g.radial=true;g.valid=det!==0 && (r0!==r1 || x0!==x1 || y0!==y1);
    g.dx=0;g.dy=0;
    g.ux=m[3]/(det*view[0]);g.uy=-m[2]/(det*view[1]);
    g.vx=-m[1]/(det*view[0]);g.vy=m[0]/(det*view[1]);
    g.cx=x1-x0;g.cy=y1-y0;g.radius=r0;g.dr=r1-r0;
    g.a=g.cx*g.cx+g.cy*g.cy-g.dr*g.dr;
    return g;
}
function _ku_radialSpan(g,y,x,end){
    var px=x+0.5-g.x,py=y+0.5-g.y;
    var u=px*g.ux+py*g.uy,v=px*g.vx+py*g.vy;
    // Most game glows share a center. Advance the squared radius by
    // differences and send each constant-color run as one clipped span.
    if(g.cx===0 && g.cy===0){
        var r2=u*u+v*v,step=g.ux*g.ux+g.vx*g.vx;
        var delta=2*(u*g.ux+v*g.vx)+step,lo=x,last=-1;
        while(x<end){
            var t0=(Math.sqrt(Math.max(0,r2))-g.radius)/g.dr;
            var ink=Math.floor(Math.round(Math.max(0,Math.min(1,t0))*16711680)/65536);
            if(ink!==last){
                if(last>=0)toolbox(27,y*65536+lo,x-lo,last*65536);
                last=ink;lo=x;
            }
            r2+=delta;delta+=2*step;x++;
        }
        if(last>=0)toolbox(27,y*65536+lo,x-lo,last*65536);
        return;
    }
    while(x<end){
        var b=u*g.cx+v*g.cy+g.radius*g.dr,c=u*u+v*v-g.radius*g.radius;
        var disc=b*b-g.a*c,t,other;
        if(disc>=0){
            if(g.a===0)t=b===0?-1:c/(2*b);
            else {
                var root=Math.sqrt(disc);
                t=(b+root)/g.a;other=(b-root)/g.a;
                if(g.radius+t*g.dr<0 || (other>t && g.radius+other*g.dr>=0))t=other;
            }
            if((g.a!==0 || b!==0) && g.radius+t*g.dr>=0)
                toolbox(27,y*65536+x,1,Math.round(Math.max(0,Math.min(1,t))*16711680));
        }
        u+=g.ux;v+=g.vx;x++;
    }
}
function _ku_lerpByte(a,b,t,shift){
    var lo=(a>>>shift)&255,hi=(b>>>shift)&255;
    return Math.round(lo+(hi-lo)*t);
}
function _ku_sameRamp(s,g){
    if(!s.ramp || s.ramp.rev!==s.revision || g.rev!==s.revision)return false;
    if(s.ramp===g)return true;
    var a=s.ramp.stops,b=g.stops;
    while(a && b){
        if(a.t!==b.t || a.rgba!==b.rgba)return false;
        a=a.next;b=b.next;
    }
    return !a && !b;
}
function _ku_ramp(s,g,alpha){
    if(!_ku_sameRamp(s,g)){
        var left=g.stops,i,t,v,right;
        for(i=0;i<256;i++){
            t=i/255;
            while(left && left.next && left.next.t<=t)left=left.next;
            v=left?left.rgba:0;
            if(left && left.next && t>left.t){
                right=left.next;
                var f=(t-left.t)/(right.t-left.t);
                v=_ku_lerpByte(left.rgba,right.rgba,f,24)*16777216+_ku_lerpByte(left.rgba,right.rgba,f,16)*65536+
                    _ku_lerpByte(left.rgba,right.rgba,f,8)*256+_ku_lerpByte(left.rgba,right.rgba,f,0);
            }
            toolbox(26,i,v,0);
        }
        s.ramp=g;s.revision=g.rev;
    }
    toolbox(20,7,Math.round(g.dx*16711680),0);toolbox(20,8,alpha,0);
}
function _ku_paint(c,style){
    var s=_ku_canvas(c),alpha=Math.round(255*s.opacity);
    if(style && style.gradient){
        _ku_ramp(s,style,alpha);
        return {mode:27,g:style,active:alpha && style.valid};
    }
    // Painting is synchronous. A context needs only one solid paint record.
    var p=s.solid;
    if(!p){p={mode:0,value:0,active:0};s.solid=p;}
    if(typeof style==="number"){p.mode=24;p.value=alpha*16777216+(style&255);}
    else{
        var rgba=_ku_solidColor(style);
        alpha=Math.round(((rgba>>>24)*alpha)/255);
        p.mode=21;p.value=alpha*16777216+(rgba&16777215);
    }
    p.active=alpha;
    return p;
}
function _ku_span(p,y,l,r){
    var x=Math.max(0,Math.ceil(l-0.5)),end=Math.min(800,Math.ceil(r-0.5));
    if(y<_ku_minY() || x>=end || !p.active)return;
    var v=p.value;
    if(p.mode===27 && p.g.radial){_ku_radialSpan(p.g,y,x,end);return;}
    if(p.mode===27)v=Math.round(((x+0.5-p.g.x)*p.g.dx+(y+0.5-p.g.y)*p.g.dy)*16711680);
    if(p.mode===23){
        toolbox(20,0,Math.round((p.u+(x+0.5)*p.ux+(y+0.5)*p.uy)*65536),0);
        toolbox(20,1,Math.round((p.v+(x+0.5)*p.vx+(y+0.5)*p.vy)*65536),0);
    }
    toolbox(p.mode,y*65536+x,end-x,v);
}
// Intersections are transient numeric triples [x, winding, next]. Keep a
// tail for left-to-right geometry to avoid rescanning the full list.
function _ku_band(p,ax,ay,bx,by,cx,cy,dx,dy){
    var top=Math.max(_ku_minY(),Math.ceil(Math.max(Math.min(ay,by),Math.min(cy,dy))-0.5));
    var bottom=Math.min(600,Math.ceil(Math.min(Math.max(ay,by),Math.max(cy,dy))-0.5));
    if(top>=bottom)return;
    var mode=p.mode,value=p.value,solid=mode===21 || mode===24;
    var ux=bx-ax,uy=by-ay,vx=dx-cx,vy=dy-cy;
    for(var y=top;y<bottom;y++){
        var l=ax+(y+0.5-ay)*ux/uy,r=cx+(y+0.5-cy)*vx/vy;
        if(l>r){var tmp=l;l=r;r=tmp;}
        if(solid){
            var x=Math.max(0,Math.ceil(l-0.5)),end=Math.min(800,Math.ceil(r-0.5));
            if(x<end)toolbox(mode,y*65536+x,end-x,value);
        }else _ku_span(p,y,l,r);
    }
}
// An affine rectangle has exactly two active edges per row. Rotate its
// vertices to start at the uppermost corner and split at the side corners.
function _ku_parallelogram(p,ax,ay,bx,by,cx,cy,dx,dy){
    if(!p.active)return;
    if(ay===by && cy===dy){_ku_band(p,bx,by,cx,cy,dx,dy,ax,ay);return;}
    if(by===cy && dy===ay){_ku_band(p,ax,ay,bx,by,cx,cy,dx,dy);return;}
    var top=Math.min(Math.min(ay,by),Math.min(cy,dy));
    if(top===ay)_ku_sides(p,ax,ay,bx,by,cx,cy,dx,dy);
    else if(top===by)_ku_sides(p,bx,by,cx,cy,dx,dy,ax,ay);
    else if(top===cy)_ku_sides(p,cx,cy,dx,dy,ax,ay,bx,by);
    else _ku_sides(p,dx,dy,ax,ay,bx,by,cx,cy);
}
function _ku_sides(p,ax,ay,bx,by,cx,cy,dx,dy){
    _ku_band(p,ax,ay,bx,by,dx,dy,ax,ay);
    if(by<dy)_ku_band(p,bx,by,cx,cy,dx,dy,ax,ay);
    if(dy<by)_ku_band(p,ax,ay,bx,by,cx,cy,dx,dy);
    _ku_band(p,bx,by,cx,cy,cx,cy,dx,dy);
}
function _ku_polygon(a,b,c,d,p){
    // Axis-aligned quads need just two bounds. Skip per-row edge lists
    // for gradients, translucent rectangles and unrotated atlas crops.
    if(!p.active)return;
    if(a[1]===b[1] && b[0]===c[0] && c[1]===d[1] && d[0]===a[0]){
        var top=Math.max(_ku_minY(),Math.ceil(Math.min(a[1],c[1])-0.5));
        var bottom=Math.min(600,Math.ceil(Math.max(a[1],c[1])-0.5));
        var left=Math.min(a[0],c[0]),right=Math.max(a[0],c[0]);
        for(var y=top;y<bottom;y++)_ku_span(p,y,left,right);
        return;
    }
    _ku_parallelogram(p,a[0],a[1],b[0],b[1],c[0],c[1],d[0],d[1]);
}
function _ku_rectPaint(c,x,y,w,h,p){
    if(w && h)_ku_polygon(_ku_coord(c,x,y),_ku_coord(c,x+w,y),_ku_coord(c,x+w,y+h),_ku_coord(c,x,y+h),p);
}
function _ku_fillRect(_ku_native,x,y,w,h,ink){
    var state=_ku_canvas(_ku_native),m=state.m,style=ink===undefined?_ku_native.fillStyle:ink;
    // Keep opaque axis-aligned rectangles on the original rectangle engine.
    if(state.composite==="source-over" && state.opacity===1 && !m[1] && !m[2] && (typeof style==="number" ||
        typeof style==="string" && strByte(style,0)===35 && (_ku_rgba(style)>>>24)===255 || style===undefined)){
        var a=_ku_coord(_ku_native,x,y),b=_ku_coord(_ku_native,x+w,y+h);
        var l=Math.ceil(Math.min(a[0],b[0])-0.5),r=Math.ceil(Math.max(a[0],b[0])-0.5);
        var t=Math.max(_ku_minY(),Math.ceil(Math.min(a[1],b[1])-0.5)),bottom=Math.ceil(Math.max(a[1],b[1])-0.5);
        if(l<r && t<bottom){
            _ku_native.save();_ku_native.setTransform(1,0,0,1,0,0);
            if(ink!==undefined)_ku_native.fillRect(l,t,r-l,bottom-t,ink);
            else _ku_native.fillRect(l,t,r-l,bottom-t);
            _ku_native.restore();
        }
    } else _ku_rectPaint(_ku_native,x,y,w,h,_ku_paint(_ku_native,style));
}
function _ku_view(){
    if(typeof _tbPortRect==="undefined")return [1,1,0,0];
    return [1,1,_tbPortRect[4]||0,_tbPortRect[5]||0];
}
function _ku_minY(){return _tbSRole===8?22:0;}
function _ku_namedColor(s){if(s.slice(0,3)==="hsl")return _ku_hslString(s);if(s==="black")return 4278190080;if(s==="white")return 4294967295;if(s==="red")return 4294901760;if(s==="green")return 4278222848;if(s==="lime")return 4278255360;if(s==="blue")return 4278190335;if(s==="yellow")return 4294967040;if(s==="cyan")return 4278255615;if(s==="aqua")return 4278255615;if(s==="magenta")return 4294902015;if(s==="fuchsia")return 4294902015;if(s==="orange")return 4294944000;if(s==="purple")return 4286578816;if(s==="pink")return 4294951115;if(s==="brown")return 4289014314;if(s==="gray")return 4286611584;if(s==="grey")return 4286611584;if(s==="silver")return 4290822336;if(s==="gold")return 4294956800;if(s==="navy")return 4278190208;if(s==="teal")return 4278222976;if(s==="maroon")return 4286578688;if(s==="olive")return 4286611456;if(s==="orangered")return 4294919424;if(s==="darkred")return 4287299584;if(s==="darkblue")return 4278190219;if(s==="darkgreen")return 4278215680;if(s==="lightblue")return 4289583334;if(s==="lightgray")return 4292072403;if(s==="lightgrey")return 4292072403;if(s==="hotpink")return 4294928820;if(s==="tomato")return 4294927175;if(s==="crimson")return 4292613180;if(s==="salmon")return 4294606962;if(s==="khaki")return 4293977740;if(s==="tan")return 4291998860;if(s==="beige")return 4294309340;if(s==="ivory")return 4294967280;if(s==="skyblue")return 4287090411;if(s==="royalblue")return 4282477025;if(s==="dodgerblue")return 4280193279;if(s==="deepskyblue")return 4278239231;if(s==="limegreen")return 4281519410;if(s==="forestgreen")return 4280453922;if(s==="greenyellow")return 4289593135;if(s==="violet")return 4293821166;if(s==="indigo")return 4283105410;if(s==="turquoise")return 4282441936;if(s==="coral")return 4294934352;if(s==="wheat")return 4294303411;if(s==="chocolate")return 4291979550;if(s==="firebrick")return 4289864226;if(s==="midnightblue")return 4279834992;if(s==="darkorange")return 4294937600;if(s==="goldenrod")return 4292519200;if(s==="plum")return 4292714717;if(s==="orchid")return 4292505814;if(s==="slateblue")return 4285160141;if(s==="steelblue")return 4282811060;if(s==="seagreen")return 4281240407;if(s==="springgreen")return 4278255487;if(s==="lavender")return 4293322490;if(s==="snow")return 4294966010;if(s==="dimgray")return 4285098345;if(s==="dimgrey")return 4285098345;if(s==="darkgray")return 4289309097;if(s==="darkgrey")return 4289309097;return 4278190080;}

