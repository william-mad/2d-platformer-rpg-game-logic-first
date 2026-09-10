// LibreSprite 1.2 pixel API. Run from the project root:
// libresprite --batch --script art/player_attacks/build_attacks.js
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
    arm(backShoulder,attackBack?p.elbow:guardE,attackBack?p.fist:guardF,true);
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
var rows = [
    [p(-1,-2,1,0,0,[46,65],[53,57]),p(0,0,0,1,0,[58,61],[66,55]),
     p(2,3,0,2,1,[66,55],[77,54]),p(2,4,1,2,1,[67,56],[78,55]),
     p(1,1,0,1,0,[56,64],[64,57]),null],
    [p(-2,-3,2,1,0,[50,65],[47,57],true,0,-2),p(1,1,1,2,1,[64,60],[70,57],true,0,1),
     p(3,5,1,3,2,[72,58],[82,56],true,0,2),p(4,6,2,3,2,[73,59],[82,57],true,0,2),
     p(1,2,1,1,0,[62,64],[68,59],true,0,1),null],
    [p(-3,-4,4,2,0,[41,67],[47,65],false,2,-2),p(-1,-1,3,2,1,[50,71],[65,66],false,1,-1),
     p(4,5,1,3,3,[71,68],[82,62],false,0,3),p(5,7,2,3,3,[73,66],[83,59],false,0,3),
     p(2,3,1,2,1,[61,66],[67,59]),null],
    [p(-2,-2,14,3,0,[46,79],[53,74],false,12),p(0,1,14,3,0,[58,78],[68,77],false,12),
     p(2,4,14,3,0,[67,78],[79,78],false,12,1),p(3,5,15,3,0,[69,79],[80,79],false,12,1),
     p(1,1,14,3,0,[55,80],[63,76],false,12),p(0,0,14,3,0,[51,80],[58,74],false,12)]
];
var frames=[];
rows.forEach(function(row){row.forEach(function(spec){frames.push(spec?pose(spec):idle.slice());});});
// Use a full-height source cel; resizing the canvas does not expand its pixel buffer.
doc = app.open('images/sprites/characters/player/player_edit1.png');
sprite = doc.sprite;
sprite.resize(600,400);
var image=sprite.layer(0).cel(0).image;
image.clear();
for(var f=0;f<frames.length;++f) for(var y=0;y<100;++y) for(var x=0;x<100;++x)
    image.putPixel((f%6)*100+x,Math.floor(f/6)*100+y,frames[f][y*100+x]);
sprite.commit();
sprite.saveAs('images/sprites/characters/player/player_attacks.png');
// Separate contact-only effect. It is never baked into a swinging fist.
sprite.resize(48,16);
image=sprite.layer(0).cel(0).image;
image.clear();
for(var f=0;f<3;++f) {
    pixels=new Array(10000).fill(P.clear);
    if(f===0) {
        poly([[8,3],[9,6],[12,5],[10,8],[13,10],[9,10],[8,13],[7,10],[3,11],[6,8],[4,5],[7,6]],P.white,false);
    } else {
        var r=f===1?4:6;
        line([8-r,8-r],[6-r,6-r],P.gold);
        line([8+r,8-r],[10+r,6-r],P.white);
        line([8-r,8+r],[6-r,10+r],P.white);
        line([8+r,8+r],[10+r,10+r],P.gold);
        if(f===1) {dot(8,7,P.white);dot(8,8,P.white);dot(9,8,P.white);}
    }
    for(var y=0;y<16;++y) for(var x=0;x<16;++x) image.putPixel(f*16+x,y,pixels[y*100+x]);
}
sprite.commit();
sprite.saveAs('images/sprites/characters/player/punch_impact.png');
console.log('LibreSprite: four six-pose punches and a separate three-frame contact spark.');
