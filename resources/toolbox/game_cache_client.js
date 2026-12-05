// Physical bounds of the static portion of a 640x480 logical game.
// The pixel buffer starts at arena byte zero and ends before its descriptors.
var gameCacheBounds=[0,0,0,0];
function gameCacheInit(screen,saved,x,y,right,bottom){
 var left=Math.floor(x*1.25),top=Math.floor(y*tbGameScaleY);
 var end=Math.min(800,Math.ceil(right*1.25)),base=Math.min(578,Math.ceil(bottom*tbGameScaleY));
 gameCacheBounds=[left,top,end,base];
 tbScreen(screen);tbSurface(saved,0,end-left,base-top,end-left,8);
}
function gameCacheCopy(screen,saved,restore,x,y,w,h){
 var bounds=gameCacheBounds;
 var left=Math.max(bounds[0],Math.floor(x*1.25)),top=Math.max(bounds[1],Math.floor(y*tbGameScaleY));
 var right=Math.min(bounds[2],Math.ceil((x+w)*1.25)),bottom=Math.min(bounds[3],Math.ceil((y+h)*tbGameScaleY));
 w=right-left;h=bottom-top;
 if(w<=0||h<=0)return 0;
 tbRect(screen,left,22+top,w,h);tbRect(saved,left-bounds[0],top-bounds[1],w,h);
 if(restore){tbPlace(screen,left,22+top,1);return tbCopyBits(saved,screen);}
 tbPlace(saved,left-bounds[0],top-bounds[1],1);return tbCopyBits(screen,saved);
}
