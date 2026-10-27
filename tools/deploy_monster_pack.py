"""Deploys the wilderness roster into path_to_jungle.

The inhabited RealTest2 street is intentionally kept free of hostile spawners.
Each jungle spawner is a self-contained PackHourlySpawner and marker cluster.
"""

import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SPAWNER_SCRIPT = "res://scripts/monsters/pack/pack_hourly_spawner.gd"
EXT_ID = "90_pack_spawner"

JUNGLE = {
    # name: (positions, cap, interval_hours)
    "thornhound": ([(-2600, 352), (-1800, 352)], 1, 4),
    "snapvine": ([(-900, 352), (-300, 352)], 1, 4),
    "pufftoad": ([(-1500, 352), (600, 352)], 1, 4),
    "venomsprig": ([(200, 352), (1400, 352)], 1, 4),
    "mudspawn": ([(1000, 352), (1800, 352), (2050, 352)], 2, 4),
    "mosstitan": ([(1900, 352)], 1, 4),
    "gloomshade": ([(-2200, 352), (-600, 352)], 1, 6),
    "stormrooster": ([(1500, 352), (-1100, 352)], 1, 4),
    "briar_beetle": ([(700, 352), (-2900, 352)], 1, 4),
    "bombshroom": ([(300, 352), (-1900, 352)], 1, 6),
}


def build_block(name, positions, cap, interval):
    class_name = "".join(part.capitalize() for part in name.split("_"))
    lines = [
        "",
        '[node name="%sPackSpawner" type="Node2D" parent="."]' % class_name,
        'script = ExtResource("%s")' % EXT_ID,
        'monster_scene = ExtResource("%s_scene")' % class_name,
        'spawn_count_group = &"%s"' % name,
        "spawn_points_root_path = NodePath(\"../%sPackSpawnPoints\")" % class_name,
        "max_live_monsters = %d" % cap,
        "spawn_attempt_interval_hours = %d" % interval,
        "",
        '[node name="%sPackSpawnPoints" type="Node2D" parent="."]' % class_name,
    ]
    for index, (x, y) in enumerate(positions):
        lines.append("")
        lines.append('[node name="Spawn%d" type="Marker2D" parent="%sPackSpawnPoints"]' % (index + 1, class_name))
        lines.append("position = Vector2(%d, %d)" % (x, y))
    return "\n".join(lines) + "\n"


def deploy(scene_path, config, scene_ext_prefix="70_pack_scene"):
    with open(scene_path, "r", newline="") as f:
        text = f.read()
    if "PackHourlySpawner" in text:
        print("already deployed:", scene_path)
        return
    ext_lines = ['[ext_resource type="Script" path="%s" id="%s"]' % (SPAWNER_SCRIPT, EXT_ID)]
    for name in config:
        class_name = "".join(part.capitalize() for part in name.split("_"))
        ext_lines.append(
            '[ext_resource type="PackedScene" path="res://scenes/monsters/pack/%s.tscn" id="%s_scene"]' % (name, class_name)
        )
    marker = "\n[gd_scene"
    head, rest = text.split("\n[", 1)
    text = head + "\n" + "\n".join(ext_lines) + "\n[" + rest
    body = "".join(build_block(name, *spec) for name, spec in config.items())
    text = text.rstrip("\n") + "\n" + body
    with open(scene_path, "w", newline="") as f:
        f.write(text)
    print("deployed %d spawners -> %s" % (len(config), scene_path))


def main():
    deploy(os.path.join(ROOT, "scenes", "testscenes", "path_to_jungle.tscn"), JUNGLE)


if __name__ == "__main__":
    main()
