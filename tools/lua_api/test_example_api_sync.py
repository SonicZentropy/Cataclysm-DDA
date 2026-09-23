"""Keep example and template Lua in sync with the LuaLS declarations.

The declarations in ``data/lua/types/boyd_platform_v1.d.lua`` are authoritative
for the Lua runtime contract.  This gate resolves the ``boyd.*`` and ``mod:*``
names used by the shipped example and templates against that contract so a
renamed or removed namespace cannot ship as a broken example.
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path


REPOSITORY_ROOT = Path(__file__).resolve().parents[2]
DECLARATIONS = REPOSITORY_ROOT / "data/lua/types/boyd_platform_v1.d.lua"
SDK_HEADER = REPOSITORY_ROOT / "src/lua_platform_sdk.h"
EXAMPLE_ROOTS = (
    REPOSITORY_ROOT / "data/mods/Lua_Example_Mod",
    REPOSITORY_ROOT / "data/lua/templates",
)

FIELD_PATTERN = re.compile(r"^---@field\s+(\w+)", re.MULTILINE)
SDK_BUILDER_PATTERN = re.compile(r"(\w+)\s*=\s*\"\w+\"")
SDK_METHOD_PATTERN = re.compile(r"function mod:(\w+)\s*\(")


def class_block(text: str, name: str) -> str:
    match = re.search(
        rf"^---@class {re.escape(name)}\b.*?(?=^---@class |\Z)",
        text,
        re.MULTILINE | re.DOTALL,
    )
    return match.group(0) if match else ""


class ExampleApiSyncTest(unittest.TestCase):
    def setUp(self) -> None:
        self.declarations = DECLARATIONS.read_text(encoding="utf-8")

    def lua_files(self) -> list[Path]:
        files: list[Path] = []
        for root in EXAMPLE_ROOTS:
            files.extend(sorted(root.rglob("*.lua")))
        return files

    def collect(self, pattern: str) -> set[str]:
        used: set[str] = set()
        for path in self.lua_files():
            used |= set(re.findall(pattern, path.read_text(encoding="utf-8")))
        return used

    def test_service_namespaces_are_declared(self) -> None:
        fields = set(
            FIELD_PATTERN.findall(
                class_block(self.declarations, "BoydPlatformServices")
            )
        )
        used = self.collect(r"\bboyd\.services\.(\w+)")
        # boyd.services.message is a function, not a namespace.
        used.discard("message")
        self.assertEqual(
            sorted(used - fields),
            [],
            "example/template Lua uses undeclared services namespaces",
        )

    def test_mod_shorthands_are_declared(self) -> None:
        block = class_block(self.declarations, "BoydPlatformMod")
        known = set(FIELD_PATTERN.findall(block))
        known |= set(re.findall(r"^function BoydPlatformMod:(\w+)", block, re.MULTILINE))
        used = self.collect(r"\bmod:(\w+)")
        self.assertEqual(
            sorted(used - known),
            [],
            "example/template Lua uses undeclared mod shorthands",
        )

    def test_service_field_types_are_declared(self) -> None:
        declared = set(re.findall(r"^---@class\s+(\w+)", self.declarations, re.MULTILINE))
        referenced = set(
            re.findall(
                r"^---@field\s+\w+\s+(\w+)",
                class_block(self.declarations, "BoydPlatformServices"),
                re.MULTILINE,
            )
        )
        self.assertEqual(
            sorted(referenced - declared),
            [],
            "BoydPlatformServices references undeclared classes",
        )

    def test_top_level_boyd_fields_are_declared(self) -> None:
        fields = set(
            FIELD_PATTERN.findall(class_block(self.declarations, "BoydPlatformV1"))
        )
        used = {
            name
            for name in self.collect(r"\bboyd\.(\w+)")
            if name[:1].islower()
        }
        self.assertEqual(
            sorted(used - fields),
            [],
            "example/template Lua uses undeclared boyd fields",
        )

    def test_boyd_mod_declaration_matches_sdk(self) -> None:
        sdk = SDK_HEADER.read_text(encoding="utf-8")
        builders = re.search(r"local builders = \{(.*?)\n\}", sdk, re.DOTALL)
        self.assertIsNotNone(builders, "SDK builders table is missing")
        builder_names = set(SDK_BUILDER_PATTERN.findall(builders.group(1)))
        method_names = set(SDK_METHOD_PATTERN.findall(sdk))
        self.assertGreater(len(builder_names), 0)
        self.assertGreater(len(method_names), 0)

        block = class_block(self.declarations, "BoydPlatformMod")
        fields = set(FIELD_PATTERN.findall(block))
        methods = set(re.findall(r"^function BoydPlatformMod:(\w+)", block, re.MULTILINE))

        self.assertEqual(
            sorted(builder_names - fields),
            [],
            "SDK mod:<builder>() shorthands missing from BoydPlatformMod",
        )
        self.assertEqual(
            sorted(method_names - methods),
            [],
            "SDK mod:<method>() methods missing from BoydPlatformMod",
        )


if __name__ == "__main__":
    unittest.main()
