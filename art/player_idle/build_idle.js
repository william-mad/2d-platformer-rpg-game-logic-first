// Run with LibreSprite 1.2: libresprite --batch --script art/player_idle/build_idle.js
// Start in the project root. Integer pixels only; palette sampled from walk frame 2.
// This creates the six-frame horizontal PNG. See README.md for native timeline export.
var document = app.open('images/sprites/characters/player/player_edit1.png');
var sprite = document.sprite;
var original = sprite.layer(0).cel(0).image;
var reference = [];
for (var y = 0; y < 100; ++y) {
    for (var x = 0; x < 100; ++x) reference.push(original.getPixel(200 + x, y));
}
var C = app.pixelColor;
var palette = {
    '.': C.rgba(0, 0, 0, 0),
    K: C.rgba(0, 0, 0, 255),
    O: C.rgba(14, 11, 11, 255),
    s: C.rgba(255, 219, 162, 255),
    d: C.rgba(214, 172, 105, 255),
    b: C.rgba(121, 65, 0, 255),
    B: C.rgba(64, 34, 0, 255)
};
var neutral = new Array(10000).fill(palette['.']);
// Keep the original hair, face, tee, sleeve and hand; settle them one pixel lower.
for (var y = 30; y <= 70; ++y) {
    for (var x = 0; x < 100; ++x) neutral[(y + 1) * 100 + x] = reference[y * 100 + x];
}
// Redrawn shorts hems, separated knees, shaded rear leg and firmly planted feet.
// Each row starts at x=43; the last outline row stays on y=99, like walking.
var legs = [
    'KBBbbbbbbBbbbbK.....',
    'KBbbbbbbbBbbbbK.....',
    'KBbbbbbbbBbbbbK.....',
    'KBBbbbbbBBbbbbK.....',
    'KBBBBbbBBBbbbbK.....',
    '.KKKKKK.KKKKKKK.....',
    '.KddddK..KdddddK....',
    '.KdsssK..KsssssK....',
    '.KdsssK..KdssssK....',
    '.KdsssK..KdssssK....',
    '.KdsssK..KdssssK....',
    'KddssK...KdssssK....',
    'KdsssK...KsdsssK....',
    'KdsssK...KsssssK....',
    'KdsssK...KsssssK....',
    'KdsssK...KsssssK....',
    'KdssK.....KssssK....',
    'KdssK.....KssssK....',
    'KdssK.....KdsssK....',
    'KdssK.....KdsssK....',
    'KdssK.....KdsssK....',
    'KdssK.....KdsssK....',
    'KdssK.....KdsssK....',
    '.KsssK....KdsssK....',
    '.KssssK...KsssssK...',
    '.KdssssK..KssssssK..',
    '.KddssssK.KdssssssK.',
    '..KKKKKKK..KKKKKKK.'
];
for (var row = 0; row < legs.length; ++row) {
    for (var col = 0; col < legs[row].length; ++col) {
        neutral[(72 + row) * 100 + 43 + col] = palette[legs[row][col]];
    }
}
var inhale = neutral.slice();
// A one-pixel rise of the head and upper torso; hips and feet remain stationary.
for (var y = 30; y <= 68; ++y) {
    for (var x = 0; x < 100; ++x) inhale[y * 100 + x] = neutral[(y + 1) * 100 + x];
}
var halfBlink = neutral.slice();
var blink = neutral.slice();
// Eye coordinates are kept inside the original face; no face resampling.
for (var x = 55; x <= 56; ++x) {
    halfBlink[43 * 100 + x] = palette.d;
    blink[43 * 100 + x] = palette.s;
    blink[44 * 100 + x] = palette.B;
}
var frames = [neutral, inhale, neutral, halfBlink, blink, neutral];
sprite.resize(600, 100);
var image = sprite.layer(0).cel(0).image;
image.clear();
for (var f = 0; f < frames.length; ++f) {
    for (var y = 0; y < 100; ++y) {
        for (var x = 0; x < 100; ++x) image.putPixel(f * 100 + x, y, frames[f][y * 100 + x]);
    }
}
sprite.commit();
sprite.saveAs('images/sprites/characters/player/player_idle.png');
console.log('Player idle: six 100x100 frames drawn and saved with LibreSprite.');
