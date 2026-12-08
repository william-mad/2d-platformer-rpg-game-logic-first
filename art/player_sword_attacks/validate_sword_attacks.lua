-- Native art invariants; no Godot or external image libraries required.
local native=app.open("art/player_sword_attacks/player_sword_attacks.aseprite")
local exported=app.open("images/sprites/characters/player/player_sword_attacks.png")
local W,H=192,144
assert(native.width==W and native.height==H,"Native cell dimensions changed")
assert(#native.frames==18 and #native.layers==3,"Expected 18 poses and 3 editable layers")
assert(exported.width==W*6 and exported.height==H*3,"Game sheet layout changed")
local timings={{90,80,50,50,120,170},{130,110,70,50,150,210},{110,90,60,50,170,220}}
local names={"sword_slash","sword_overhead","sword_thrust"}
assert(#native.tags==3,"Expected 3 named move tags")
for row=1,3 do
  assert(native.tags[row].name==names[row],"Attack tag names changed")
  assert(native.tags[row].fromFrame.frameNumber==(row-1)*6+1,"Tag start changed")
  assert(native.tags[row].toFrame.frameNumber==row*6,"Tag end changed")
end
local sheet=exported.cels[1].image
for index,frame in ipairs(native.frames) do
  local row,col=math.floor((index-1)/6)+1,(index-1)%6+1
  assert(math.abs(frame.duration*1000-timings[row][col])<0.01,"Pose timing changed")
  local flat=Image(W,H,ColorMode.RGB)
  flat:drawSprite(native,index)
  local feet=false
  for y=0,H-1 do for x=0,W-1 do
    local c=flat:getPixel(x,y)
    assert(c==sheet:getPixel((col-1)*W+x,(row-1)*H+y),"Native/export mismatch at frame "..index)
    if app.pixelColor.rgbaA(c)>0 then
      assert(x>=3 and x<=W-4 and y>=3,"Sprite reaches forbidden canvas border")
      if y==H-1 then feet=true end
    end
  end end
  assert(feet,"Foot baseline missing at frame "..index)
end
-- Tip center pixels correspond exactly to gameplay reach, relative to origin x=96.
local tips={{113+46,57+44},{128+46,61+44},{142+46,57+44}}
for row,tip in ipairs(tips) do
  local img=Image(W,H,ColorMode.RGB)
  img:drawSprite(native,(row-1)*6+3)
  assert(app.pixelColor.rgbaA(img:getPixel(tip[1],tip[2]))>0,"Contact blade tip missing")
end
print("PASS: 18 native/export-identical poses, tags, timings, fixed feet, transparent borders and 63/78/92px contact reaches.")
