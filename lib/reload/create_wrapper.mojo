# What `create watch` builds a project as, in place of its main.mojo: a shared
# library that create_launcher.mojo opens and runs. Build it with the project's
# folder on the import path:
#
#   mojo build --emit shared-lib -I <project> create_wrapper.mojo -o <library>
#
# A module beside this file is found before the project's, so the files here
# are named `create_…`, which a project's own modules are not.

from create._native import at

from main import main


@export
def create_program_main(error: Int) abi("C") -> Bool:
    """Run the project's `main`. An error can't unwind through C, so its
    message is written into the `String` at `error`."""
    # A `main` that isn't marked `raises` is run as one that is.
    var program: def() raises thin -> None = main
    try:
        program()
        return True
    except e:
        at[String](error) = String(e)
        return False
