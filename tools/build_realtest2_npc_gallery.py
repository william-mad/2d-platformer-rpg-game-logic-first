"""Builds the realtest2 NPC gallery scene: 20 curated instances across the map."""
import os

ROOT = r"C:\Users\USUARIO\Documents\2d-platformer-rpg-game-logic-first"
OUT = os.path.join(ROOT, "scenes", "creatures", "realtest2_npcs")

# (id, x, facing_left) - y=384 is the walking surface used by realtest2 props.
PLACEMENT = [
    ("yolanda", -2280, False),
    ("bumble", -2150, False),
    ("grim", -1980, True),
    ("rosa", -1400, False),
    ("fenwick", -980, True),
    ("cactuspete", -700, True),
    ("corvin", -420, False),
    ("poppy", -80, False),
    ("lila", 380, True),
    ("marlow", 520, True),
    ("wobbles", 780, False),
    ("echo", 1150, True),
    ("garrick", 1330, True),
    ("mira", 1700, False),
    ("doe", 2040, False),
    ("nyx", 2140, True),
    ("brunhild", 2480, False),
    ("isolde", 2760, False),
    ("aldwin", 3120, True),
    ("shade", 3340, True),
]

lines = ['[gd_scene format=3]', ""]
for i, (npc_id, _, _) in enumerate(PLACEMENT):
    lines.append('[ext_resource type="PackedScene" path="res://scenes/creatures/realtest2_npcs/%s_npc.tscn" id="%d_%s"]' % (npc_id, i + 1, npc_id))
lines.append("")
lines.append('[node name="RealTest2NpcGallery" type="Node2D"]')
for i, (npc_id, x, face_left) in enumerate(PLACEMENT):
    lines.append("")
    lines.append('[node name="%sNpc" parent="." instance=ExtResource("%d_%s")]' % (npc_id.capitalize(), i + 1, npc_id))
    lines.append("position = Vector2(%d, 384)" % x)
    lines.append("starts_moving_right = %s" % ("false" if face_left else "true"))

path = os.path.join(OUT, "realtest2_npc_gallery.tscn")
with open(path, "w", encoding="utf8", newline="\n") as f:
    f.write("\n".join(lines) + "\n")
print("gallery written with %d npcs" % len(PLACEMENT))
