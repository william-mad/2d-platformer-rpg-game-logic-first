// LibreSprite 1.2 pixel API. Pose helpers match the existing hand-attack source.
// libresprite --batch --script art/earth_spells/build_casts.js
// All shapes use integer pixels, a one-pixel outline, and the walking palette.
var doc = app.open('images/sprites/characters/player/player_idle.png');
var sprite = doc.sprite;
var src = sprite.layer(0).cel(0).image;
var idle = [];
for (var y = 0; y < 100; ++y)
    for (var x = 0; x < 100; ++x) idle.push(src.getPixel(x, y));
var rgba = app.pixelColor.rgba;
var P = {
    clear: rgba(0, 0, 0, 0), ink: rgba(0, 0, 0, 255),
    skin: rgba(255, 219, 162, 255), shade: rgba(214, 172, 105, 255),
    shirt: rgba(235, 235, 235, 255), grey: rgba(162, 162, 162, 255),
    collar: rgba(121, 121, 121, 255), brown: rgba(121, 65, 0, 255),
    dark: rgba(64, 34, 0, 255), white: rgba(255, 255, 255, 255),
    gold: rgba(255, 162, 0, 255)
};
var pixels;
function dot(x, y, color) {
    x = Math.round(x); y = Math.round(y);
    if (x >= 0 && x < 100 && y >= 0 && y < 100) pixels[y * 100 + x] = color;
}
function line(a, b, color) {
    var x = Math.round(a[0]), y = Math.round(a[1]);
    var xx = Math.round(b[0]), yy = Math.round(b[1]);
    var dx = Math.abs(xx - x), sx = x < xx ? 1 : -1;
    var dy = -Math.abs(yy - y), sy = y < yy ? 1 : -1, err = dx + dy;
    while (true) {
        dot(x, y, color);
        if (x === xx && y === yy) break;
        var e = err * 2;
        if (e >= dy) { err += dy; x += sx; }
        if (e <= dx) { err += dx; y += sy; }
    }
}
function poly(points, fill, outline) {
    var minY = 100, maxY = 0;
    points.forEach(function(p) { minY = Math.min(minY, p[1]); maxY = Math.max(maxY, p[1]); });
    for (var y = minY; y <= maxY; ++y) {
        var hits = [];
        for (var i = 0; i < points.length; ++i) {
            var a = points[i], b = points[(i + 1) % points.length];
            if ((a[1] <= y && b[1] > y) || (b[1] <= y && a[1] > y))
                hits.push(a[0] + (y - a[1]) * (b[0] - a[0]) / (b[1] - a[1]));
        }
        hits.sort(function(a, b) { return a - b; });
        for (var h = 0; h + 1 < hits.length; h += 2)
            for (var x = Math.ceil(hits[h]); x <= Math.floor(hits[h + 1]); ++x) dot(x, y, fill);
    }
    if (outline !== false)
        for (var i = 0; i < points.length; ++i) line(points[i], points[(i + 1) % points.length], P.ink);
}
function limb(a, b, c, radius, fill) {
    // Mitered, hand-posed joints rather than rotating/resampling a sprite.
    function edges(p, q) {
        var dx = q[0] - p[0], dy = q[1] - p[1], len = Math.sqrt(dx * dx + dy * dy) || 1;
        return [Math.round(-dy * radius / len), Math.round(dx * radius / len)];
    }
    var n = edges(a, b), m = (b[0] === c[0] && b[1] === c[1]) ? n : edges(b, c);
    var j = [Math.round((n[0] + m[0]) / 2), Math.round((n[1] + m[1]) / 2)];
    poly([[a[0]+n[0],a[1]+n[1]], [b[0]+j[0],b[1]+j[1]], [c[0]+m[0],c[1]+m[1]],
          [c[0]-m[0],c[1]-m[1]], [b[0]-j[0],b[1]-j[1]], [a[0]-n[0],a[1]-n[1]]], fill);
}
function fist(p, back) {
    var x=p[0], y=p[1];
    poly([[x-2,y-3],[x+2,y-3],[x+4,y-1],[x+4,y+2],[x+1,y+4],[x-3,y+2],[x-3,y-1]], back ? P.shade : P.skin);
    line([x,y+2],[x+2,y+2],P.shade);
    dot(x+2,y-1,back ? P.skin : P.shade);
}
function arm(shoulder, elbow, hand, back) {
    limb(shoulder, elbow, hand, 3, back ? P.shade : P.skin);
    line([elbow[0]-1,elbow[1]+1],[hand[0]-1,hand[1]+1],P.shade);
    fist(hand, back);
}
function pose(p) {
    pixels = new Array(10000).fill(P.clear);
    var hx=p.hip, sy=53+p.drop, waist=69+p.crouch;
    var shoulder=[49+p.lean,sy+3];
    var backShoulder=[55+p.lean,sy+3];
    var rearHip=[47+hx,76+p.crouch], frontHip=[55+hx,76+p.crouch];
    var rearAnkle=[44-p.step,96-p.heel], frontAnkle=[57+p.step,96];
    limb(rearHip,[43+hx-p.step,87+p.crouch/3|0],rearAnkle,3,P.shade);
    poly([[rearAnkle[0]-3,rearAnkle[1]-1],[rearAnkle[0]+2,rearAnkle[1]-1],
          [rearAnkle[0]+4,97],[rearAnkle[0]+7,98],[rearAnkle[0]+7,99],[rearAnkle[0]-3,99]],P.shade);
    limb(frontHip,[59+hx+p.step,87+p.crouch/3|0],frontAnkle,3,P.skin);
    line([frontHip[0]-2,frontHip[1]+2],[59+hx+p.step-2,88+p.crouch/3|0],P.shade);
    poly([[frontAnkle[0]-3,95],[frontAnkle[0]+2,95],[frontAnkle[0]+3,97],
          [frontAnkle[0]+6,98],[frontAnkle[0]+6,99],[frontAnkle[0]-3,99]],P.skin);
    line([frontAnkle[0]-2,98],[frontAnkle[0]+2,98],P.shade);
    // The shorts' seams turn with the hip, independently of the shoulders.
    poly([[44+hx,waist-1],[58+hx,waist-1],[60+hx,waist+8],[52+hx,waist+9],
          [51+hx,waist+5],[50+hx,waist+9],[42+hx,waist+8]],P.brown);
    poly([[44+hx,waist],[48+hx,waist],[46+hx,waist+7],[43+hx,waist+7]],P.dark,false);
    line([53+hx+p.twist,waist+1],[51+hx,waist+5],P.dark);
    var attackBack=p.back;
    var guardE=[59+p.lean,sy+13], guardF=[61+p.lean,sy+3];
    arm(backShoulder,p.rearElbow || (attackBack?p.elbow:guardE),p.rearFist || (attackBack?p.fist:guardF),true);
    // Leaning chest, counter-rotating waist, collar and a small shirt fold.
    poly([[48+p.lean,sy-3],[54+p.lean,sy-3],[58+p.lean,sy+3],
          [60+hx,waist-1],[58+hx,waist+1],[44+hx,waist+1],[44+p.lean,sy+4]],P.shirt);
    poly([[48+p.lean,sy-2],[47+p.lean,sy+5],[46+hx,waist-1],
          [44+hx,waist-1],[44+p.lean,sy+4]],P.grey,false);
    line([45+hx,waist],[58+hx,waist],P.grey);
    line([51+p.lean,sy-2],[54+p.lean,sy],P.collar);
    line([54+hx,waist-3],[57+hx,waist-4],P.grey);
    // Original hair/face pixels retain the character's identity; integer offsets only.
    for (var y=30;y<=49;++y) for (var x=39;x<=63;++x) {
        var color=idle[y*100+x];
        if (color!==P.clear) dot(x+p.lean,y+p.drop,color);
    }
    var nearE=attackBack?[50+p.lean,sy+13]:p.elbow;
    var nearF=attackBack?[60+p.lean,sy+7]:p.fist;
    arm(shoulder,nearE,nearF,false);
    // Short sleeve follows the upper arm instead of remaining vertical.
    var ex=nearE[0]-shoulder[0], ey=nearE[1]-shoulder[1];
    var len=Math.sqrt(ex*ex+ey*ey)||1;
    var end=[Math.round(shoulder[0]+ex*4/len),Math.round(shoulder[1]+ey*4/len)];
    limb(shoulder,end,end,4,P.shirt);
    dot(shoulder[0]-1,shoulder[1],P.grey);
    return pixels;
}
// Six distinct poses: load, drive, contact, follow-through, recoil, settle.
// hip/lean turn separately; bent knees and a rear-heel lift transfer the weight.
function p(hip,lean,drop,step,heel,elbow,fist,back,crouch,twist) {
    return {hip:hip,lean:lean,drop:drop,step:step,heel:heel,elbow:elbow,fist:fist,
            back:!!back,crouch:crouch||0,twist:twist||0};
}

function both(spec,elbow,hand){spec.rearElbow=elbow;spec.rearFist=hand;return spec;}
var rows=[
 // Cup a stone at the hip, transfer weight, drive the open hand forward.
 [p(-2,-3,3,1,0,[42,72],[54,70],false,1),p(-1,-2,2,1,0,[49,67],[62,62]),
  p(3,4,1,3,2,[66,58],[80,55]),p(4,5,2,3,2,[68,59],[82,56]),
  p(1,1,1,1,0,[56,68],[65,61]),null],
 // Brace with both hands, then shove the rising wall forward.
 [both(p(-3,-3,5,3,0,[43,70],[52,60],false,3),[60,69],[63,60]),
  both(p(-1,-1,3,3,1,[51,66],[62,59],false,2),[64,64],[70,56]),
  both(p(4,6,3,4,2,[68,65],[80,59],false,2),[74,58],[84,53]),
  both(p(5,7,4,4,2,[70,66],[82,60],false,3),[75,59],[85,54]),
  both(p(2,2,2,2,1,[57,68],[64,60]),[65,63],[69,56]),null],
 // Raise both fists; fold the hips and knees into a two-handed ground strike.
 [both(p(-2,-2,1,3,0,[42,43],[47,24]),[63,43],[61,24]),
  both(p(-3,-3,0,3,1,[38,43],[43,23]),[61,41],[57,22]),
  both(p(4,10,22,4,0,[66,88],[74,96],false,14,2),[77,87],[81,95]),
  both(p(5,11,23,4,0,[67,89],[75,96],false,15,2),[78,88],[82,95]),
  both(p(2,5,14,3,0,[60,81],[66,85],false,9),[69,80],[72,83]),null]
];
var frames=[];
rows.forEach(function(row){row.forEach(function(spec){frames.push(spec?pose(spec):idle.slice());});});
doc=app.open('images/sprites/characters/player/player_edit1.png');sprite=doc.sprite;
sprite.resize(600,300);var image=sprite.layer(0).cel(0).image;image.clear();
for(var f=0;f<frames.length;++f)for(var y=0;y<100;++y)for(var x=0;x<100;++x)
 image.putPixel((f%6)*100+x,Math.floor(f/6)*100+y,frames[f][y*100+x]);
sprite.commit();sprite.saveAs('images/sprites/characters/player/player_casts.png');
console.log('LibreSprite: rock cast, two-hand wall shove and ground slam.');
