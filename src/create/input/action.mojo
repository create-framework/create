struct Action(Copyable, Equatable, ImplicitlyCopyable, Movable, Writable):
    """A name for something the player does, such as "jump", which keys and
    buttons are bound to with `context.actions().bind`.

    A string literal converts to an `Action`, so `bind("jump", Key.SPACE)`
    and `just_pressed("jump")` need no constructor. A name kept in a
    constant is checked when the program is compiled, where a mistyped
    string is only caught when it is read:

    ```mojo
    comptime JUMP = Action("jump")
    ```
    """

    var name: String
    """The action's name, as it was given."""

    @implicit
    def __init__(out self, name: StringLiteral):
        """The action named `name`."""
        self.name = name

    def __init__(out self, name: String):
        """The action named `name`, such as one read from a settings file."""
        self.name = name

    def __eq__(self, other: Action) -> Bool:
        return self.name == other.name

    def __ne__(self, other: Action) -> Bool:
        return self.name != other.name

    def write_to[W: Writer](self, mut writer: W):
        writer.write('Action("', self.name, '")')
