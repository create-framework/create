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

    Some actions are built in, and the run acts on them itself:
    `FULLSCREEN` and `QUIT`. They are ordinary actions in player 0's
    `ActionMap`, so a program rebinds or unbinds them with the same calls,
    and reads them as it reads its own.
    """

    var name: String
    """The action's name, as it was given."""

    comptime FULLSCREEN = Action("fullscreen")
    """Switches between a window and the full screen: from `WINDOWED`,
    `MAXIMIZED` or `BORDERLESS` to `FULLSCREEN`, and back to the mode it
    was in. Bound to F11 and Alt+Enter in player 0's actions. The run acts
    on it from any player's actions after `update` returns, unless text is
    being typed or a `UI` used the key."""

    comptime QUIT = Action("quit")
    """Quits the run, as `context.quit()` does. Bound to nothing until the
    program binds it, such as to Escape:
    `context.actions().bind(Action.QUIT, Key.ESCAPE)`. The run acts on it
    from any player's actions after `update` returns, unless text is being
    typed or a `UI` used the key."""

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

    def _is_built_in(self) -> Bool:
        """Whether it is one of the built-in actions."""
        return self == Action.FULLSCREEN or self == Action.QUIT
