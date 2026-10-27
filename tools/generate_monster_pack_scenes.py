"""Generates the 20 pack monster scenes (scenes/monsters/pack/*.tscn).

Node tree mirrors the sporeling scene: inventory/loot components, BodyVisual
with an AnimatedSprite2D, capsule body, rope point, damage + touch areas, HP
bar. Collider sizes are tuned per monster to match its sheet art.
"""

import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "scenes", "monsters", "pack")

# name -> (capsule_radius, capsule_height, touch_radius, frames_tres_path)
SPEC = {
    "briar_beetle": (11, 20, 26, "res://images/sprites/monsters/briar_beetle_frames.tres"),
    "thornhound": (9, 26, 24, "res://images/sprites/monsters/pack/thornhound_frames.tres"),
    "snapvine": (10, 30, 24, "res://images/sprites/monsters/pack/snapvine_frames.tres"),
    "pufftoad": (13, 24, 26, "res://images/sprites/monsters/pack/pufftoad_frames.tres"),
    "venomsprig": (8, 34, 22, "res://images/sprites/monsters/pack/venomsprig_frames.tres"),
    "mudspawn": (8, 14, 18, "res://images/sprites/monsters/pack/mudspawn_frames.tres"),
    "mosstitan": (15, 46, 30, "res://images/sprites/monsters/pack/mosstitan_frames.tres"),
    "gloomshade": (8, 30, 22, "res://images/sprites/monsters/pack/gloomshade_frames.tres"),
    "duneskimmer": (12, 16, 24, "res://images/sprites/monsters/pack/duneskimmer_frames.tres"),
    "stormrooster": (9, 26, 24, "res://images/sprites/monsters/pack/stormrooster_frames.tres"),
    "bombshroom": (10, 18, 20, "res://images/sprites/monsters/pack/bombshroom_frames.tres"),
    "emberimp": (8, 20, 20, "res://images/sprites/monsters/pack/emberimp_frames.tres"),
    "duskbat": (8, 16, 20, "res://images/sprites/monsters/pack/duskbat_frames.tres"),
    "frostsprite": (7, 18, 20, "res://images/sprites/monsters/pack/frostsprite_frames.tres"),
    "staticwisp": (7, 14, 20, "res://images/sprites/monsters/pack/staticwisp_frames.tres"),
    "hollowsquire": (9, 32, 24, "res://images/sprites/monsters/pack/hollowsquire_frames.tres"),
    "boglurker": (12, 32, 26, "res://images/sprites/monsters/pack/boglurker_frames.tres"),
    "cinderhopper": (9, 28, 24, "res://images/sprites/monsters/pack/cinderhopper_frames.tres"),
    "stonesentinel": (12, 38, 26, "res://images/sprites/monsters/pack/stonesentinel_frames.tres"),
    "rattlingbones": (8, 32, 22, "res://images/sprites/monsters/pack/rattlingbones_frames.tres"),
}

SCENE_TEMPLATE = """[gd_scene load_steps={load_steps} format=3]

[ext_resource type="Script" path="res://scripts/monsters/pack/{name}.gd" id="1_script"]
[ext_resource type="Script" path="res://player/scripts/damage_area.gd" id="2_damage_area"]
[ext_resource type="Script" path="res://scripts/instances/creature_hp_bar.gd" id="3_hp_bar"]
[ext_resource type="Script" path="res://scripts/creatures/npc_inventory_component.gd" id="4_inventory"]
[ext_resource type="Script" path="res://scripts/creatures/npc_inventory_drop_component.gd" id="5_inventory_drop"]
[ext_resource type="Script" path="res://scripts/creatures/monster_loot_component.gd" id="6_monster_loot"]
[ext_resource type="Resource" path="res://data/loot_tables/{name}_loot_table.tres" id="7_loot"]
[ext_resource type="SpriteFrames" path="{frames}" id="8_frames"]

[sub_resource type="CapsuleShape2D" id="CapsuleShape2D_body"]
radius = {radius}.0
height = {height}.0

[sub_resource type="CircleShape2D" id="CircleShape2D_touch"]
radius = {touch_radius}.0

[node name="{class_name}" type="CharacterBody2D" groups=["attack_target", "enemy", "enemies", "monster", "monsters", "rope_attachable", "{name}"]]
collision_layer = 4
collision_mask = 163
script = ExtResource("1_script")
target_groups = Array[StringName]([&"player", &"npc", &"training_dummy", &"attack_target"])
touch_damage_enabled = {touch_enabled}

[node name="NpcInventory" type="Node" parent="."]
script = ExtResource("4_inventory")

[node name="NpcInventoryDrop" type="Node" parent="."]
script = ExtResource("5_inventory_drop")

[node name="MonsterLoot" type="Node" parent="."]
script = ExtResource("6_monster_loot")
loot_table = ExtResource("7_loot")

[node name="BodyVisual" type="Node2D" parent="."]

[node name="BeastSprite" type="AnimatedSprite2D" parent="BodyVisual"]
position = Vector2(0, -50)
texture_filter = 1
sprite_frames = ExtResource("8_frames")
animation = &"idle"
autoplay = "idle"

[node name="CollisionShape2D" type="CollisionShape2D" parent="."]
position = Vector2(0, {body_offset})
shape = SubResource("CapsuleShape2D_body")

[node name="RopeAttachPoint" type="Marker2D" parent="."]
position = Vector2(0, {body_offset})

[node name="Damage_Area" type="Area2D" parent="."]
position = Vector2(0, {body_offset})
collision_layer = 128
collision_mask = 0
script = ExtResource("2_damage_area")

[node name="CollisionShape2D" type="CollisionShape2D" parent="Damage_Area"]
shape = SubResource("CapsuleShape2D_body")

[node name="TouchDamageArea" type="Area2D" parent="."]
position = Vector2(0, {body_offset})
collision_layer = 0
collision_mask = 134
monitorable = false

[node name="CollisionShape2D" type="CollisionShape2D" parent="TouchDamageArea"]
shape = SubResource("CircleShape2D_touch")
debug_color = Color(1, 0.34, 0.16, 0.28)

[node name="HPBar" type="ProgressBar" parent="."]
offset_left = -26.0
offset_top = -64.0
offset_right = 26.0
offset_bottom = -58.0
show_percentage = false
script = ExtResource("3_hp_bar")
"""


def class_name_for(name):
    return "".join(part.capitalize() for part in name.split("_"))


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    for name, (radius, height, touch_radius, frames) in SPEC.items():
        body_offset = -height / 2.0
        body_offset_text = str(int(body_offset)) if body_offset == int(body_offset) else str(body_offset)
        # Floating beasts keep touch damage off (their kits are purely ranged).
        touch_enabled = "false" if name in ("emberimp", "duskbat", "frostsprite", "staticwisp") else "true"
        content = SCENE_TEMPLATE.format(
            load_steps=11,
            name=name,
            class_name=class_name_for(name),
            frames=frames,
            radius=radius,
            height=height,
            touch_radius=touch_radius,
            body_offset=body_offset_text,
            touch_enabled=touch_enabled,
        )
        path = os.path.join(OUT_DIR, name + ".tscn")
        with open(path, "w", newline="\n") as f:
            f.write(content)
        print("scene", name)
    print("done: %d scenes" % len(SPEC))


if __name__ == "__main__":
    main()
