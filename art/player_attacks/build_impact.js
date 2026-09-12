// LibreSprite 1.2: libresprite --batch --script art/player_attacks/build_impact.js
// Four 24x24 frames. The contact core sits at (12,12); energy travels RIGHT.
// The game mirrors these integer pixels for left-facing strikes, without rotation.
var doc = app.open('images/sprites/characters/player/player_edit1.png');
var sprite = doc.sprite;
sprite.resize(96,24);
var image = sprite.layer(0).cel(0).image;
image.clear();
var C=app.pixelColor;
var colors={W:C.rgba(255,255,255,255),G:C.rgba(255,162,0,255),S:C.rgba(255,219,162,255)};
var frames=[
    // Contact: a compressed bright core and a short forward wedge.
    {G:[[12,3,12,6],[10,5,10,8],[11,16,11,20],[13,18,14,21]],
     S:[[9,9,9,14],[14,6,14,17],[15,9,18,11],[15,14,18,12]],
     W:[[11,7,11,17],[12,6,12,18],[13,8,13,16],[10,10,10,14],
        [14,9,14,15],[15,10,15,14],[16,11,19,11],[16,12,20,12],[16,13,19,13]]},
    // Expansion: rays open away from the fist, toward the struck surface.
    {G:[[15,4,19,1],[17,7,21,5],[16,19,20,22],[18,17,22,19]],
     S:[[11,7,12,9],[11,16,12,18],[16,6,19,3],[17,18,20,21]],
     W:[[12,9,12,15],[13,8,13,16],[14,10,14,14],[15,10,20,7],
        [15,12,23,12],[15,13,21,16],[16,14,19,18]]},
    // Travel: the core opens; only outward streaks and small chips remain.
    {G:[[18,3,21,1],[20,6,23,4],[18,20,21,23],[20,18,23,20]],
     S:[[14,6,15,5],[14,18,15,19],[19,10,22,9],[19,15,22,16]],
     W:[[19,3,20,2],[21,5,22,4],[20,12,23,12],[19,20,20,21],[21,19,22,20]]},
    // Dissipation: sparse trailing pixels, never another contact flash.
    {G:[[22,1,23,0],[23,5,23,6],[22,22,23,23],[23,18,23,19]],
     S:[[22,12,23,12]],W:[]}
];
function line(f,a,color) {
    var x=a[0],y=a[1],xx=a[2],yy=a[3];
    var dx=Math.abs(xx-x),sx=x<xx?1:-1,dy=-Math.abs(yy-y),sy=y<yy?1:-1,err=dx+dy;
    while(true) {
        image.putPixel(f*24+x,y,color);
        if(x===xx&&y===yy)break;
        var e=err*2;
        if(e>=dy){err+=dy;x+=sx;}
        if(e<=dx){err+=dx;y+=sy;}
    }
}
frames.forEach(function(frame,f){
    ['G','S','W'].forEach(function(color){frame[color].forEach(function(a){line(f,a,colors[color]);});});
});
sprite.commit();
sprite.saveAs('images/sprites/characters/player/punch_impact.png');
console.log('LibreSprite: four directional impact frames, 24x24 pixels each.');
