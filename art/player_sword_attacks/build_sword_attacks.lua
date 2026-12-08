-- Aseprite 1.3+: run from the repository root with --batch --script this-file.
-- Native integer-pixel drawing: no scaling or external character pixels.
-- The original player's face/hair are retained; every body/arm/sword pose is authored here.
local OUT = "art/player_sword_attacks/"
local W, H, OX, OY = 192, 144, 46, 44
local rgba = app.pixelColor.rgba
local P = {
  clear=rgba(0,0,0,0), ink=rgba(0,0,0,255),
  skin=rgba(255,219,162,255), shade=rgba(214,172,105,255),
  shirt=rgba(235,235,235,255), grey=rgba(162,162,162,255), collar=rgba(121,121,121,255),
  brown=rgba(121,65,0,255), dark=rgba(64,34,0,255), gold=rgba(255,162,0,255),
  wood=rgba(183,119,44,255), edge=rgba(241,196,118,255),
  trail=rgba(241,196,118,78), trailEdge=rgba(255,219,162,128)
}
local source = app.open("images/sprites/characters/player/player_idle.png")
assert(source, "Run from the project root: player_idle.png was not found")
local idle = source.cels[1].image
local target
local clipped = 0
local function round(n) return math.floor(n+0.5) end
local function dot(x,y,c)
  x,y=round(x)+OX,round(y)+OY
  if x>=0 and x<W and y>=0 and y<H then target:drawPixel(x,y,c)
  elseif app.pixelColor.rgbaA(c)>0 then clipped=clipped+1 end
end
local function line(a,b,c)
  local x,y,xx,yy=round(a[1]),round(a[2]),round(b[1]),round(b[2])
  local dx,dy=math.abs(xx-x),-math.abs(yy-y)
  local sx,sy=x<xx and 1 or -1,y<yy and 1 or -1
  local err=dx+dy
  while true do
    dot(x,y,c)
    if x==xx and y==yy then break end
    local e=2*err
    if e>=dy then err=err+dy; x=x+sx end
    if e<=dx then err=err+dx; y=y+sy end
  end
end
local function poly(points,fill,outline)
  local minY,maxY=1000,-1000
  for _,p in ipairs(points) do minY=math.min(minY,p[2]); maxY=math.max(maxY,p[2]) end
  for y=math.ceil(minY),math.floor(maxY) do
    local hits={}
    for i,a in ipairs(points) do
      local b=points[i%#points+1]
      if (a[2]<=y and b[2]>y) or (b[2]<=y and a[2]>y) then
        hits[#hits+1]=a[1]+(y-a[2])*(b[1]-a[1])/(b[2]-a[2])
      end
    end
    table.sort(hits)
    for i=1,#hits-1,2 do
      for x=math.ceil(hits[i]),math.floor(hits[i+1]) do dot(x,y,fill) end
    end
  end
  if outline~=false then
    for i,a in ipairs(points) do line(a,points[i%#points+1],outline or P.ink) end
  end
end
local function limb(a,b,c,r,fill)
  local function edges(p,q)
    local dx,dy=q[1]-p[1],q[2]-p[2]
    local len=math.max(1,math.sqrt(dx*dx+dy*dy))
    return {round(-dy*r/len),round(dx*r/len)}
  end
  local n=edges(a,b)
  local m=(b[1]==c[1] and b[2]==c[2]) and n or edges(b,c)
  local j={round((n[1]+m[1])/2),round((n[2]+m[2])/2)}
  poly({{a[1]+n[1],a[2]+n[2]},{b[1]+j[1],b[2]+j[2]},
        {c[1]+m[1],c[2]+m[2]},{c[1]-m[1],c[2]-m[2]},
        {b[1]-j[1],b[2]-j[2]},{a[1]-n[1],a[2]-n[2]}},fill)
end
local function hand(p,back)
  local x,y=p[1],p[2]
  poly({{x-2,y-3},{x+2,y-3},{x+3,y-1},{x+3,y+2},{x,y+3},{x-3,y+1}},back and P.shade or P.skin)
  line({x,y+1},{x+2,y+1},P.shade)
end
local function arm(shoulder,elbow,h,back)
  limb(shoulder,elbow,h,3,back and P.shade or P.skin)
  line({elbow[1]-1,elbow[2]+1},{h[1]-1,h[2]+1},P.shade)
  hand(h,back)
end
local function sleeve(shoulder,elbow)
  local dx,dy=elbow[1]-shoulder[1],elbow[2]-shoulder[2]
  local len=math.max(1,math.sqrt(dx*dx+dy*dy))
  local e={round(shoulder[1]+dx*4/len),round(shoulder[2]+dy*4/len)}
  limb(shoulder,e,e,4,P.shirt)
  dot(shoulder[1]-1,shoulder[2],P.grey)
end
local function draw_body(p)
  local hx,sy,waist=p.hip,53+p.drop,69+p.crouch
  local shoulder,backShoulder={49+p.lean,sy+3},{55+p.lean,sy+3}
  local rearHip,frontHip={47+hx,76+p.crouch},{55+hx,76+p.crouch}
  local rearAnkle,frontAnkle={44-p.step,96-p.heel},{57+p.step,96}
  limb(rearHip,{43+hx-p.step,round(87+p.crouch/3)},rearAnkle,3,P.shade)
  poly({{rearAnkle[1]-3,rearAnkle[2]-1},{rearAnkle[1]+2,rearAnkle[2]-1},
        {rearAnkle[1]+4,97},{rearAnkle[1]+7,98},{rearAnkle[1]+7,99},{rearAnkle[1]-3,99}},P.shade)
  limb(frontHip,{59+hx+p.step,round(87+p.crouch/3)},frontAnkle,3,P.skin)
  line({frontHip[1]-2,frontHip[2]+2},{59+hx+p.step-2,round(88+p.crouch/3)},P.shade)
  poly({{frontAnkle[1]-3,95},{frontAnkle[1]+2,95},{frontAnkle[1]+3,97},
        {frontAnkle[1]+6,98},{frontAnkle[1]+6,99},{frontAnkle[1]-3,99}},P.skin)
  line({frontAnkle[1]-2,98},{frontAnkle[1]+2,98},P.shade)
  poly({{44+hx,waist-1},{58+hx,waist-1},{60+hx,waist+8},{52+hx,waist+9},
        {51+hx,waist+5},{50+hx,waist+9},{42+hx,waist+8}},P.brown)
  poly({{44+hx,waist},{48+hx,waist},{46+hx,waist+7},{43+hx,waist+7}},P.dark,false)
  line({53+hx+p.twist,waist+1},{51+hx,waist+5},P.dark)
  arm(backShoulder,p.backElbow,p.backHand,true)
  poly({{48+p.lean,sy-3},{54+p.lean,sy-3},{58+p.lean,sy+3},
        {60+hx,waist-1},{58+hx,waist+1},{44+hx,waist+1},{44+p.lean,sy+4}},P.shirt)
  poly({{48+p.lean,sy-2},{47+p.lean,sy+5},{46+hx,waist-1},
        {44+hx,waist-1},{44+p.lean,sy+4}},P.grey,false)
  line({45+hx,waist},{58+hx,waist},P.grey)
  line({51+p.lean,sy-2},{54+p.lean,sy},P.collar)
  line({54+hx,waist-3},{57+hx,waist-4},P.grey)
  for y=30,49 do for x=39,63 do
    local c=idle:getPixel(x,y)
    if app.pixelColor.rgbaA(c)>0 then dot(x+p.lean,y+p.drop,c) end
  end end
  arm(shoulder,p.elbow,p.hand,false)
  sleeve(shoulder,p.elbow)
end
local function draw_sword(p)
  local h,t=p.hand,p.tip
  local dx,dy=t[1]-h[1],t[2]-h[2]
  local len=math.sqrt(dx*dx+dy*dy)
  local ux,uy=dx/len,dy/len
  local nx,ny=-uy,ux
  local function at(d,n) return {h[1]+ux*d+nx*n,h[2]+uy*d+ny*n} end
  -- Wooden practice blade: flat spine, chamfered point, a bright grain edge.
  poly({at(5,-3),at(len-6,-3),at(len,0),at(len-6,3),at(5,3)},P.wood)
  line(at(7,-2),at(len-7,-2),P.edge)
  line(at(8,1),at(len-7,1),P.brown)
  poly({at(3,-7),at(6,-7),at(6,7),at(3,7)},P.dark)
  line(at(4,-6),at(4,6),P.gold)
  poly({at(-7,-2),at(2,-2),at(2,2),at(-7,2)},P.dark)
  line(at(-6,-1),at(1,-1),P.brown)
  poly({at(-9,-3),at(-7,-3),at(-7,3),at(-9,3)},P.brown)
  -- Fingers sit over the grip; this layer remains editable independently.
  hand(h,false)
end
local function draw_trail(p)
  if not p.trail then return end
  poly(p.trail,P.trail,false)
  if p.trailLine then
    for i=1,#p.trailLine-1 do line(p.trailLine[i],p.trailLine[i+1],P.trailEdge) end
  end
end
local function pose(hip,lean,drop,step,heel,elbow,h,tip,backElbow,backHand,crouch,twist)
  return {hip=hip,lean=lean,drop=drop,step=step,heel=heel,elbow=elbow,hand=h,tip=tip,
    backElbow=backElbow or {58+lean,66+drop},backHand=backHand or {61+lean,57+drop},
    crouch=crouch or 0,twist=twist or 0}
end
-- Three deliberate silhouettes: rotating horizontal cut, raised two-handed chop,
-- and deep straight lunge. Six poses each: load, drive, contact, follow-through,
-- recoil and settle. Feet always stay on world row -1 (cell row 143).
local guard=pose(0,0,1,1,0,{54,67},{63,59},{98,34})
local rows={
  {
    pose(-3,-4,2,2,0,{39,61},{39,49},{-2,30},nil,nil,1,-2),
    pose(-1,-2,1,3,1,{49,67},{59,54},{89,22},nil,nil,0,-1),
    pose(3,5,1,4,2,{62,59},{72,56},{113,57},nil,nil,0,2),
    pose(4,6,2,4,3,{65,63},{74,63},{111,77},nil,nil,1,3),
    pose(1,2,1,2,1,{59,67},{68,61},{107,50}),guard
  },
  {
    pose(-2,-2,2,3,0,{40,48},{48,29},{26,-11},{65,43},{51,34},1,-2),
    pose(-2,-3,1,3,1,{41,41},{53,22},{63,-20},{64,36},{55,27},0,-2),
    pose(4,6,2,5,3,{68,47},{83,41},{128,61},{73,49},{80,45},1,2),
    pose(6,8,5,5,3,{69,60},{83,57},{116,87},{75,60},{80,60},3,3),
    pose(2,3,3,3,1,{62,67},{73,68},{112,88},{67,65},{68,64},1,1),guard
  },
  {
    pose(-3,-4,3,4,0,{44,67},{54,61},{97,61},{54,65},{49,61},1,-2),
    pose(-4,-5,4,5,1,{37,67},{47,57},{90,56},{50,65},{44,60},2,-3),
    pose(7,10,3,8,4,{77,57},{97,57},{142,57},{78,61},{91,58},2,3),
    pose(8,11,4,8,4,{77,58},{97,58},{142,58},{78,62},{91,59},3,3),
    pose(3,4,3,5,2,{61,64},{72,59},{114,54},{64,65},{67,60},1,1),guard
  }
}
rows[1][3].trail={{70,31},{92,28},{108,37},{113,49},{112,57},{104,44},{89,37},{74,38}}
rows[1][3].trailLine={{77,30},{94,30},{108,39},{112,48}}
rows[1][4].trail={{87,49},{112,53},{119,64},{112,77},{109,70},{108,62},{89,56}}
rows[1][4].trailLine={{102,52},{113,58},{116,65}}
rows[2][3].trail={{91,13},{112,24},{126,42},{128,60},{122,50},{112,36},{97,25},{82,22}}
rows[2][3].trailLine={{96,15},{113,26},{125,42},{127,54}}
rows[2][4].trail={{126,59},{128,72},{124,84},{114,91},{101,90},{113,85},{119,75},{121,63}}
rows[2][4].trailLine={{128,63},{127,76},{121,86},{114,89}}
rows[3][3].trail={{106,52},{132,54},{142,57},{126,55},{108,55}}
rows[3][4].trail={{111,61},{137,61},{142,58},{129,60},{112,59}}
local names={"sword_slash","sword_overhead","sword_thrust"}
-- Heavy base sword: longer anticipation/recovery, but a crisp contact interval.
-- Keep these durations aligned with player.tscn and the sword AttackDefinitions.
local durations={{90,80,50,50,120,170},{130,110,70,50,150,210},{110,90,60,50,170,220}}
local sprite=Sprite(W,H,ColorMode.RGB)
sprite.layers[1].name="Body - original player palette"
local bodyLayer=sprite.layers[1]
local swordLayer=sprite:newLayer(); swordLayer.name="Wooden sword and grip"
local trailLayer=sprite:newLayer(); trailLayer.name="Optional motion accents"
local frames={}
for row=1,3 do for col=1,6 do
  local index=(row-1)*6+col
  local frame=index==1 and sprite.frames[1] or sprite:newEmptyFrame()
  frame.duration=durations[row][col]/1000
  local body,sword,trail=Image(W,H,ColorMode.RGB),Image(W,H,ColorMode.RGB),Image(W,H,ColorMode.RGB)
  target=body; draw_body(rows[row][col])
  target=sword; draw_sword(rows[row][col])
  target=trail; draw_trail(rows[row][col])
  sprite:newCel(bodyLayer,frame,body,Point(0,0))
  sprite:newCel(swordLayer,frame,sword,Point(0,0))
  sprite:newCel(trailLayer,frame,trail,Point(0,0))
  local combined=Image(W,H,ColorMode.RGB)
  combined:drawImage(body); combined:drawImage(sword); combined:drawImage(trail)
  frames[index]=combined
end end
for row=1,3 do
  local tag=sprite:newTag((row-1)*6+1,row*6)
  tag.name=names[row]
end
assert(clipped==0,"Some sword/player pixels escaped the canvas: "..clipped)
sprite:saveAs(OUT.."player_sword_attacks.aseprite")
local sheet=Sprite(W*6,H*3,ColorMode.RGB)
local sheetImage=Image(W*6,H*3,ColorMode.RGB)
for index,img in ipairs(frames) do
  sheetImage:drawImage(img,Point(((index-1)%6)*W,math.floor((index-1)/6)*H))
end
sheet:newCel(sheet.layers[1],sheet.frames[1],sheetImage,Point(0,0))
sheet:saveAs("images/sprites/characters/player/player_sword_attacks.png")
-- Separate native-generated, opaque contact sheet for quick inspection.
local preview=Sprite(W*6,H*3,ColorMode.RGB)
local previewImage=Image(W*6,H*3,ColorMode.RGB)
for y=0,H*3-1 do for x=0,W*6-1 do
  local checker=(math.floor(x/8)+math.floor(y/8))%2
  previewImage:drawPixel(x,y,checker==0 and rgba(55,61,69,255) or rgba(60,66,75,255))
end end
for index,img in ipairs(frames) do
  previewImage:drawImage(img,Point(((index-1)%6)*W,math.floor((index-1)/6)*H))
end
preview:newCel(preview.layers[1],preview.frames[1],previewImage,Point(0,0))
preview:saveAs(OUT.."contact_sheet.png")
-- Three contact poses at nearest-neighbor 2x for side-by-side reach verification.
local contact=Sprite(W*6,H*2,ColorMode.RGB)
local contactImage=Image(W*6,H*2,ColorMode.RGB)
for row=1,3 do
  local opaque=Image(W,H,ColorMode.RGB)
  opaque:clear(rgba(55,61,69,255))
  opaque:drawImage(frames[(row-1)*6+3])
  for y=0,H-1 do for x=0,W-1 do
    local c=opaque:getPixel(x,y)
    for dy=0,1 do for dx=0,1 do contactImage:drawPixel((row-1)*W*2+x*2+dx,y*2+dy,c) end end
  end end
end
contact:newCel(contact.layers[1],contact.frames[1],contactImage,Point(0,0))
contact:saveAs(OUT.."contact_preview.png")
print("Created 18 sword frames, native layered Aseprite, 1152x432 sheet and previews. No pixels clipped.")
