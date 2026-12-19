"""Compile benchmark: the `data` package, used as programs use it.

See lib/scripts/benchmark_compile.py.
"""

from std.sys import argv

from create import *


def exercise() raises:
    var config = JSON.parse(
        '{"player": {"speed": 2.5}, "enemies": [{"hp": 3}]}'
    )
    var speed = config["player"]["speed"].float()
    config["player"]["speed"] = 3.0
    for enemy in config["enemies"].values():
        enemy["hp"] = enemy["hp"].int() + 1
    var save = JSON.object()
    save["level"] = 3
    save["name"] = "Ada"
    save["sound"] = True
    save["player"] = JSON.object()
    save["player"]["x"] = 120.5
    save["inventory"] = JSON.array()
    save["inventory"].append("sword")
    save["nothing"] = JSON.null()
    print(speed, save["name"].string(), save["sound"].bool(), len(save))
    print(
        "level" in save, save.get("missing", 0).int(), save["nothing"].is_null()
    )
    print(save.kind() == JSONKind.OBJECT, len(save.keys()), save)
    for item in save.items():
        print(item[0], item[1])
    save["inventory"].remove(0)
    save.remove("nothing")
    var player = save["player"].detach()
    print(player)

    var map = XML.parse('<map width="20"><layer name="ground"/></map>')
    var width = map.int("width")
    for layer in map.children("layer"):
        print(layer.string("name"), layer.text())
    var scores = XML("scores")
    var entry = scores.append("score")
    entry.set("name", "Ada")
    entry.set("points", 1200)
    entry.set_text("first")
    print(width, len(map.find_all("layer")), map.has_child("layer"), scores)

    var table = Table.parse("name,score\nAda,120\nGrace,95\nAlan,140")
    table.add_row(["Linus", "80"])
    ref row = table.add_row()
    row.set("name", "Ken")
    row.set("score", 70)
    table.add_column("level")
    table.sort("score", descending=True)
    print(table.row_count(), table.column_count(), table.has_column("level"))
    print(
        table.row(0).string("name"),
        table.row(1).int("score"),
        table.row(2).float("score"),
    )
    print(
        table.find_row_index("name", "Ada").value(),
        len(table.find_row_indices("score", "95")),
    )
    for r in table.rows():
        print(r.string("name"))
    print(len(table.columns()))
    table.remove_column("level")
    table.remove_row(0)
    if len(argv()) > 99:  # never true: no file is read or written
        var loaded = JSON.load("config.json")
        loaded.save("config.json")
        var tiles = XML.load("map.tmx")
        tiles.save("map.tmx")
        var scores = Table.load("scores.csv")
        scores.save("scores.csv")


def main() raises:
    exercise()
