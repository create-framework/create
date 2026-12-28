"""Tests of the platformer, which play it without a window: run them with
`mojo run lib/examples/platformer/test_platformer.mojo`."""

from std.testing import (
    TestSuite,
    assert_almost_equal,
    assert_equal,
    assert_true,
)

from create import *

from main import GROUND_TOP, Game


def test_the_player_starts_on_the_ground() raises:
    var game = TestRun[Game]()
    game.step(frames=30)

    assert_equal(game.program().player.feet(), GROUND_TOP)


def test_w_jumps_and_lands_again() raises:
    var game = TestRun[Game]()

    game.press(Key.W)
    game.step(frames=5)
    assert_true(game.program().player.feet() > GROUND_TOP)

    game.release(Key.W)
    game.step(frames=60)
    assert_equal(game.program().player.feet(), GROUND_TOP)


def test_holding_the_jump_goes_higher() raises:
    var tapped = highest_jump(held_frames=1)
    var held = highest_jump(held_frames=30)

    assert_true(held > tapped + 20)


def highest_jump(held_frames: Int) raises -> Float64:
    """How high the feet get above the ground when W is held for
    `held_frames` frames."""
    var game = TestRun[Game]()
    var highest = 0.0

    game.press(Key.W)
    for frame in range(60):
        if frame == held_frames:
            game.release(Key.W)
        game.step()
        highest = max(highest, game.program().player.feet() - GROUND_TOP)

    return highest


def test_the_player_jumps_twice_but_not_three_times() raises:
    var game = TestRun[Game]()

    for jumps_left in [1, 0, 0]:
        game.press(Key.W)
        game.step(frames=5)
        game.release(Key.W)
        game.step(frames=5)
        assert_equal(game.program().player.jumps_left, jumps_left)


def test_a_stick_runs_as_the_keys_do() raises:
    var keys = TestRun[Game]()
    keys.press(Key.D)
    keys.step(frames=30)

    var gamepad = TestRun[Game]()
    _ = gamepad.connect_gamepad()
    gamepad.move_stick(Stick.LEFT, Vector(1, 0))
    gamepad.step(frames=30)

    var distance = keys.program().player.position.x
    assert_true(distance > 0)
    assert_almost_equal(gamepad.program().player.position.x, distance)


def test_a_slow_frame_does_not_fall_through_the_ground() raises:
    var game = TestRun[Game]()

    game.press(Key.W)
    game.step(frames=10)
    game.step(frames=10, delta=0.1)
    assert_equal(game.program().player.feet(), GROUND_TOP)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
