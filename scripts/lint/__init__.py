"""Create's lint: checks the conventions the contributing guides describe.

Each rule checks one convention and names the section of the guide that
states it. `pixi run lint` checks the whole tree, `pixi run lint --staged`
the files staged for a commit, and `pixi run lint --list` lists the rules.
See `__main__.py` for how a run works, and `rules/` for the rules.
"""
