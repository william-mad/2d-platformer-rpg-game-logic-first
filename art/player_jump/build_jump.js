// LibreSprite 1.2 pixel API. Pose helpers match the existing hand-attack source.
// libresprite --batch --script art/player_jump/build_jump.js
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
// Ground feet stay on row 99. Airborne legs are hand-posed, never rotated/resampled.
function foot(a,back){
    var x=a[0],y=a[1],c=back?P.shade:P.skin;
    poly([[x-3,y-1],[x+2,y-1],[x+3,y+1],[x+6,y+2],[x+6,y+3],[x-3,y+3]],c);
    line([x-1,y+2],[x+3,y+2],P.shade);
}
function leg(hip,knee,ankle,back){
    limb(hip,knee,ankle,3,back?P.shade:P.skin);
    if(!back)line([hip[0]-1,hip[1]+2],[knee[0]-1,knee[1]],P.shade);
    foot(ankle,back);
}
function pose(p){
    pixels=new Array(10000).fill(P.clear);
    var hx=p.hip,sy=53+p.drop,waist=69+p.crouch;
    var near=[49+p.lean,sy+3],far=[55+p.lean,sy+3];
    leg([47+hx,waist+7],p.rearK,p.rearA,true);
    leg([55+hx,waist+7],p.frontK,p.frontA,false);
    poly([[44+hx,waist-1],[58+hx,waist-1],[60+hx,waist+8],[52+hx,waist+9],
          [51+hx,waist+5],[50+hx,waist+9],[42+hx,waist+8]],P.brown);
    poly([[44+hx,waist],[48+hx,waist],[46+hx,waist+7],[43+hx,waist+7]],P.dark,false);
    line([54+hx,waist+1],[51+hx,waist+5],P.dark);
    arm(far,p.rearE,p.rearF,true);
    poly([[48+p.lean,sy-3],[54+p.lean,sy-3],[58+p.lean,sy+3],
          [60+hx,waist-1],[58+hx,waist+1],[44+hx,waist+1],[44+p.lean,sy+4]],P.shirt);
    poly([[48+p.lean,sy-2],[47+p.lean,sy+5],[46+hx,waist-1],
          [44+hx,waist-1],[44+p.lean,sy+4]],P.grey,false);
    line([45+hx,waist],[58+hx,waist],P.grey);
    line([51+p.lean,sy-2],[54+p.lean,sy],P.collar);
    line([54+hx,waist-3],[57+hx,waist-4],P.grey);
    for(var y=30;y<=49;++y)for(var x=39;x<=63;++x){
        var color=idle[y*100+x];if(color!==P.clear)dot(x+p.lean,y+p.drop,color);
    }
    arm(near,p.frontE,p.frontF,false);
    var dx=p.frontE[0]-near[0],dy=p.frontE[1]-near[1],len=Math.sqrt(dx*dx+dy*dy)||1;
    var sleeve=[Math.round(near[0]+dx*4/len),Math.round(near[1]+dy*4/len)];
    limb(near,sleeve,sleeve,4,P.shirt);dot(near[0]-1,near[1],P.grey);
    return pixels;
}
function p(drop,crouch,hip,lean,rk,ra,fk,fa,re,rf,fe,ff){
    return {drop:drop,crouch:crouch,hip:hip,lean:lean,rearK:rk,rearA:ra,
        frontK:fk,frontA:fa,rearE:re,rearF:rf,frontE:fe,frontF:ff};
}
var poses=[
    // 0: load the knees and sweep the arms behind the torso.
    p(8,6,-1,2,[38,88],[41,96],[65,88],[57,96],[60,76],[58,65],[37,74],[33,64]),
    // 1-3: push off, gather the trailing leg, relax near the apex.
    p(-2,-2,0,1,[43,84],[39,96],[65,77],[62,88],[39,60],[32,56],[61,48],[64,37]),
    p(-1,-1,0,1,[38,82],[29,82],[64,80],[56,94],[39,56],[32,50],[63,48],[61,35]),
    p(0,0,0,0,[38,84],[34,91],[64,81],[60,94],[37,63],[30,60],[62,54],[68,45]),
    // 4-6: open the limbs, lower the feet, brace for contact.
    p(0,0,0,0,[40,84],[38,95],[60,84],[61,96],[38,62],[32,55],[63,61],[70,55]),
    p(1,0,0,1,[41,84],[38,95],[61,86],[62,96],[39,62],[33,52],[64,62],[68,52]),
    p(4,3,1,2,[38,87],[41,96],[64,88],[61,96],[40,73],[33,65],[63,74],[69,66]),
    // 7: only actual ground contact uses this deeper compression.
    p(13,10,1,5,[36,91],[42,96],[66,90],[59,96],[42,81],[34,78],[66,84],[72,81])
];
var frames=poses.map(pose);
doc=app.open('images/sprites/characters/player/player_edit1.png');sprite=doc.sprite;
sprite.resize(400,200);var image=sprite.layer(0).cel(0).image;image.clear();
for(var f=0;f<8;++f)for(var y=0;y<100;++y)for(var x=0;x<100;++x)
    image.putPixel((f%4)*100+x,Math.floor(f/4)*100+y,frames[f][y*100+x]);
sprite.commit();sprite.saveAs('images/sprites/characters/player/player_jump.png');
console.log('LibreSprite: one windup, three rising, three falling, one landing pose.');
