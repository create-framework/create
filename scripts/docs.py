"""Generates the API reference into docs/reference, and stages the
documentation site's pages for Zensical, in build/docs/pages.

    pixi run reference     -> generate docs/reference only
    pixi run docs          -> generate, stage, then build the site into
                              build/docs/site
    pixi run docs-serve    -> generate, stage, then serve it with live reload

Nothing here is written by hand twice: the pages are this repo's own.

- docs/reference is the API reference, rendered from `mojo doc`'s JSON and
  committed, so it reads on GitHub too; CI fails when it differs from a fresh
  one. Each subpackage is a folder whose README.md lists exactly what its
  __init__.mojo imports, since that is the public surface (lib/ARCHITECTURE.md):
  grouped into types, traits, functions, and constants, each in the order it
  is imported. A type, trait, or function has a page of its own, linked from
  the list; a constant is documented on the package's page. A type's members
  are grouped in turn: constants, fields, constructors (`__init__` and the
  static methods returning `Self`), methods, and special methods (the other
  dunders).
- The site's index.md is the README, without the logo and title it opens
  with, which the site's header shows, and with a heading in place of the
  divider under its note; guide/ is docs/guide and reference/
  is docs/reference, each folder's README.md its index.md.

The reference's pages are generated, so its navigation is too: the site's
config is zensical.toml with the reference added to its nav, written to
build/docs/zensical.toml, which the docs tasks build from.

A link in the README or the guide is written for GitHub, relative to the
file. Rewritten for the site: one to another staged page stays relative; one
to an image is copied in at its repo path; anything else (an example, a
source file, CONTRIBUTING.md) points at GitHub, at the commit being built.
"""

import json
import os
import re
import shutil
import subprocess
import sys
import tomllib
from pathlib import Path

import tomli_w

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "build" / "docs"
PAGES = OUT / "pages"
REFERENCE = ROOT / "docs" / "reference"
GITHUB = "https://github.com/create-framework/create"
IMAGES = {".png", ".gif", ".jpg", ".jpeg", ".svg", ".webp"}

# Methods every value type has, which say nothing about this one: its
# traits list says it is copyable, movable, and printable.
BOILERPLATE = {
    "__copyinit__",
    "__moveinit__",
    "__del__",
    "__deinit__",
    "copy",
    "write_to",
    "write_repr_to",
}

# How the reference groups a package's names, by `mojo doc`'s kind, in
# this order: the index lists them so, and each package's page puts them
# under these headings, with each table's column named in the singular.
KIND_GROUPS = {
    "struct": ("Types", "Type"),
    "trait": ("Traits", "Trait"),
    "function": ("Functions", "Function"),
    "alias": ("Constants", "Constant"),
}


def main() -> None:
    packages = write_reference()
    if sys.argv[1:] == ["--reference"]:
        return
    commit = os.environ.get("GITHUB_SHA") or git("rev-parse", "HEAD")
    shutil.rmtree(PAGES, ignore_errors=True)
    PAGES.mkdir(parents=True)

    staged = {"README.md": "index.md"}
    for folder in ("guide", "reference"):
        for page in sorted((ROOT / "docs" / folder).rglob("*.md")):
            path = page.relative_to(ROOT / "docs")
            if page.name == "README.md":
                path = path.with_name("index.md")
            staged[str(page.relative_to(ROOT))] = str(path)
    for source, target in staged.items():
        text = (ROOT / source).read_text()
        if source == "README.md":
            text = without_banner(text)
        write(PAGES / target, Links(source, target, staged, commit).rewrite(text))

    nav = [staged["docs/reference/README.md"]]
    for name, pages in packages:
        paths = [staged[f"docs/reference/{p}"] for p in pages]
        nav.append({f"create.{name}": paths})
    write_config(nav)


def without_banner(readme: str) -> str:
    """Returns the README as the site's home page. The centred logo and
    title it opens with give way to a title only screen readers see, since
    the site's header shows both, and without a title of its own the page
    would get its nav entry's in large type. The divider under the note that
    follows them gives way to a heading, which also heads the page's "On
    this page"."""
    text, found = re.subn(
        r"\A<p align=\"center\">.*?</h1>\n(\n> [^\n]*\n)\n---\n",
        r'<h1 class="md-visually-hidden">Create</h1>\n\1\n## What is Create?\n',
        readme,
        flags=re.S,
    )
    if not found:
        sys.exit("scripts/docs.py: the README no longer opens with its banner")
    return text


def write_reference() -> list:
    """Writes the API reference into docs/reference, afresh, and returns
    each package's name and pages, relative to it, in the order the root
    imports them."""
    doc = run_mojo_doc()
    packages = {p["name"]: p for p in doc["decl"]["packages"]}
    order = re.findall(
        r"^from create\.(\w+) import \*",
        (ROOT / "lib/src/create/__init__.mojo").read_text(),
        re.M,
    )
    shutil.rmtree(REFERENCE, ignore_errors=True)
    index = ["# API reference\n", summary_and_description(doc["decl"])]
    written = []
    traits = {
        trait["name"]: trait
        for package in packages.values()
        for module in package["modules"]
        for trait in module.get("traits", [])
        if not trait["name"].startswith("_")
    }
    for name in order:
        package = Package(name, packages[name], traits)
        pages = package.render()
        for path, text in pages.items():
            write(REFERENCE / path, text)
        written.append((name, list(pages)))
        index.append(package.index_entry())
    write(REFERENCE / "README.md", "\n".join(index))
    return written


def git(*args: str) -> str:
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True).strip()


def write(target: Path, text: str) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text.rstrip() + "\n")


def write_config(reference: list) -> None:
    """The site's config: zensical.toml with the reference's pages added to
    its nav, its paths made relative to where the copy is written."""
    config = tomllib.loads((ROOT / "zensical.toml").read_text())
    project = config["project"]
    copy_look(project, PAGES)
    for key in ("docs_dir", "site_dir"):
        project[key] = os.path.relpath(ROOT / project[key], OUT)
    project["nav"].append({"API reference": reference})
    (OUT / "zensical.toml").write_text(tomli_w.dumps(config))


def copy_look(project: dict, pages: Path) -> None:
    """Copies the files of this checkout that the config's project names
    into the pages, at their repo paths, as a page's image is, since no page
    links them: the theme's logo and favicon, the extra stylesheets and
    scripts, and each file a stylesheet names with url(), relative to the
    stylesheet. scripts/docs_site.py copies them into every version it
    builds, so each wears this checkout's look."""
    theme = project["theme"]
    paths = [
        theme["logo"],
        theme["favicon"],
        *project["extra_css"],
        *project["extra_javascript"],
    ]
    for stylesheet in project["extra_css"]:
        folder = (ROOT / stylesheet).parent
        for url in CSS_URL.findall((ROOT / stylesheet).read_text()):
            paths.append((folder / url).resolve().relative_to(ROOT))
    for path in paths:
        (pages / path).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / path, pages / path)


def run_mojo_doc() -> dict:
    output = OUT / "api.json"
    OUT.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        ["mojo", "doc", "lib/src/create", "-o", str(output)], cwd=ROOT, check=True
    )
    doc = with_named_precisions(json.loads(output.read_text()))
    output.write_text(json.dumps(doc))
    return doc


# The parameter that sends a call fitting both overloads to the one without it
# (see lib/src/create/math/functions.mojo and lib/src/create/color/color.mojo),
# which a program never gives.
TIE_BREAK = re.compile(r"\[_(?:float32|number): Bool = True\]")

# A colour's channel in a constant, `Color(_Byte(255))`, written `Color(255)`.
BYTE = re.compile(r"\b_Byte\((\d+)\)")

# A default `mojo doc` writes as the conversion a call makes from it:
# `fps: Number = Number(12)`, declared as `fps: Number = 12`.
CONVERTED_DEFAULT = re.compile(r"(: ((?:Optional)?Number(?:32)?) = )\2\(([^(),]*)\)")

# A name for one precision of a type generic over it, `PointOf[.float64]`.
PRECISION = re.compile(r"(\w+Of)\[\.(float64|float32)\]")


def with_named_precisions(doc: dict) -> dict:
    """The JSON with each type that is generic over its precision under the
    names a program writes. `Point` is `PointOf[.float64]`, so `PointOf` is
    documented as `Point`, a `Float64` type like any other, and `Point32` as a
    type of its own, whose page says it does the same in `Float32`. Every
    signature is written with those names too. A struct keeps the name it has
    in the source as `sourceName`, which the lint finds its line by."""
    modules = [m for p in doc["decl"]["packages"] for m in p["modules"]]
    names = {}
    for module in modules:
        for alias in module.get("aliases", []):
            if match := PRECISION.fullmatch(alias["value"]):
                names[match.groups()] = alias["name"]
    generics = {generic for generic, _ in names}

    def named(text: str) -> str:
        text = PRECISION.sub(lambda m: names.get(m.groups(), m.group()), text)
        text = BYTE.sub(r"\1", TIE_BREAK.sub("", text))
        # A default value leaves the precision out: `PointOf(NumberOf(0), …)`.
        for generic in generics:
            text = text.replace(f"{generic}(", f"{names[generic, 'float64']}(")
        return CONVERTED_DEFAULT.sub(r"\1\3", text)

    def in_float64(text: str) -> str:
        """Text from inside a generic type, as its `Float64` form reads."""
        text = text.replace("[other: DType, //]", "")
        text = text.replace("Scalar[dtype]", "Float64")
        for generic in generics:
            text = text.replace(f"{generic}[dtype]", names[generic, "float64"])
            text = text.replace(f"{generic}[other]", names[generic, "float32"])
        return text

    for module in modules:
        structs, traits = [], {}
        for struct in module.get("structs", []):
            generic = struct["name"]
            if generic not in generics:
                structs.append(struct)
                continue
            for function in struct["functions"]:
                # An overload only the `Float32` form has says so.
                function["overloads"] = [
                    overload
                    for overload in function["overloads"]
                    if "where (dtype == DType.float32)" not in overload["signature"]
                ]
            struct = rewritten(struct, in_float64)
            name = names[generic, "float64"]
            struct |= {"name": name, "sourceName": generic, "parameters": []}
            struct["signature"] = f"struct {name}"
            traits[generic] = struct["parentTraits"]
            structs.append(struct)
        aliases = []
        for alias in module.get("aliases", []):
            match = PRECISION.fullmatch(alias["value"])
            if not match:
                aliases.append(alias)
            elif match.group(2) == "float32":
                shared = {"parentTraits": traits[match.group(1)]}
                structs.append(alias | {"kind": "struct"} | shared)
        module["structs"], module["aliases"] = structs, aliases
    return rewritten(doc, named)


def rewritten(value, change):
    """`value`, from `mojo doc`'s JSON, with `change` made to every string."""
    if isinstance(value, str):
        return change(value)
    if isinstance(value, list):
        return [rewritten(item, change) for item in value]
    if isinstance(value, dict):
        return {key: rewritten(item, change) for key, item in value.items()}
    return value


# Links -----------------------------------------------------------------------

# A file a stylesheet names, as url("...").
CSS_URL = re.compile(r"""url\("([^"]+)"\)""")

# A Markdown link or image target, and an HTML src/href attribute.
MARKDOWN_LINK = re.compile(r"(\]\()([^)\s]+)(\))")
HTML_LINK = re.compile(r"""((?:src|href)=")([^"]+)(")""")
FENCE = re.compile(r"^\s*(```|~~~)")
INLINE_CODE = re.compile(r"(`+).+?\1")


class Links:
    def __init__(self, source: str, target: str, staged: dict, commit: str):
        self.source = source
        self.target = target
        self.staged = staged
        self.commit = commit

    def rewrite(self, text: str) -> str:
        lines = []
        in_fence = False
        for line in text.split("\n"):
            if FENCE.match(line):
                in_fence = not in_fence
            elif not in_fence:
                line = self.rewrite_line(line)
            lines.append(line)
        return "\n".join(lines)

    def rewrite_line(self, line: str) -> str:
        # Code spans are left as written: `canvas.image(...)[0]` is no link.
        out, last = [], 0
        for span in INLINE_CODE.finditer(line):
            out.append(self.rewrite_prose(line[last : span.start()]))
            out.append(span.group(0))
            last = span.end()
        out.append(self.rewrite_prose(line[last:]))
        return "".join(out)

    def rewrite_prose(self, text: str) -> str:
        def replace(match: re.Match) -> str:
            return match.group(1) + self.url(match.group(2)) + match.group(3)

        return HTML_LINK.sub(replace, MARKDOWN_LINK.sub(replace, text))

    def url(self, link: str) -> str:
        if re.match(r"^[a-z]+:|^#", link):
            return link
        path, hash, anchor = link.partition("#")
        fragment = hash + anchor
        repo_path = os.path.normpath(
            os.path.join(os.path.dirname(self.source), path)
        )
        here = os.path.dirname(self.target) or "."
        if repo_path in self.staged:
            return os.path.relpath(self.staged[repo_path], here) + fragment
        source = ROOT / repo_path
        if not source.exists():
            sys.exit(f"{self.source}: link to a missing path: {link}")
        if source.suffix.lower() in IMAGES:
            copy = PAGES / repo_path
            copy.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, copy)
            return os.path.relpath(repo_path, here)
        kind = "tree" if source.is_dir() else "blob"
        return f"{GITHUB}/{kind}/{self.commit}/{repo_path}{fragment}"


# Reference -------------------------------------------------------------------


def summary_and_description(decl: dict) -> str:
    parts = [decl.get("summary", ""), decl.get("description", "")]
    return "\n\n".join(p.strip() for p in parts if p.strip()) + "\n"


def public_names(init: str) -> tuple:
    """The names an __init__.mojo imports from its own modules, and those it
    re-exports from the standard library, each in the order listed."""
    own, std = [], []
    for module, names in re.findall(
        r"^from\s+([.\w]+)\s+import\s+(\([^)]*\)|[^\n]+)", init, re.M
    ):
        for name in re.split(r"[,\s]+", re.sub(r"#.*", "", names.strip("()"))):
            if name and name != "as":
                bucket = own if module.startswith(".") else std
                if name not in bucket:
                    bucket.append(name)
    return own, std


class Package:
    def __init__(self, name: str, decl: dict, traits: dict):
        self.name = name
        self.decl = decl
        self.traits = traits
        init = (ROOT / "lib/src/create" / name / "__init__.mojo").read_text()
        self.names, self.reexports = public_names(init)
        self.declarations = {}
        for module in decl["modules"]:
            for kind in ("structs", "traits", "functions", "aliases"):
                for item in module.get(kind, []):
                    self.declarations[item["name"]] = item
        missing = [n for n in self.names if n not in self.declarations]
        if missing:
            sys.exit(f"create.{name}: no documentation for {missing}")

    def groups(self) -> dict:
        """The package's names grouped by kind, leaving out empty groups;
        each in the order __init__.mojo lists them."""
        groups = {label: [] for label, _ in KIND_GROUPS.values()}
        for name in self.names:
            groups[KIND_GROUPS[self.kind(name)][0]].append(name)
        return {label: names for label, names in groups.items() if names}

    def kind(self, name: str) -> str:
        return self.declarations[name]["kind"]

    def page(self, name: str) -> str:
        """Where a name is documented, relative to the reference: its own
        page, or for a constant, its heading on the package's page."""
        if self.kind(name) == "alias":
            return f"{self.name}/README.md#{name.lower()}"
        return f"{self.name}/{name.lower()}.md"

    def index_entry(self) -> str:
        lines = [
            f"- **{label}:** "
            + ", ".join(f"[`{n}`]({self.page(n)})" for n in names)
            for label, names in self.groups().items()
        ]
        return (
            f"## [`create.{self.name}`]({self.name}/README.md)\n\n"
            f"{summary_and_description(self.decl)}\n" + "\n".join(lines) + "\n"
        )

    def render(self) -> dict:
        """The package's pages by path, relative to the reference: its own
        page first, then one per type, trait, and function, in the order
        __init__.mojo lists them."""
        out = [f"# create.{self.name}\n", summary_and_description(self.decl)]
        pages = {}
        for label, names in self.groups().items():
            out.append(f"## {label}\n")
            if label == "Constants":
                out.extend(render_constant(self.declarations[n]) for n in names)
                continue
            column = KIND_GROUPS[self.kind(names[0])][1]
            out.append(f"| {column} | Description |\n|---|---|")
            for name in names:
                item = self.declarations[name]
                link = os.path.relpath(self.page(name), self.name)
                out.append(f"| [`{name}`]({link}) | {table_cell(summary(item))} |")
                pages[self.page(name)] = render_declaration(item, self.traits)
            out.append("")
        if self.reexports:
            names = ", ".join(f"`{n}`" for n in self.reexports)
            out.append(
                "## From the standard library\n\n"
                f"Re-exported from `std.math`, so a program has them without a "
                f"second import: {names}.\n"
            )
        return {f"{self.name}/README.md": "\n".join(out)} | pages


def summary(item: dict) -> str:
    """A declaration's one-line summary; a function's is the first one its
    public overloads have."""
    if item["kind"] != "function":
        return item.get("summary", "").strip()
    for overload in item["overloads"]:
        text = overload.get("summary", "").strip()
        if text and not is_internal(overload):
            return text
    return ""


def table_cell(text: str) -> str:
    return text.replace("|", "\\|")


# A keyword argument `mojo doc` writes out though it was left unset, such as
# `, font=Optional(None)`, and an optional wrapper round a value that was set.
UNSET_KEYWORD = re.compile(r"\b\w+=Optional\w*\(None\)")
OPTIONAL_WRAPPER = re.compile(r"\bOptional\w*\(([^()]*)\)")


def constant_value(value: str) -> str:
    """A constant's value as a program would write it: `mojo doc` writes a
    `Style` with every part it leaves unset as `Optional(None)`, and every part
    it sets wrapped in its optional type, which buries the parts that matter."""
    value = UNSET_KEYWORD.sub("", value)
    # the separators the removed keywords leave behind
    value = re.sub(r"(, )+", ", ", value)
    value = value.replace("(, ", "(").replace(", )", ")")
    return OPTIONAL_WRAPPER.sub(r"\1", value)


def render_constant(item: dict) -> str:
    """A package's constant, under a heading of its own on the package's
    page."""
    name = item["name"]
    return "\n".join(
        [
            f"### `{name}`\n",
            code(f"comptime {name} = {constant_value(item['value'])}"),
            summary_and_description(item),
        ]
    )


def render_declaration(item: dict, traits: dict) -> str:
    """A type's, trait's, or function's own page."""
    if item["kind"] == "struct":
        item = dict(item, functions=item.get("functions", []) + inherited(item, traits))
    kind = item["kind"]
    name = item["name"]
    out = [f"# {name}\n"]
    if kind == "function":
        out.append(render_overloads(item["overloads"]))
        return "\n".join(out)

    out.append(code(item.get("signature") or f"{kind} {name}"))
    out.append(summary_and_description(item))
    implements = [
        t["name"]
        for t in item.get("parentTraits", [])
        if t["name"] not in ("AnyType", "UnknownDestructibility")
        and not t["name"].startswith("_")
    ]
    if implements:
        out.append("Implements " + ", ".join(f"`{t}`" for t in implements) + ".\n")

    constants = item.get("aliases", [])
    if constants:
        out.append("## Constants\n")
        out.extend(
            # a trait's is left for each type to give, so it has no value
            member_line(
                f"{c['name']} = {constant_value(c['value'])}" if c["value"] else c["name"],
                c,
            )
            for c in constants
        )
        out.append("")
    fields = [f for f in item.get("fields", []) if not f["name"].startswith("_")]
    if fields:
        out.append("## Fields\n")
        out.extend(member_line(f"{f['name']}: {f['type']}", f) for f in fields)
        out.append("")

    groups = member_groups(item)
    for label, functions in groups.items():
        if not functions:
            continue
        out.append(f"## {label}\n")
        for function in functions:
            method = function["name"]
            if method != "__init__":
                out.append(f"### `{method}`\n")
            out.append(render_overloads(function["overloads"]))
    return "\n".join(out)


def inherited(item: dict, traits: dict) -> list:
    """The methods a type takes from a public trait's default bodies rather
    than declaring them itself, such as `Button.is_hovered`, documented as the
    trait documents them: a trait's own parents' first."""
    declared = {f["name"] for f in item.get("functions", [])}
    found = []

    def visit(name: str) -> None:
        trait = traits.get(name)
        if trait is None or name in seen:
            return
        seen.add(name)
        for parent in trait.get("parentTraits", []):
            visit(parent["name"])
        for function in trait.get("functions", []):
            if function["name"] not in declared:
                declared.add(function["name"])
                found.append(function)

    seen: set = set()
    for parent in item.get("parentTraits", []):
        visit(parent["name"])
    return found


def member_groups(item: dict) -> dict:
    """A type's public methods under the headings its page gives them:
    `__init__` and the static factories returning `Self` are constructors,
    the other dunders special methods, and the rest plain methods."""
    groups = {"Constructors": [], "Methods": [], "Special methods": []}
    for function in item.get("functions", []):
        method = function["name"]
        if method in BOILERPLATE:
            continue
        if method.startswith("_") and not method.startswith("__"):
            continue
        if all(is_internal(o) for o in function["overloads"]):
            continue
        if method == "__init__" or is_factory(function):
            groups["Constructors"].append(function)
        elif method.startswith("__"):
            groups["Special methods"].append(function)
        else:
            groups["Methods"].append(function)
    return groups


def is_factory(function: dict) -> bool:
    """A static method that builds the type, such as `Image.load`."""
    return all(
        o.get("isStatic") and o["signature"].rstrip().endswith("-> Self")
        for o in function["overloads"]
    )


def member_line(text: str, item: dict) -> str:
    doc = item.get("summary", "").strip()
    return f"- `{text}`" + (f": {doc}" if doc else "")


def render_overloads(overloads: list) -> str:
    """Overloads documented alike (as a curve's `intersects` are) are shown as one
    block of signatures followed by their shared documentation."""
    out = []
    groups = []
    for overload in overloads:
        if is_internal(overload):
            continue
        check_argument_types(overload)
        key = (overload["summary"], overload["description"])
        if groups and groups[-1][0] == key:
            groups[-1][1].append(overload)
        else:
            groups.append((key, [overload]))
    for _, group in groups:
        out.append(code("\n".join(signature(o) for o in group)))
        first = group[0]
        text = summary_and_description(first).strip()
        if text:
            out.append(text + "\n")
        arguments = [
            a for a in first["args"] if a.get("description", "").strip()
        ]
        if arguments:
            out.append("**Arguments**\n")
            out.extend(
                f"- `{a['name']}`: {a['description'].strip()}" for a in arguments
            )
            out.append("")
        returns = (first.get("returns") or {}).get("doc", "").strip()
        if returns:
            out.append(f"**Returns** {returns}\n")
        if first.get("raisesDoc", "").strip():
            out.append(f"**Raises** {first['raisesDoc'].strip()}\n")
    return "\n".join(out)


def is_internal(overload: dict) -> bool:
    """An internal constructor or method takes only `_`-prefixed keywords
    (lib/ARCHITECTURE.md, "Imports and public surface")."""
    arguments = [a["name"] for a in overload["args"] if a["name"] != "self"]
    return bool(arguments) and all(a.startswith("_") for a in arguments)


def check_argument_types(overload: dict) -> None:
    """Every type a program passes is public, so the reference documents it.
    An internal type may only be returned, as a `with` block's guard is."""
    for argument in overload["args"]:
        if argument["name"] == "self":
            continue
        internal = re.findall(r"(?<![\w.])_[A-Z]\w*", argument.get("type", ""))
        if internal:
            sys.exit(
                f"{overload['signature']}: the argument `{argument['name']}` "
                f"has the internal type `{internal[0]}`. Make the type "
                "public, or the function internal."
            )


def signature(overload: dict, width: int = 88) -> str:
    """The overload as it is declared: `mojo doc`'s signature leaves out
    `raises` and `@staticmethod`. A long one gets an argument per line, as
    `mojo format` would write it."""
    text = overload["signature"]
    start, end = argument_list(text)
    if overload["raises"] and end is not None:
        text = text[: end + 1] + " raises" + text[end + 1 :]
    if len(text) > width and end is not None:
        arguments = split_top_level(text[start + 1 : end])
        text = (
            text[: start + 1]
            + "\n"
            + "".join(f"    {a.strip()},\n" for a in arguments)
            + text[end:]
        )
    if overload["isStatic"]:
        text = "@staticmethod\n" + text
    return text


def argument_list(text: str) -> tuple:
    """Where the argument list's parentheses are, past any `[parameters]`."""
    depth, start = 0, None
    for i, char in enumerate(text):
        if char in "([":
            if depth == 0 and char == "(":
                start = i
            depth += 1
        elif char in ")]":
            depth -= 1
            if depth == 0 and start is not None:
                return start, i
    return None, None


def split_top_level(text: str) -> list:
    parts, depth, current = [], 0, ""
    for char in text:
        if char in "([{":
            depth += 1
        elif char in ")]}":
            depth -= 1
        if char == "," and depth == 0:
            parts.append(current)
            current = ""
        else:
            current += char
    if current.strip():
        parts.append(current)
    return parts


def code(text: str) -> str:
    return f"```mojo\n{text}\n```\n"


if __name__ == "__main__":
    main()
