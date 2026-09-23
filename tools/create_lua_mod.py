#!/usr/bin/env python3
"""Create a manifest-free Lua-first Mod with optional editor metadata."""

from __future__ import annotations

import argparse
import shutil
import tempfile
from pathlib import Path

from lua_api.mod_sdk import DEFAULT_DECLARATIONS, write_editor_files


REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
TEMPLATE_ROOT = REPOSITORY_ROOT / "data" / "lua" / "templates"
MOD_ID_TOKEN = "__BOYD_LUA_FIRST_MOD_ID__"


def normalized_mod_id(target: Path) -> str:
    candidate = target.name
    if (
        not candidate or
        "#" in candidate or
        any(character.isspace() for character in candidate)
    ):
        raise ValueError(
            "target directory name becomes the Mod id and must be non-empty "
            "without '#'/whitespace"
        )
    return candidate


def lua_quote(value: str) -> str:
    escaped = (
        value.replace("\\", "\\\\")
        .replace("\n", "\\n")
        .replace("\r", "\\r")
        .replace("\t", "\\t")
        .replace('"', '\\"')
    )
    return f'"{escaped}"'


def render_template_file(source: Path, destination: Path, mod_id: str) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    if source.suffix in {".lua", ".md"}:
        contents = source.read_text(encoding="utf-8")
        destination.write_text(
            contents.replace(MOD_ID_TOKEN, lua_quote(mod_id)),
            encoding="utf-8",
        )
    else:
        shutil.copyfile(source, destination)


def render_mod_definition(
    mod_id: str,
    *,
    name: str | None = None,
    version: str | None = None,
    authors: list[str] | None = None,
    description: str | None = None,
    dependencies: list[str] | None = None,
) -> str:
    """Render the optional root mod.lua metadata module for a scaffolded Mod."""
    lines = [
        'local boyd = require("boyd")',
        "",
        "return boyd.ModDefinition {",
        f"    id = {lua_quote(mod_id)},",
        f"    name = {lua_quote(name or mod_id)},",
    ]
    if version:
        lines.append(f"    version = {lua_quote(version)},")
    if authors:
        joined = ", ".join(lua_quote(author) for author in authors)
        lines.append(f"    authors = {{ {joined} }},")
    if description:
        lines.append(f"    description = {lua_quote(description)},")
    if dependencies:
        joined = ", ".join(lua_quote(dependency) for dependency in dependencies)
        lines.append(f"    dependencies = {{ {joined} }},")
    lines.append("}")
    return "\n".join(lines) + "\n"


def _install_staged_directory(staging: Path, target: Path) -> None:
    staging.replace(target)


def create_mod(
    target: Path, template: str, *, editor: bool = True,
    declarations: Path = DEFAULT_DECLARATIONS,
    metadata: bool = True,
    name: str | None = None,
    version: str | None = None,
    authors: list[str] | None = None,
    description: str | None = None,
    dependencies: list[str] | None = None,
) -> None:
    source = TEMPLATE_ROOT / template
    if not source.is_dir():
        raise ValueError(f"unknown Lua-first template: {template}")
    mod_id = normalized_mod_id(target)
    if target.is_symlink():
        raise FileExistsError(f"target must not be a symbolic link: {target}")
    had_empty_target = target.exists()
    target_identity: tuple[int, int] | None = None
    if had_empty_target:
        if not target.is_dir():
            raise FileExistsError(f"target is not a directory: {target}")
        if any(target.iterdir()):
            raise FileExistsError(f"target directory is not empty: {target}")
        target_stat = target.stat()
        target_identity = (target_stat.st_dev, target_stat.st_ino)
    target.parent.mkdir(parents=True, exist_ok=True)
    staging = Path(
        tempfile.mkdtemp(
            prefix=f".{target.name}.lua-first-", dir=target.parent
        )
    )
    try:
        for entry in sorted(source.rglob("*")):
            relative = entry.relative_to(source)
            destination = staging / relative
            if entry.is_dir():
                destination.mkdir(parents=True, exist_ok=True)
            elif entry.is_file():
                render_template_file(entry, destination, mod_id)
            else:
                raise ValueError(f"unsupported template entry: {entry}")
        if metadata and not (staging / "mod.lua").exists():
            (staging / "mod.lua").write_text(
                render_mod_definition(
                    mod_id,
                    name=name,
                    version=version,
                    authors=authors,
                    description=description,
                    dependencies=(
                        dependencies if dependencies is not None else ["dda"]
                    ),
                ),
                encoding="utf-8",
            )
        if editor:
            write_editor_files(staging, declarations)
        removed_empty_target = False
        if target.exists() or target.is_symlink():
            if target.is_symlink() or not had_empty_target:
                raise FileExistsError(
                    "target appeared while the scaffold was being prepared: "
                    f"{target}"
                )
            current_stat = target.stat()
            if (current_stat.st_dev, current_stat.st_ino) != target_identity:
                raise FileExistsError(
                    "target changed while the scaffold was being prepared: "
                    f"{target}"
                )
            # The target was proven empty above.  If an author or another
            # process adds a file meanwhile, rmdir fails and preserves it.
            target.rmdir()
            removed_empty_target = True
        try:
            _install_staged_directory(staging, target)
        except Exception:
            # Preserve the caller's pre-existing empty directory when the
            # final same-filesystem installation itself fails.  Never replace
            # a path concurrently recreated by somebody else.
            if (
                had_empty_target and
                removed_empty_target and
                not target.exists() and
                not target.is_symlink()
            ):
                target.mkdir()
            raise
    except Exception:
        shutil.rmtree(staging, ignore_errors=True)
        raise


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Create a manifest-free Lua-first Platform Mod"
    )
    parser.add_argument("target", type=Path)
    parser.add_argument(
        "--template", choices=("minimal", "complete"), default="minimal"
    )
    parser.add_argument(
        "--no-editor", action="store_true",
        help="create runtime files only, without the optional LuaLS SDK",
    )
    parser.add_argument(
        "--declarations", type=Path, default=DEFAULT_DECLARATIONS,
        help="LuaLS declaration file from the target BOYD checkout or release",
    )
    parser.add_argument(
        "--no-metadata", action="store_true",
        help="do not emit the optional root mod.lua metadata module",
    )
    parser.add_argument(
        "--name", default=None,
        help="Mod display name (default: the target directory name)",
    )
    parser.add_argument("--version", default=None, help="Mod version string")
    parser.add_argument(
        "--author", action="append", dest="authors", default=None,
        help="Mod author; repeat for multiple authors",
    )
    parser.add_argument("--description", default=None, help="Mod description")
    parser.add_argument(
        "--dependency", action="append", dest="dependencies", default=None,
        help="Mod dependency id; repeat for multiple (default: dda)",
    )
    args = parser.parse_args()
    try:
        create_mod(
            args.target, args.template,
            editor=not args.no_editor,
            declarations=args.declarations,
            metadata=not args.no_metadata,
            name=args.name,
            version=args.version,
            authors=args.authors,
            description=args.description,
            dependencies=args.dependencies,
        )
    except (FileExistsError, OSError, ValueError) as error:
        parser.error(str(error))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
