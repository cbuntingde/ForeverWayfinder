"""Optional offline audit of installed QuestieDB *base* baked NPC/object rows.
Run from the addon root: python tests/audit-installed-base.py
No corrections, localization, or native map conversion are emulated. No data is
written to the repository; a temporary fixture is removed after the run.
"""
import base64
import math
from pathlib import Path
import struct
import subprocess
import tempfile
import zlib

ROOT = Path(__file__).resolve().parent.parent
DB = ROOT.parent / "QuestieDB"


def metadata():
    result = {}
    with (DB / "QuestieDB_Forever.toc").open(encoding="utf-8-sig") as file:
        for line in file:
            if line.startswith("## X-"):
                key, separator, value = line[3:].partition(": ")
                if separator:
                    result[key] = value.strip()
    return result


# Only the definite-length CBOR types used by the baked fixture are supported.
# Reject unknown encodings rather than silently manufacturing data.
def cbor(data):
    pos = 0

    def take(size):
        nonlocal pos
        value = data[pos:pos + size]
        if len(value) != size:
            raise ValueError("Truncated CBOR")
        pos += size
        return value

    def read():
        head = take(1)[0]
        kind, arg = head >> 5, head & 31
        if kind == 7:
            if arg in (20, 21, 22, 23):
                return {20: False, 21: True, 22: None, 23: None}[arg]
            if arg in (25, 26, 27):
                return struct.unpack({25: ">e", 26: ">f", 27: ">d"}[arg], take(2 ** (arg - 24)))[0]
            raise ValueError(f"Unsupported CBOR simple value {arg}")
        if arg > 27:
            raise ValueError(f"Unsupported CBOR length {arg}")
        size = arg if arg < 24 else int.from_bytes(take(2 ** (arg - 24)), "big")
        if kind == 0:
            return size
        if kind == 1:
            return -1 - size
        if kind in (2, 3):
            return take(size).decode("utf-8", errors="replace")
        if kind == 4:
            return [read() for _ in range(size)]
        if kind == 5:
            return {read(): read() for _ in range(size)}
        raise ValueError(f"Unsupported CBOR type {kind}")

    result = read()
    if pos != len(data):
        raise ValueError("Trailing CBOR data")
    return result


def decode(meta, key, compressed=False):
    value = meta.get(key)
    if not value:
        return None
    if value.startswith("~"):
        value = "".join(meta[f"{key}-{i}"] for i in range(1, int(value.strip("~")) + 1))
    raw = base64.b64decode(value, validate=True)
    return cbor(zlib.decompress(raw) if compressed else raw)


def lua(value):
    if value is None:
        return "nil"
    if isinstance(value, bool):
        return str(value).lower()
    if isinstance(value, (int, float)):
        if isinstance(value, float) and not math.isfinite(value):
            return "(0/0)"
        return repr(value)
    if isinstance(value, str):
        return '"' + "".join(chr(x) if 32 <= x < 127 and x not in (34, 92) else f"\\{x:03d}" for x in value.encode("utf-8")) + '"'
    if isinstance(value, list):
        return "{" + ",".join(lua(x) for x in value) + "}"
    return "{" + ",".join(f"[{lua(k)}]={lua(v)}" for k, v in value.items() if v is not None) + "}"


def scalar(meta, key):
    value = decode(meta, key) or {}
    return dict(enumerate(value, 1)) if isinstance(value, list) else value


def main():
    meta = metadata()
    npc_ids = decode(meta, "X-Npc-IDS", True)
    object_ids = decode(meta, "X-Object-IDS", True)
    print(f"Base records: {len(npc_ids)} NPCs, {len(object_ids)} objects", flush=True)
    npcs, objects = {}, {}
    for ident in npc_ids:
        row = scalar(meta, f"X-Npc-{ident}-S")
        sub, flags = row.get(14) or "", row.get(15) or 0
        npc = dict(name=row.get(1), subName=sub, friendlyToFaction=row.get(13), npcFlags=flags, factionID=row.get(12))
        if flags or "trainer" in sub.lower():
            npc["spawns"] = decode(meta, f"X-Npc-{ident}-7")
        npcs[ident] = npc
    for ident in object_ids:
        row = scalar(meta, f"X-Object-{ident}-S")
        name = row.get(1) or ""
        obj = dict(name=name, factionID=row.get(6, 0))
        if "mailbox" in name.lower() or "mail box" in name.lower():
            obj["spawns"] = decode(meta, f"X-Object-{ident}-4")
        objects[ident] = obj
    with tempfile.TemporaryDirectory(prefix="fw-base-audit-") as folder:
        fixture = Path(folder) / "base.lua"
        fixture.write_text("return " + lua(dict(npcIds=npc_ids, objIds=object_ids, npcs=npcs, objects=objects)), encoding="utf-8")
        subprocess.run(["lua", "tests/audit-installed-base.lua", str(fixture)], cwd=ROOT, check=True)


if __name__ == "__main__":
    main()
