// Native screen coordinates including the menu offset. Only the selected
// playfield is stored. Keep the two descriptors above the last saved byte.
var gameCacheBounds=[0,0,0,0];
function gameCacheInit(screen,saved,x,y,right,bottom){
 var width=right-x,height=bottom-y;
 gameCacheBounds=[0,0,0,0];
 if(y<22||x<0||right>800||bottom>600||width<=0||height<=0||width*height>Math.min(screen,saved))return -1;
 gameCacheBounds=[x,y,right,bottom];
 tbScreen(screen);tbSurface(saved,0,width,height,width,8);
 return 1;
}
function gameCacheCopy(screen,saved,restore,x,y,w,h){
 var bounds=gameCacheBounds;
 var left=Math.max(bounds[0],Math.floor(x)),top=Math.max(bounds[1],Math.floor(y));
 var right=Math.min(bounds[2],Math.ceil(x+w)),bottom=Math.min(bounds[3],Math.ceil(y+h));
 if(!bounds[2])return -1;
 w=right-left;h=bottom-top;
 if(w<=0||h<=0)return 0;
 tbRect(screen,left,top,w,h);tbRect(saved,left-bounds[0],top-bounds[1],w,h);
 if(restore){tbPlace(screen,left,top,1);return tbCopyBits(saved,screen);}
 tbPlace(saved,left-bounds[0],top-bounds[1],1);return tbCopyBits(screen,saved);
}
