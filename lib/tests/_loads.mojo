"""Loads and saves by paths relative to this file, for test_path.mojo in
lib/tests/app: a path given to Create resolves against the file that makes the
call, so these find lib/tests/fixtures, which from lib/tests/app is ../fixtures."""

from create import *


def image() raises -> Image:
    return Image.load("fixtures/test_2x2.png")


def animation() raises -> Animation:
    return Animation.from_folder("fixtures/anim")


def font() raises -> Font:
    return Font.load(
        "fixtures/fonts/RobotoFlex-slnt.ttf",
        italic_path="fixtures/fonts/RobotoFlex-slnt.ttf",
    )


def sound() raises -> Sound:
    return Sound.load("fixtures/tone.wav")


def table() raises -> Table:
    return Table.load("fixtures/data/scores.csv")


def json() raises -> JSON:
    return JSON.load("fixtures/data/config.json")


def save_table(table: Table, path: String) raises:
    table.save(path)


def save_json(json: JSON, path: String) raises:
    json.save(path)


def save_image(mut canvas: Canvas, path: String) raises:
    canvas.save_image(path)
