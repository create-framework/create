# What differs between the builds of the program: lib/scripts/check_reload.sh
# writes one of these for each.

comptime BUILD = "first"
comptime SLOTS = 2


struct Ball(Copyable, Movable):
    var name: String

    def __init__(out self):
        self.name = ""
