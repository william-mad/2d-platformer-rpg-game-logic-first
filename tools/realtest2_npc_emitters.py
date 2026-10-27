"""Emitters for realtest2 NPC content: dialogue, character profiles, and scenes.

Generates, per NPC: 5 player-talk response trees + 2 autonomous conversations +
3 profiles + 1 scene; plus the 20-instance gallery scene. All text content
lives in NPC_SPEC below; formats mirror the hand-authored bob/mom resources.
"""
import os

ROOT = r"C:\Users\USUARIO\Documents\2d-platformer-rpg-game-logic-first"
DLG = os.path.join(ROOT, "data", "dialogue", "realtest2_npcs")
SCENES = os.path.join(ROOT, "scenes", "creatures", "realtest2_npcs")
ART = os.path.join(ROOT, "images", "sprites", "characters", "realtest2_npcs")
CHARACTER_PROFILES = os.path.join(ROOT, "data", "character_profiles", "realtest2_npcs")
os.makedirs(DLG, exist_ok=True)
os.makedirs(SCENES, exist_ok=True)
os.makedirs(CHARACTER_PROFILES, exist_ok=True)

DLG_DEF_SCRIPT = "res://scripts/resources/dialogue/dialogue_definition.gd"
DLG_NODE_SCRIPT = "res://scripts/resources/dialogue/dialogue_node.gd"
DLG_CHOICE_SCRIPT = "res://scripts/resources/dialogue/dialogue_choice.gd"
TALK_PROFILE_SCRIPT = "res://scripts/resources/dialogue/npc_player_talk_dialogue_profile.gd"
AUTO_PROFILE_SCRIPT = "res://scripts/resources/dialogue/npc_autonomous_dialogue_profile.gd"
BLUEPRINT = "res://scenes/creatures/npc/blueprint_social_npc.tscn"
CHARACTER_PROFILE_SCRIPT = "res://scripts/resources/npc_character_profile.gd"
NPC_ART_EXTENSIONS = {"cactuspete": "svg"}

NPC_PRESENTATION = {
    "garrick": ("Retired soldier", "A veteran patrolman who tells stories, minds his old injuries, and still keeps an eye on the village."),
    "yolanda": ("Yeti ice-cream seller", "A gentle yeti who runs a cold treats stall and takes her customers' opinions very seriously."),
    "bumble": ("Slime cook", "An eager little slime learning to cook. The market is both a workplace and a source of recipes."),
    "grim": ("Skeleton groundskeeper", "A friendly skeleton who sweeps the roads, tends the grounds, and hums while he works."),
    "rosa": ("Village reporter", "A curious reporter who collects overheard stories, neighborhood news, and gossip."),
    "fenwick": ("Witch and weather forecaster", "A practical witch who reads the sky and shares weather predictions with anyone who asks."),
    "cactuspete": ("Desert wanderer", "A prickly cactus traveler who prefers quiet corners and has plenty to say when approached gently."),
    "corvin": ("Nature watcher", "A patient observer of birds, trees, and changing weather who keeps notes on the countryside."),
    "poppy": ("Florist", "A warm-hearted flower seller who knows the village's plants and the stories attached to them."),
    "lila": ("Reformed thief", "A former pickpocket trying to live honestly, one careful conversation and one returned item at a time."),
    "marlow": ("Night watch", "A reserved guard who keeps watch after dark and is more comfortable behind a closed visor."),
    "wobbles": ("Wind-up market regular", "A tiny, excitable market regular who counts turns, clicks when moving, and loves a kind winding hand."),
    "echo": ("Bat poet", "A nocturnal poet who hangs beneath branches and finds rhythm in the sounds of the canopy."),
    "mira": ("Retired illusionist", "A former stage magician who still notices small tricks, hidden details, and the wonder in ordinary things."),
    "doe": ("Village healer", "A calm healer who runs the clinic, listens closely, and keeps a storybook for the people she treats."),
    "nyx": ("Star watcher", "A quiet astronomer who studies the night sky and remembers the patterns of the stars."),
    "brunhild": ("Minotaur craftswoman", "A strong, careful minotaur who repairs furniture and tools with more patience than people expect."),
    "isolde": ("Duelist", "A focused sword fighter counting her victories and measuring every challenge against her own standards."),
    "aldwin": ("Trail scout", "An outdoorsman who tracks paths, reads the weather, and spots changes along the village road."),
    "shade": ("Shadow mystic", "A quiet figure wrapped in shadow who studies unusual events and speaks in careful observations."),
}

NPC_ACCENT_COLORS = {
    "garrick": "Color(0.65, 0.35, 0.22, 1.0)", "yolanda": "Color(0.47, 0.72, 0.94, 1.0)",
    "bumble": "Color(0.42, 0.72, 0.30, 1.0)", "grim": "Color(0.65, 0.65, 0.69, 1.0)",
    "rosa": "Color(0.80, 0.36, 0.43, 1.0)", "fenwick": "Color(0.52, 0.35, 0.72, 1.0)",
    "cactuspete": "Color(0.52, 0.61, 0.26, 1.0)", "corvin": "Color(0.51, 0.58, 0.35, 1.0)",
    "poppy": "Color(0.88, 0.49, 0.51, 1.0)", "lila": "Color(0.57, 0.43, 0.67, 1.0)",
    "marlow": "Color(0.41, 0.50, 0.61, 1.0)", "wobbles": "Color(0.33, 0.61, 0.84, 1.0)",
    "echo": "Color(0.53, 0.41, 0.76, 1.0)", "mira": "Color(0.41, 0.53, 0.84, 1.0)",
    "doe": "Color(0.52, 0.68, 0.48, 1.0)", "nyx": "Color(0.49, 0.54, 0.80, 1.0)",
    "brunhild": "Color(0.73, 0.50, 0.33, 1.0)", "isolde": "Color(0.69, 0.37, 0.37, 1.0)",
    "aldwin": "Color(0.60, 0.49, 0.33, 1.0)", "shade": "Color(0.40, 0.35, 0.62, 1.0)",
}


def esc(s):
    return s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")


def write_dialogue(npc_id, key, speakers, nodes):
    """nodes: list of (node_id, speaker_id, text, choices|None, terminal).
    choices: list of (choice_id, text, next_node_id)."""
    n = len(nodes)
    uid = "uid://r2n%s%03d" % (npc_id[:4], abs(hash(key)) % 999)
    lines = ['[gd_resource type="Resource" script_class="DialogueDefinition" format=3]', ""]
    sub_ids = []
    for i, nd in enumerate(nodes):
        if nd[3]:
            sub_ids.append("Choice_%d" % i)
    load_steps = 4 + len(nodes)
    lines[0] = '[gd_resource type="Resource" script_class="DialogueDefinition" load_steps=%d format=3 uid="%s"]' % (load_steps, uid)
    lines += [
        '[ext_resource type="Script" path="%s" id="1_definition"]' % DLG_DEF_SCRIPT,
        '[ext_resource type="Script" path="%s" id="2_node"]' % DLG_NODE_SCRIPT,
        '[ext_resource type="Script" path="%s" id="3_choice"]' % DLG_CHOICE_SCRIPT,
        "",
    ]
    for i, nd in enumerate(nodes):
        node_id, speaker_id, text, choices, terminal = nd
        if choices:
            for j, (cid, ctext, next_id) in enumerate(choices):
                lines += [
                    '[sub_resource type="Resource" id="C_%d_%d"]' % (i, j),
                    'script = ExtResource("3_choice")',
                    'choice_id = &"%s"' % cid,
                    'text = "%s"' % esc(ctext),
                    'next_node_id = &"%s"' % next_id,
                    "",
                ]
    for i, nd in enumerate(nodes):
        node_id, speaker_id, text, choices, terminal = nd
        lines += [
            '[sub_resource type="Resource" id="Node_%s"]' % node_id,
            'script = ExtResource("2_node")',
            'node_id = &"%s"' % node_id,
            'speaker_id = &"%s"' % speaker_id,
            'speaker_text = "%s"' % esc(text),
        ]
        if choices:
            arr = ", ".join('SubResource("C_%d_%d")' % (i, j) for j in range(len(choices)))
            lines.append('choices = Array[ExtResource("3_choice")]([%s])' % arr)
        if terminal:
            lines.append("terminal = true")
        lines.append("")
    arr = ", ".join('SubResource("Node_%s")' % nd[0] for nd in nodes)
    lines += [
        "[resource]",
        'script = ExtResource("1_definition")',
        'dialogue_id = &"%s_%s"' % (npc_id, key),
        'entry_node_id = &"%s"' % nodes[0][0],
        "nodes = Array[ExtResource(\"2_node\")]([%s])" % arr,
    ]
    path = os.path.join(DLG, "%s_%s.tres" % (npc_id, key))
    with open(path, "w", encoding="utf8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    return "res://data/dialogue/realtest2_npcs/%s_%s.tres" % (npc_id, key)


def write_talk_profile(npc_id, name, gender, res_paths):
    lines = [
        '[gd_resource type="Resource" script_class="NpcPlayerTalkDialogueProfile" load_steps=8 format=3]',
        "",
        '[ext_resource type="Script" path="%s" id="1_profile"]' % TALK_PROFILE_SCRIPT,
    ]
    ids = {}
    for cat, p in res_paths.items():
        ids[cat] = 'e_%s' % cat
        lines.append('[ext_resource type="Resource" path="%s" id="%s"]' % (p, ids[cat]))
    lines += ["", "[resource]", 'script = ExtResource("1_profile")',
              'speaker_id = &"npc"', 'speaker_name = "%s"' % esc(name),
              'dialogue_gender = "%s"' % gender,
              'player_speaker_id = &"player"', 'player_speaker_name = "Player"']
    for cat in ["casual", "compliment", "flirt", "insult", "gossip"]:
        lines.append('%s_responses = Array[ExtResource("%s")]([ExtResource("%s")])' % (
            cat, ids[cat], ids[cat]))
    path = os.path.join(DLG, "%s_player_talk_profile.tres" % npc_id)
    with open(path, "w", encoding="utf8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    return "res://data/dialogue/realtest2_npcs/%s_player_talk_profile.tres" % npc_id


def write_auto_profile(npc_id, name, convo_paths):
    lines = [
        '[gd_resource type="Resource" script_class="NpcAutonomousDialogueProfile" load_steps=%d format=3]' % (2 + len(convo_paths)),
        "",
        '[ext_resource type="Script" path="%s" id="1_profile"]' % AUTO_PROFILE_SCRIPT,
    ]
    for i, p in enumerate(convo_paths):
        lines.append('[ext_resource type="Resource" path="%s" id="c%d"]' % (p, i))
    arr = ", ".join('ExtResource("c%d")' % i for i in range(len(convo_paths)))
    lines += ["", "[resource]", 'script = ExtResource("1_profile")',
              'speaker_id = &"npc"', 'speaker_name = "%s"' % esc(name),
              'player_speaker_id = &"player"', 'player_speaker_name = "Player"',
              'conversations = Array[ExtResource("c0")]([%s])' % arr]
    path = os.path.join(DLG, "%s_autonomous_profile.tres" % npc_id)
    with open(path, "w", encoding="utf8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    return "res://data/dialogue/realtest2_npcs/%s_autonomous_profile.tres" % npc_id


def write_character_profile(npc_id, name, portrait_path):
    """Write the authored character card consumed by SocialNpc and UI panels."""
    subtitle, description = NPC_PRESENTATION[npc_id]
    lines = [
        '[gd_resource type="Resource" script_class="NpcCharacterProfile" load_steps=3 format=3]',
        "",
        '[ext_resource type="Script" path="%s" id="1_profile"]' % CHARACTER_PROFILE_SCRIPT,
        '[ext_resource type="Texture2D" path="%s" id="2_portrait"]' % portrait_path,
        "",
        "[resource]",
        'script = ExtResource("1_profile")',
        'display_name = "%s"' % esc(name),
        'subtitle = "%s"' % esc(subtitle),
        'description = "%s"' % esc(description),
        'portrait = ExtResource("2_portrait")',
        'accent_color = %s' % NPC_ACCENT_COLORS[npc_id],
    ]
    path = os.path.join(CHARACTER_PROFILES, "%s.tres" % npc_id)
    with open(path, "w", encoding="utf8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    return "res://data/character_profiles/realtest2_npcs/%s.tres" % npc_id


def write_npc_scene(spec, talk_path, auto_path, portrait_path):
    """spec needs: id, name, cell_w, cell_h, rows{idle,walk,fight}, anim timing,
    collision (radius, height), walk_speed, patrol, traits, stats overrides."""
    npc_id = spec["id"]
    extension = NPC_ART_EXTENSIONS.get(npc_id, "png")
    sheet = "res://images/sprites/characters/realtest2_npcs/%s.%s" % (npc_id, extension)
    cols = max(spec["rows"]["idle"], spec["rows"]["walk"], spec["rows"].get("fight", 0))
    rows_n = 2 + int(spec["rows"].get("fight", 0) > 0)
    profile_path = write_character_profile(spec["id"], spec["name"], portrait_path)

    def frame_anim(res_name, name, frames, fps, loop=True):
        length = max(len(frames) / fps, 0.01)
        times = ", ".join("%.3f" % (i / fps) for i in range(len(frames)))
        vals = ", ".join(str(f) for f in frames)
        loop_line = "loop_mode = 1" if loop else ""
        return """[sub_resource type="Animation" id="%s"]
resource_name = "%s"
length = %.3f
%s
tracks/0/type = "value"
tracks/0/imported = false
tracks/0/enabled = true
tracks/0/path = NodePath("Sprite2D:frame")
tracks/0/interp = 1
tracks/0/loop_wrap = true
tracks/0/keys = {
"times": PackedFloat32Array(%s),
"transitions": PackedFloat32Array(%s),
"update": 1,
"values": [%s]
}
""" % (res_name, name, length, loop_line, times,
       ", ".join(["1"] * len(frames)), vals)

    idle_frames = list(range(spec["rows"]["idle"]))
    walk_list = list(range(cols, cols + spec["rows"]["walk"]))
    anims = [("Anim_idle", "idle", idle_frames, spec.get("idle_fps", 2.0), True),
             ("Anim_walk", "walk", walk_list, spec.get("walk_fps", 8.0), True)]
    if spec["rows"].get("fight"):
        fight_list = list(range(2 * cols, 2 * cols + spec["rows"]["fight"]))
        anims.append(("Anim_fight", "fight", fight_list, spec.get("fight_fps", 8.0), False))
    sub_text = "\n".join(frame_anim(a[0], a[1], a[2], a[3], a[4]) for a in anims)

    radius = spec["collision"][0]
    height = spec["collision"][1]
    traits = spec.get("traits", {})
    trait_text = "\n".join('"%s": %s,' % (k, v) for k, v in traits.items())
    stats = spec.get("stats", {})
    stat_text = "\n".join('"%s": %s,' % (k, v) for k, v in stats.items())
    aliases = spec.get("aliases", {
        "move": "walk", "flee": "walk", "fight": "fight" if spec["rows"].get("fight") else "walk",
        "notice_player": "idle", "work": "idle", "eat": "idle", "sleep": "idle",
        "talk": "idle", "react": "idle",
    })
    alias_text = "\n".join('&"%s": &"%s",' % (k, v) for k, v in aliases.items())

    sprite_y = -spec["cell_h"] / 2.0
    tscn = """[gd_scene load_steps=%d format=3]

[ext_resource type="PackedScene" path="%s" id="1_npc"]
[ext_resource type="Texture2D" path="%s" id="2_sheet"]
[ext_resource type="Resource" path="%s" id="3_talk"]
[ext_resource type="Resource" path="%s" id="4_auto"]
[ext_resource type="Resource" path="%s" id="5_character_profile"]

[sub_resource type="CapsuleShape2D" id="Capsule"]
radius = %.1f
height = %.1f

%s
[sub_resource type="AnimationLibrary" id="Lib"]
_data = {
%s
}

[node name="%sNpc" instance=ExtResource("1_npc")]
display_name = "%s"
npc_tags = Array[StringName]([&"%s", &"realtest2_gallery"])
location_id = &"%s"
npc_scene_path = "res://scenes/creatures/realtest2_npcs/%s_npc.tscn"
walk_speed = %.1f
patrol_range = %.1f
personality_traits = {
%s
}
social_stats = {
%s
}
autonomous_dialogue_profile = ExtResource("4_auto")
player_talk_dialogue_profile = ExtResource("3_talk")
character_profile = ExtResource("5_character_profile")

[node name="BodyVisual" parent="."]
visible = false

[node name="CollisionShape2D" parent="."]
position = Vector2(0, %.1f)
shape = SubResource("Capsule")

[node name="CollisionShape2D" parent="Damage_Area"]
position = Vector2(0, %.1f)
shape = SubResource("Capsule")

[node name="Sprite2D" type="Sprite2D" parent="."]
position = Vector2(0, %.1f)
texture = ExtResource("2_sheet")
hframes = %d
vframes = %d

[node name="AnimationPlayer" type="AnimationPlayer" parent="."]
libraries/ = SubResource("Lib")

[node name="NpcAnimationController" parent="."]
grounded_locomotion_enabled = true
animation_aliases = {
%s
}
""" % (7 + len(anims) + 1, BLUEPRINT, sheet, talk_path, auto_path, profile_path,
       radius, height, sub_text,
       ",\n".join('&"%s": SubResource("%s")' % (a[1], a[0]) for a in anims),
       spec["name"].title().replace(" ", ""), esc(spec["name"]), npc_id, npc_id, npc_id,
       spec.get("walk_speed", 110.0), spec.get("patrol", 220.0),
       trait_text, stat_text, -height / 2.0, -height / 2.0, sprite_y, cols, rows_n,
       alias_text)
    path = os.path.join(SCENES, "%s_npc.tscn" % npc_id)
    with open(path, "w", encoding="utf8", newline="\n") as f:
        f.write(tscn)
    return "res://scenes/creatures/realtest2_npcs/%s_npc.tscn" % npc_id
