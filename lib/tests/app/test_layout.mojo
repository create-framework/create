# What `create watch` compares to tell whether a running program's state can go
# on in newly built code (lib/src/create/app/_layout.mojo). A test can't build
# one struct in two versions, so each version of a type is a parameter's value,
# or a type of its own, compared by its description alone.

from std.collections import Deque, Set
from std.memory import ArcPointer, OwnedPointer
from std.testing import TestSuite, assert_equal, assert_not_equal, assert_true

from create import *
from create.app._driver import _Driver
from create.app._layout import _describe, _Layout


def _layout_of[T: AnyType]() -> _Layout:
    var layout = _Layout()
    _ = _describe[T](layout, "field")
    return layout^


def _renamed(layout: _Layout, name: String, to: String) -> _Layout:
    """`layout`, with the type `name` called `to`: as if the program had
    declared it so."""
    var renamed = layout.copy()
    for ref text in renamed.names:
        text = text.replace(name, to)
    for ref text in renamed.descriptions:
        text = text.replace(name, to)
    return renamed^


struct Enemy(Copyable, Equatable, Hashable, Movable):
    var health: Int
    var speed: Int


struct EnemyWithAField(Copyable, Equatable, Hashable, Movable):
    var health: Int
    var speed: Int
    var armour: Int


struct EnemySwapped(Copyable, Equatable, Hashable, Movable):
    var speed: Int
    var health: Int


struct EnemyRenamed(Copyable, Equatable, Hashable, Movable):
    var life: Int
    var speed: Int


struct EnemyRetyped(Copyable, Equatable, Hashable, Movable):
    var health: Float64
    var speed: Int


def _assert_changed[Held: AnyType, HeldAfter: AnyType](after: String) raises:
    """The layout of `Held`, which reaches `Enemy`, differs from that of
    `HeldAfter`, which reaches the type called `after` in its place, and the
    difference is `Enemy`."""
    var before = _layout_of[Held]()
    var changed = _renamed(_layout_of[HeldAfter](), after, "Enemy")
    assert_equal(before.difference(before), "")
    assert_equal(before.unknown, "")
    assert_true(before.difference(changed).endswith("Enemy"), after)


def test_a_change_to_a_struct_shows() raises -> None:
    _assert_changed[Enemy, EnemyWithAField]("EnemyWithAField")
    _assert_changed[Enemy, EnemySwapped]("EnemySwapped")
    _assert_changed[Enemy, EnemyRenamed]("EnemyRenamed")
    _assert_changed[Enemy, EnemyRetyped]("EnemyRetyped")


def test_a_change_shows_through_every_container() raises -> None:
    comptime After = EnemyWithAField
    comptime name = "EnemyWithAField"
    _assert_changed[List[Enemy], List[After]](name)
    _assert_changed[Optional[Enemy], Optional[After]](name)
    _assert_changed[Array[Enemy, 2], Array[After, 2]](name)
    _assert_changed[Dict[String, Enemy], Dict[String, After]](name)
    _assert_changed[Dict[Enemy, String], Dict[After, String]](name)
    _assert_changed[Set[Enemy], Set[After]](name)
    _assert_changed[Deque[Enemy], Deque[After]](name)
    _assert_changed[ArcPointer[Enemy], ArcPointer[After]](name)
    _assert_changed[OwnedPointer[Enemy], OwnedPointer[After]](name)
    _assert_changed[Tuple[Int, Enemy], Tuple[Int, After]](name)
    _assert_changed[
        List[Dict[Int, Optional[Enemy]]], List[Dict[Int, Optional[After]]]
    ](name)


struct Grid[size: Int](Movable):
    var cells: Array[Int, Self.size]


def test_a_changed_length_shows() raises -> None:
    var before = _layout_of[Array[Int, 3]]()
    var after = _layout_of[Array[Int, 4]]()
    assert_not_equal(before.difference(after), "")
    assert_not_equal(
        _layout_of[Grid[3]]().difference(_layout_of[Grid[4]]()), ""
    )


struct Pair(Movable):
    var pair: Tuple[Int, String]


struct PairSwapped(Movable):
    var pair: Tuple[String, Int]


struct TwoPairs(Movable):
    var first: Tuple[Int, String]
    var second: List[Tuple[Int, Enemy]]


def test_tuples_are_told_apart() raises -> None:
    # Every tuple has the same name to `reflect`.
    var before = _layout_of[Pair]()
    var after = _renamed(_layout_of[PairSwapped](), "PairSwapped", "Pair")
    assert_true(before.difference(after).endswith("Pair"))
    # The second of two is described too.
    var names = _layout_of[TwoPairs]().names.copy()
    assert_true(names[len(names) - 1].endswith("Enemy"))


struct HoldsAPointer(Movable):
    var number: Int
    var address: Pointer[Int, MutUntrackedOrigin]


struct HoldsAFunction(Movable):
    var callback: def() thin -> None


def test_a_type_that_cannot_be_seen_through_is_noted() raises -> None:
    assert_equal(_layout_of[HoldsAPointer]().unknown, "HoldsAPointer.address")
    assert_equal(
        _layout_of[HoldsAFunction]().unknown, "HoldsAFunction.callback"
    )
    assert_equal(
        _layout_of[List[HoldsAPointer]]().unknown, "HoldsAPointer.address"
    )


struct Node(Copyable, Movable):
    var value: Int
    var next: Optional[ArcPointer[Node]]


def test_a_type_that_holds_itself_ends() raises -> None:
    var layout = _layout_of[Node]()
    assert_equal(layout.unknown, "")
    assert_equal(layout.difference(_layout_of[Node]()), "")


struct Typical(Movable):
    """Fields programs commonly keep, of Create's types and Mojo's."""

    var position: Point
    var velocity: Vector
    var color: Color
    var bounds: Rectangle
    var logo: Image
    var font: Font
    var tween: Tween
    var walk: Animator
    var style: Style
    var random: Random
    var ui: UI
    var button: Button
    var audio: Audio
    var sounds: Dict[String, Sound]
    var name: String
    var label: StaticString
    var running: Bool
    var scale: Float32


def test_typical_state_is_described() raises -> None:
    assert_equal(_layout_of[Typical]().unknown, "")


struct Still(Program):
    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        pass


def test_a_program_not_built_for_reloading_passes_no_layout() raises -> None:
    """`pixi run check-reload` checks one that is."""
    assert_true(_Driver.of[Still](host=0).layout is None)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
