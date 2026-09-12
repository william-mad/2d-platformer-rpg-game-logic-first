// LibreSprite 1.2 integer pixel API; run from the project root.
// Five small indexed-style sheets: no antialiasing, gradients or particle textures.
var rgba=app.pixelColor.rgba;
var P={ink:rgba(37,28,29,255),dark:rgba(67,48,42,255),shade:rgba(99,69,49,255),
    stone:rgba(139,99,64,255),light:rgba(182,143,91,255),sand:rgba(222,185,127,255),
    gold:rgba(255,162,0,255),cream:rgba(255,219,162,255),white:rgba(255,247,222,255)};
var doc, sprite, img, W,H,F;
function begin(w,h,n){
    // This source cel is large enough for every sheet. Clear it before drawing.
    doc=app.open('images/sprites/characters/player/player_edit1.png');sprite=doc.sprite;
    W=w;H=h;F=0;sprite.resize(w*n,h);img=sprite.layer(0).cel(0).image;img.clear();
}
function dot(x,y,c){x=Math.round(x);y=Math.round(y);if(x>=0&&x<W&&y>=0&&y<H)img.putPixel(F*W+x,y,c);}
function line(a,b,c){
    var x=Math.round(a[0]),y=Math.round(a[1]),xx=Math.round(b[0]),yy=Math.round(b[1]);
    var dx=Math.abs(xx-x),sx=x<xx?1:-1,dy=-Math.abs(yy-y),sy=y<yy?1:-1,e=dx+dy;
    while(true){dot(x,y,c);if(x===xx&&y===yy)break;var e2=e*2;if(e2>=dy){e+=dy;x+=sx;}if(e2<=dx){e+=dx;y+=sy;}}
}
function poly(p,c,outline){
    for(var y=0;y<H;++y){var hits=[];
        for(var i=0;i<p.length;++i){var a=p[i],b=p[(i+1)%p.length];
            if((a[1]<=y&&b[1]>y)||(b[1]<=y&&a[1]>y))hits.push(a[0]+(y-a[1])*(b[0]-a[0])/(b[1]-a[1]));}
        hits.sort(function(a,b){return a-b;});for(var k=0;k+1<hits.length;k+=2)
            for(var x=Math.ceil(hits[k]);x<=Math.floor(hits[k+1]);++x)dot(x,y,c);
    }
    if(outline!==false)for(var j=0;j<p.length;++j)line(p[j],p[(j+1)%p.length],P.ink);
}
function chip(x,y,s,bright){
    poly([[x-s,y],[x,y-s],[x+s,y-1],[x+s,y+s-1],[x-1,y+s]],P.stone);
    line([x-s+1,y],[x,y-s+1],bright?P.cream:P.sand);dot(x,y,P.light);
}
function streak(x,y,len,c){line([x,y],[x+len,y],c);if(len>4)line([x+2,y-1],[x+len-2,y-1],c);}
function save(name){sprite.commit();sprite.saveAs('images/sprites/effects/earth/'+name+'.png');}

// Rock body is centred on (40,24), radius 16. Trail stays behind the contact body.
begin(64,48,4);
var silhouettes=[
 [[25,17],[33,9],[45,8],[54,16],[56,29],[48,38],[35,39],[25,31]],
 [[26,14],[38,8],[49,12],[56,23],[52,34],[41,40],[28,35],[24,25]],
 [[24,21],[30,11],[43,8],[54,14],[56,27],[48,38],[34,39],[26,32]],
 [[25,16],[36,8],[48,10],[55,20],[54,33],[44,40],[31,36],[24,26]]];
for(F=0;F<4;++F){
    streak(3+F*2,18,12-F*2,P.shade);streak(7-F,28,14,P.light);
    streak(14,23,11,P.sand);chip(18-F*2,12+(F%2)*3,1,false);chip(12+F,35,1,false);
    poly(silhouettes[F],P.stone);
    var cx=38+(F%2)*5,cy=20+(F%3)*3;
    poly([silhouettes[F][0],silhouettes[F][1],silhouettes[F][2],[cx,cy]],P.light,false);
    poly([[cx,cy],silhouettes[F][4],silhouettes[F][5],silhouettes[F][6]],P.shade,false);
    line(silhouettes[F][0],[cx,cy],P.sand);line([cx,cy],silhouettes[F][2],P.sand);
    line([cx+1,cy+1],[46,32-F],P.dark);line([46,32-F],[42,35-F],P.dark);
    streak(30+F,16+F,3,P.cream);streak(45-F,28,3,P.stone);
    // A few golden seams tie the rock to the larger earth spells.
    line([28,27],[31,29],P.gold);line([31,29],[30,33],P.sand);
}
save('rock');

// Four subtly shifting cliff faces. Native body region: x=6..73, y=0..139.
begin(80,144,4);
for(F=0;F<4;++F){
    poly([[6,139],[7,69],[11,63],[10,24],[17,18],[18,8],[31,7],[36,1],
          [47,3],[49,17],[63,16],[67,30],[68,69],[73,74],[73,139]],P.shade);
    poly([[12,28],[19,21],[20,12],[31,11],[37,5],[44,7],[45,41],[36,59],[35,137],[10,138]],P.stone,false);
    poly([[37,5],[44,7],[43,43],[35,57],[30,50],[30,13]],P.light,false);
    poly([[49,22],[60,20],[64,33],[63,73],[69,80],[69,138],[44,138],[46,57]],P.stone,false);
    poly([[49,24],[54,23],[53,65],[47,89],[46,130],[40,136],[41,63]],P.light,false);
    line([18,26],[17,57],P.sand);line([17,57],[21,69],P.dark);line([21,69],[18,105],P.dark);
    line([30,20],[29,43],P.sand);line([57,36],[57,61],P.sand);
    line([13,47],[27,44],P.dark);line([24,80],[34,74],P.dark);line([48,96],[66,92],P.dark);
    line([35,56],[41,69],P.ink);line([41,69],[37,97],P.ink);line([37,97],[43,111],P.ink);
    line([43,111],[40,138],P.ink);
    var glow=F===0||F===3?P.sand:P.gold;
    line([36,57],[42,70],glow);line([42,70],[38,97],glow);
    if(F!==3){line([38,97],[44,111],P.cream);line([44,111],[41,137],glow);}
    for(var t=0;t<10;++t){var x=14+(t*17)%49,y=33+(t*23)%97;streak(x,y,2,P.shade);dot(x+2,y-1,P.light);}
    poly([[6,136],[15,131],[26,135],[34,130],[44,134],[55,129],[72,135],[73,140],[6,140]],P.dark);
    chip(15,135,3,false);chip(61,134,4,false);chip(30,136,2,false);
}
save('wall');

// Contact at (24,32); white compression, outward shards, then falling chips.
begin(80,64,5);
for(F=0;F<5;++F){
    if(F<3){var spread=[7,18,27][F];
        poly([[18,32],[23,27],[26,32-spread],[30,26],[40+F*7,24-F*4],
              [32,31],[48+F*10,32],[33,35],[42+F*7,42+F*3],[29,38],
              [27,32+spread],[23,38]],F===2?P.gold:P.cream,false);
        if(F<2)poly([[19,32],[24,27-F*3],[28,30],[35+F*4,32],[27,35],[24,38+F*3]],P.white,false);
    }
    for(var j=0;j<7;++j){
        var sx=[-4,2,8,13,10,1,-5][j],sy=[-6,-10,-8,-1,7,10,5][j];
        var x=24+sx*(F+1)*0.65+F*4,y=32+sy*(F+1)*0.58+Math.max(0,F-2)*3;
        var size=F===0?2:(F===4?1:3-j%2);
        chip(Math.round(x),Math.round(y),size,F<2);
        if(F===1||F===2)line([x-4,y-sy*.15],[x-1,y],P.sand);
    }
}
save('impact');

// Ground tiles have their contact baseline at y=48, including six debris poses.
begin(100,64,6);
for(F=0;F<6;++F){
    var crack=[[0,48],[12,46],[25,50],[36,46],[49,49],[63,44],[77,49],[90,46],[99,48]];
    for(var c=0;c<crack.length-1;++c){
        var a=crack[c],b=crack[c+1];line([a[0],a[1]+2],[b[0],b[1]+2],P.ink);
        line(a,b,F<2?P.gold:(F<4?P.shade:P.dark));
        if(F<2)line([a[0],a[1]+1],[b[0],b[1]+1],P.cream);
    }
    line([35,47],[41,55],P.ink);line([41,55],[56,58],P.dark);
    line([64,45],[72,38],F<3?P.gold:P.shade);line([72,38],[87,36],P.dark);
    if(F<5){
        var lift=[0,15,23,20,10][F];
        for(var j=0;j<7;++j){
            var x=9+j*14+(j%2===0?-F:F),y=45-lift-(j*7)%13+Math.max(0,F-2)*(j%3);
            chip(x,y,2+j%3,F<2);
            if(F===1)line([x,y+6],[x-1,y+10],P.sand);
        }
        if(F<3){
            poly([[16,47],[20,37-F*2],[26,40-F*2],[31,48]],P.shade);line([20,38-F*2],[26,42-F*2],P.sand);
            poly([[72,48],[79,32-F*2],[86,39-F*2],[90,47]],P.stone);line([79,33-F*2],[85,40-F*2],P.light);
        }
    }
    // Stepped dust clusters, fully opaque pixels which disperse rather than blur.
    if(F>0&&F<5)for(var d=0;d<6;++d){var dx=8+d*17,dy=48-(d%2)*4-F;
        streak(dx,dy,8-F,P.light);streak(dx+2,dy-2,4,P.sand);}
}
save('quake');

begin(80,32,4);
for(F=0;F<4;++F){
    for(var d=0;d<7;++d){var x=7+d*10-F*2,y=24-(d%3)*4-F;
        streak(x,y,9-(d+F)%4,P.shade);streak(x+2,y-2,5,P.light);
        if((d+F)%2===0)chip(x+4,y-6,1+d%2,false);
    }
}
save('dust');
console.log('LibreSprite: rock, stone wall, five-frame impact, earthquake and moving dust.');
