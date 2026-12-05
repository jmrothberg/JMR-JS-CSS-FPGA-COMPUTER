// Shared mouse fallback, embedded in each standalone title by update_game_mouse.py.
// Existing keyboard and joystick bits remain independent. +Y is screen-down.
var jmrMouse = {x:320,y:240,dx:0,dy:0,buttons:0,press:0,pulseUntil:0,
                motion:0,until:0,seen:0,right:32,point:0,horizontal:0};
function jmrMouseBits() {
  var now, b;
  now = Date.now();
  b = jmrMouse.buttons;
  if (now <= jmrMouse.pulseUntil) b = b | jmrMouse.press;
  else jmrMouse.press = 0;
  return ((b & 1) ? 16 : 0) | ((b & 2) ? jmrMouse.right : 0) |
         ((b & 4) ? 32 : 0) | ((!jmrMouse.point && now <= jmrMouse.until) ? jmrMouse.motion : 0);
}
addEventListener("mousemove", function(e) {
  var box, dx, dy;
  box = document.querySelector("canvas").getBoundingClientRect();
  jmrMouse.x = Math.max(0,Math.min(639,(e.clientX-box.left)*640/box.width));
  jmrMouse.y = Math.max(0,Math.min(479,(e.clientY-box.top)*480/box.height));
  dx = e.movementX; dy = e.movementY;
  // Browsers without relative fields still have ordinary canvas coordinates.
  if (typeof dx !== "number") dx = jmrMouse.x-jmrMouse.dx;
  if (typeof dy !== "number") dy = jmrMouse.y-jmrMouse.dy;
  jmrMouse.dx = jmrMouse.x; jmrMouse.dy = jmrMouse.y;
  jmrMouse.seen = 1;
  if (dx || dy) {
    jmrMouse.motion = 0;
    if (Math.abs(dx) >= Math.abs(dy) || jmrMouse.horizontal) {
      if (dx < 0) jmrMouse.motion = 4;
      if (dx > 0) jmrMouse.motion = 8;
    } else {
      if (dy < 0) jmrMouse.motion = 1;
      if (dy > 0) jmrMouse.motion = 2;
    }
    jmrMouse.until = Date.now()+120;
  }
});
addEventListener("mousedown", function(e) {
  var mask, box;
  box = document.querySelector("canvas").getBoundingClientRect();
  jmrMouse.x=Math.max(0,Math.min(639,(e.clientX-box.left)*640/box.width));
  jmrMouse.y=Math.max(0,Math.min(479,(e.clientY-box.top)*480/box.height));
  jmrMouse.seen=1;
  mask = e.button === 0 ? 1 : e.button === 2 ? 2 : 4;
  jmrMouse.buttons = jmrMouse.buttons | mask;
  jmrMouse.press = jmrMouse.press | mask;
  jmrMouse.pulseUntil = Date.now()+34;
});
addEventListener("mouseup", function(e) {
  var mask;
  mask = e.button === 0 ? 1 : e.button === 2 ? 2 : 4;
  jmrMouse.buttons = jmrMouse.buttons & (7-mask);
});
addEventListener("blur", function() {
  jmrMouse.buttons=0; jmrMouse.press=0; jmrMouse.motion=0; jmrMouse.until=0;
});
