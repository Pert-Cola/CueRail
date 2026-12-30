"""Build the Studio exports and update the playground example with Python 3.9+."""
import argparse
from pathlib import Path
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "dist"


def item(parent, kind, name):
    node = ET.SubElement(parent, "Item", {"class": kind, "referent": "RBX" + name})
    props = ET.SubElement(node, "Properties")
    ET.SubElement(props, "string", name="Name").text = name
    return node


def script(parent, kind, name, path):
    node = item(parent, kind, name)
    props = node.find("Properties")
    ET.SubElement(props, "ProtectedString", name="Source").text = (ROOT / path).read_text(encoding="utf-8")


def build(demo):
    roblox = ET.Element("roblox", version="4")
    for value in ("null", "nil"):
        ET.SubElement(roblox, "External").text = value
    parent = roblox
    if demo:
        world = item(roblox, "Workspace", "Workspace")
        pad = item(world, "SpawnLocation", "SpawnLocation")
        props = pad.find("Properties")
        ET.SubElement(props, "bool", name="Anchored").text = "true"
        size = ET.SubElement(props, "Vector3", name="size")
        for axis, value in zip("XYZ", ("48", "1", "48")):
            ET.SubElement(size, axis).text = value
        parent = item(roblox, "ReplicatedStorage", "ReplicatedStorage")
        starter = item(roblox, "StarterPlayer", "StarterPlayer")
        scripts = item(starter, "StarterPlayerScripts", "StarterPlayerScripts")
        script(scripts, "LocalScript", "Preview", "examples/Preview.client.luau")
    script(parent, "ModuleScript", "CueRail", "src/CueRail.luau")
    ET.indent(roblox, space="  ")
    return ET.tostring(roblox, encoding="utf-8", xml_declaration=True) + b"\n"


def sync_playground(check):
    path = ROOT / "docs/index.html"
    html = path.read_text(encoding="utf-8")
    source = (ROOT / "examples/Pulse.client.luau").read_text(encoding="utf-8")
    start = '<script id="source" type="text/plain">\n'
    if html.count(start) != 1 or "</script" in source.lower():
        raise SystemExit("Cannot safely embed the example in the playground")
    head, tail = html.split(start)
    _, end, rest = tail.partition("</script>")
    if not end:
        raise SystemExit("Missing closing script tag")
    updated = head + start + source + end + rest
    if check and html != updated:
        raise SystemExit("Run python3 tools/build.py to refresh the playground")
    if not check:
        path.write_bytes(updated.encode("utf-8"))
    print("Verified playground" if check else "Updated playground")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Fail if generated files are stale")
    args = parser.parse_args()
    sync_playground(args.check)
    OUT.mkdir(exist_ok=True)
    for name, demo in [("CueRail.rbxmx", False), ("CueRailDemo.rbxlx", True)]:
        path = OUT / name
        data = build(demo)
        if args.check:
            if not path.exists() or path.read_bytes() != data:
                raise SystemExit(f"Run python3 tools/build.py to refresh {name}")
            print(f"Verified {name}")
        else:
            path.write_bytes(data)
            print(f"Built {name}")


if __name__ == "__main__":
    main()
