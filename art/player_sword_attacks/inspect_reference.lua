-- Optional motion-reference inspection, not part of the game's asset build.
-- Source GIF is the author's public CC0 preview linked in README.md.
local ref=app.open("art/player_sword_attacks/reference_medieval_warrior_cc0.gif")
assert(ref,"Download the author's preview GIF first")
local width,height=370,145
local sheet=Sprite(width*3,height*2,ColorMode.RGB)
local output=Image(width*3,height*2,ColorMode.RGB)
for sample=0,5 do
  local frame=math.floor(sample*(#ref.frames-1)/5)+1
  local rendered=Image(ref.width,ref.height,ColorMode.RGB)
  rendered:drawSprite(ref,frame)
  for y=0,height-1 do for x=0,width-1 do
    output:drawPixel((sample%3)*width+x,math.floor(sample/3)*height+y,
      rendered:getPixel(x*2,280+y*2))
  end end
end
sheet:newCel(sheet.layers[1],sheet.frames[1],output,Point(0,0))
sheet:saveAs("art/player_sword_attacks/reference_motion_preview.png")
print("Inspected "..#ref.frames.." reference frames; six sampled attack-region poses exported.")
