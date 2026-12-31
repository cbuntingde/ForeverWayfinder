r"""Run the real Lua 5.1 C runtime on Windows when its CLI cannot launch.

Usage: python tests/lua51-windows.py --dll C:\path\to\lua5.1.dll
Only use an installed, trusted Lua 5.1 DLL matching Python's architecture.
Each suite runs in a separate process because Lua tests call os.exit().
"""
import argparse
import ctypes
import os
from pathlib import Path
import subprocess
import sys


def worker(dll: Path, script: str, args: list[str]) -> int:
    with os.add_dll_directory(str(dll.parent)):
        lua = ctypes.CDLL(str(dll))
        ptr = ctypes.c_void_p
        cstr = ctypes.c_char_p
        integer = ctypes.c_int

        def bind(name, result, *params):
            fn = getattr(lua, name)
            fn.restype = result
            fn.argtypes = params
            return fn

        new = bind("luaL_newstate", ptr)
        close = bind("lua_close", None, ptr)
        openlibs = bind("luaL_openlibs", None, ptr)
        loadfile = bind("luaL_loadfile", integer, ptr, cstr)
        pcall = bind("lua_pcall", integer, ptr, integer, integer, integer)
        getfield = bind("lua_getfield", None, ptr, integer, cstr)
        setfield = bind("lua_setfield", None, ptr, integer, cstr)
        string = bind("lua_tolstring", cstr, ptr, integer, ptr)
        settop = bind("lua_settop", None, ptr, integer)
        table = bind("lua_createtable", None, ptr, integer, integer)
        push = bind("lua_pushstring", cstr, ptr, cstr)
        rawset = bind("lua_rawseti", None, ptr, integer, integer)
        globals_index = -10002  # LUA_GLOBALSINDEX in Lua 5.1

        state = new()
        if not state:
            raise RuntimeError("Unable to allocate a Lua state")
        try:
            openlibs(state)
            getfield(state, globals_index, b"_VERSION")
            version = string(state, -1, None)
            if version != b"Lua 5.1":
                raise RuntimeError(f"Expected Lua 5.1, got {version!r}")
            settop(state, 0)
            if script == "--syntax":
                files = sorted(Path(".").glob("*.lua")) + sorted(Path("tests").glob("*.lua"))
                for path in files:
                    if loadfile(state, os.fsencode(path)):
                        print(string(state, -1, None), file=sys.stderr)
                        return 1
                    settop(state, 0)
                print(f"Lua 5.1 syntax: {len(files)} files passed", flush=True)
                return 0
            table(state, len(args) + 1, 0)
            for index, value in enumerate([script, *args]):
                push(state, os.fsencode(value))
                rawset(state, -2, index)
            setfield(state, globals_index, b"arg")
            if loadfile(state, os.fsencode(script)) or pcall(state, 0, 0, 0):
                print(string(state, -1, None), file=sys.stderr)
                return 1
            return 0
        finally:
            close(state)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dll", required=True, type=Path, help="Trusted Lua 5.1 DLL")
    parser.add_argument("--worker", nargs=argparse.REMAINDER, help=argparse.SUPPRESS)
    args = parser.parse_args()
    dll = args.dll.resolve(strict=True)
    if args.worker is not None:
        return worker(dll, args.worker[0], args.worker[1:])
    suites = [
        ["--syntax"],
        ["tests/manifest.lua"],
        ["tests/run.lua"],
        ["tests/scan.lua"],
        ["tests/lifecycle.lua"],
        *[["tests/ui-smoke.lua", mode] for mode in ("full", "noatlas", "bare")],
    ]
    for suite in suites:
        result = subprocess.run(
            [sys.executable, __file__, "--dll", str(dll), "--worker", *suite],
            check=False,
        )
        if result.returncode:
            print(f"Failed: {suite} (exit {result.returncode})", file=sys.stderr)
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
