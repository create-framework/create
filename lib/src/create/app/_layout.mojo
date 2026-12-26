"""How a program's state is laid out in memory, for a reload to compare.

`create watch` can go on with a running program's state in newly built code
only when both builds lay out every value the state can reach alike:
otherwise the new code would read, and write, the wrong memory. The size of
the program's struct says little, since a field added to an `Enemy` leaves a
`Game` that holds a `List[Enemy]` the same size. So `_layout_of_program[P]`
describes `P` and every type it reaches, by the names, places, sizes, and
types of their fields, and `_Layout.difference` compares two descriptions.

The description is never a guess. A type it can't see through, such as a
`Pointer` or a function, is noted in `unknown`, and state that holds one can't
be shown to match.

**A container's own fields don't show what it holds,** since its elements are
behind a pointer whose type `reflect` can't open. An extension of each
container programs commonly keep gives it `_Holder`, whose method, compiled
where the container's parameters are in scope, describes them.
"""

from std.collections import Deque, Set
from std.iter import downcast
from std.memory import ArcPointer, OwnedPointer
from std.reflection import reflect
from std.sys import size_of

from .program import Program


struct _Layout(Copyable, Movable):
    """The types a program's state reaches, each described once."""

    var names: List[String]
    """The types' names, with their modules and parameters."""
    var descriptions: List[String]
    """What each type of `names` is made of."""
    var unknown: String
    """The first field whose type can't be described, as `Game.callback`;
    empty when every type is."""

    def __init__(out self):
        self.names = List[String]()
        self.descriptions = List[String]()
        self.unknown = ""

    def difference(self, other: Self) -> String:
        """The name of a type that `other` lays out differently, or that only
        one of them reaches; empty when the two are alike. Of several, the
        one found last, which is the innermost: a field added to an `Enemy`
        also moves the fields of a `Game` that holds one."""
        for i in reversed(range(len(self.names))):
            for j in range(len(other.names)):
                if (
                    self.names[i] == other.names[j]
                    and self.descriptions[i] != other.descriptions[j]
                ):
                    return self.names[i]
        for name in self.names:
            if name not in other.names:
                return name
        for name in other.names:
            if name not in self.names:
                return name
        return ""


def _layout_of_program[P: Program]() -> _Layout:
    """The layout of `P` and of every type its fields reach."""
    var layout = _Layout()
    _ = _describe[P](layout, String(reflect[P].base_name()))
    return layout^


trait _Holder:
    """A container that describes the types it holds."""

    @staticmethod
    def _describe_held(mut layout: _Layout, field: String) -> String:
        """Add what the container in `field` holds to `layout`, and return
        the held types' texts, as `_describe` does."""
        ...


__extension List(_Holder):
    @staticmethod
    def _describe_held(mut layout: _Layout, field: String) -> String:
        return _describe[Self.T](layout, field)


__extension Optional(_Holder):
    @staticmethod
    def _describe_held(mut layout: _Layout, field: String) -> String:
        return _describe[Self.T](layout, field)


__extension Array(_Holder):
    @staticmethod
    def _describe_held(mut layout: _Layout, field: String) -> String:
        return _describe[Self.T](layout, field)


__extension Dict(_Holder):
    @staticmethod
    def _describe_held(mut layout: _Layout, field: String) -> String:
        var key = _describe[Self.K](layout, field)
        return String(key, ", ", _describe[Self.V](layout, field))


__extension Set(_Holder):
    @staticmethod
    def _describe_held(mut layout: _Layout, field: String) -> String:
        return _describe[Self.T](layout, field)


__extension Deque(_Holder):
    @staticmethod
    def _describe_held(mut layout: _Layout, field: String) -> String:
        return _describe[Self.ElementType](layout, field)


__extension ArcPointer(_Holder):
    @staticmethod
    def _describe_held(mut layout: _Layout, field: String) -> String:
        return _describe[Self.T](layout, field)


__extension OwnedPointer(_Holder):
    @staticmethod
    def _describe_held(mut layout: _Layout, field: String) -> String:
        return _describe[Self.T](layout, field)


__extension Tuple(_Holder):
    @staticmethod
    def _describe_held(mut layout: _Layout, field: String) -> String:
        var held = String()
        comptime for i in range(Self.__len__()):
            held += _describe[Self.Ts[i]](layout, field) + ", "
        return held^


def _describe[T: AnyType](mut layout: _Layout, field: String) -> String:
    """Add `T`, the type of `field`, and every type it reaches to `layout`,
    and return a text that stands for `T` in a description: its name, or what
    it holds when its name leaves that out."""
    comptime type = reflect[T]
    comptime if not type.is_struct():
        return _note_unknown(layout, field)
    else:
        comptime name = type.name()
        comptime if conforms_to(T, _Holder):
            # `reflect` can't write a `Tuple`'s types, so different tuples,
            # and different lists of them, have one name.
            comptime if "<unprintable>" in name:
                var held = downcast[T, _Holder]._describe_held(layout, field)
                return String(type.base_name(), size_of[T](), "[", held, "]")
            else:
                if name not in layout.names:
                    # Its layout follows from its name and what it holds.
                    _ = _add(layout, name, "")
                    _ = downcast[T, _Holder]._describe_held(layout, field)
                return String(name)
        elif "<unprintable>" in name:
            return _note_unknown(layout, field)
        elif _is_fixed(name):
            if name not in layout.names:
                _ = _add(layout, name, String(size_of[T]()))
            return String(name)
        elif name.startswith("std."):
            # One of the standard library's with parameters and no extension
            # above, such as a `Pointer` or a `Variant`.
            return _note_unknown(layout, field)
        else:
            if name in layout.names:
                return String(name)
            # Added before its fields are described, so a type that holds
            # itself, such as a tree's node with a list of nodes, ends.
            var at = _add(layout, name, "")
            comptime names = type.field_names()
            comptime types = type.field_types()
            var description = String(size_of[T]())
            comptime for i in range(type.field_count()):
                comptime field_name = names[i]
                comptime offset: Int = type.field_offset[index=i]()
                var held = _describe[types[i]](
                    layout, String(type.base_name(), ".", field_name)
                )
                description += String(" ", field_name, "@", offset, ":", held)
            layout.descriptions[at] = description^
            return String(name)


def _add(
    mut layout: _Layout, name: StaticString, var description: String
) -> Int:
    """Add a type to `layout`, and return its place in the lists."""
    layout.names.append(String(name))
    layout.descriptions.append(description^)
    return len(layout.names) - 1


def _note_unknown(mut layout: _Layout, field: String) -> String:
    """Note that the type of `field` can't be described, and return the text
    for it."""
    if not layout.unknown:
        layout.unknown = field
    return "?"


def _is_fixed(name: StaticString) -> Bool:
    """Whether the type called `name` is laid out alike in every build of a
    program: a number, a string, or one of Create's or the standard library's
    without parameters, which only installing another version changes. What a
    `StaticString` points at doesn't move, so its layout is all that counts."""
    if name.startswith("SIMD[") or name.startswith(
        "std.collections.string.string_span.StringSpan["
    ):
        return True
    return "[" not in name and (
        "." not in name or name.startswith("std.") or name.startswith("create.")
    )
