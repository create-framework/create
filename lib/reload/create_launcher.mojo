# The program `create watch` starts to run a project it reloads: it runs each
# build of the project, a library made from create_wrapper.mojo, in one process
# (see lib/src/create/app/_launcher.mojo). It takes no arguments of its own,
# since the project's program reads its command line.

from create.app._launcher import launch


def main() raises:
    launch()
