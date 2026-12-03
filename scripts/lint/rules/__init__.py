"""Every rule, gathered from the modules in this folder. A module adds a rule
by decorating its check with `@rule(...)`; importing it below registers it."""

from scripts.lint.core import Rule

RULES: list = []
# The rules that read `mojo doc`'s JSON, run by `pixi run lint --api FILE`.
API_RULES: list = []


def rule(name: str, summary: str, doc: str):
    """Registers the decorated function as the check of a rule. The function
    takes the list of files and yields a `Failure` for each break."""

    def register(check):
        RULES.append(Rule(name, summary, doc, check))
        return check

    return register


def api_rule(name: str, summary: str, doc: str):
    """Registers the decorated function as the check of a rule over the
    public API. The function takes an `Api` and yields a `Failure` for each
    break."""

    def register(check):
        API_RULES.append(Rule(name, summary, doc, check))
        return check

    return register


from scripts.lint.rules import api, coverage, docs, examples, failures, files, layering, patterns, surface, tests  # noqa: E402,F401
