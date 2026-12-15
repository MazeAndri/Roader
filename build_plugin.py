"""
build_plugin.py — Rojo-compatible .rbxmx packager untuk plugin Roader v1.0.0
Mengonversi struktur proyek Rojo (`default.project.json`, `Packages/_Index/*/default.project.json`,
`init.lua/luau`, `*.server.lua`, `*.lua/luau`, dan `*.model.json`) menjadi file Roblox Studio
Plugin `.rbxmx` yang 100% valid, lalu menyalinnya otomatis ke folder Plugins lokal Roblox Studio!
"""

from __future__ import annotations

import csv
import json
import os
import shutil
import sys
from pathlib import Path
from xml.sax.saxutils import escape as xml_escape

ROOT = Path(__file__).resolve().parent
BUILD_DIR = ROOT / "build"
OUT_RBXMX = BUILD_DIR / "Roader.rbxmx"

ref_counter = 0


def next_ref() -> str:
    global ref_counter
    ref_counter += 1
    return f"RBXROADER{ref_counter:06d}"


def cdata(text: str) -> str:
    # Escape ']]>' agar XML tidak pernah rusak
    safe = text.replace("]]>", "]]]]><![CDATA[>")
    return f"<![CDATA[{safe}]]>"


def is_ignored_file(name: str) -> bool:
    low = name.lower()
    if low.endswith(".spec.lua") or low.endswith(".spec.luau"):
        return True
    if low in (".ds_store", "thumbs.db", "wally.toml", "wally.lock", "readme.md", "license"):
        return True
    if low.endswith(".project.json") and low != "default.project.json":
        return True
    return False


def script_class_and_name(filename: str) -> tuple[str, str] | None:
    for ext, cls in (
        (".server.luau", "Script"),
        (".server.lua", "Script"),
        (".client.luau", "LocalScript"),
        (".client.lua", "LocalScript"),
        (".luau", "ModuleScript"),
        (".lua", "ModuleScript"),
    ):
        if filename.endswith(ext):
            return cls, filename[: -len(ext)]
    return None


def render_item(class_name: str, name: str, props_xml: list[str], children_xml: list[str], indent: str = "  ") -> str:
    ref = next_ref()
    lines = [f'{indent}<Item class="{class_name}" referent="{ref}">']
    lines.append(f"{indent}  <Properties>")
    lines.append(f'{indent}    <string name="Name">{xml_escape(name)}</string>')
    for p in props_xml:
        lines.append(f"{indent}    {p}")
    lines.append(f"{indent}  </Properties>")
    for ch in children_xml:
        lines.append(ch)
    lines.append(f"{indent}</Item>")
    return "\n".join(lines)


def build_from_model_json(path: Path, name: str, indent: str) -> str:
    data = json.loads(path.read_text(encoding="utf-8"))
    cls = data.get("ClassName", "StringValue")
    props_xml: list[str] = []
    for k, v in data.get("Properties", {}).items():
        if isinstance(v, dict) and "String" in v:
            props_xml.append(f'<string name="{xml_escape(k)}">{xml_escape(str(v["String"]))}</string>')
        elif isinstance(v, str):
            props_xml.append(f'<string name="{xml_escape(k)}">{xml_escape(v)}</string>')
    return render_item(cls, name, props_xml, [], indent)


def build_from_csv(path: Path, name: str, indent: str) -> str:
    # Konversi file .csv menjadi Roblox LocalizationTable (format Contents JSON resmi Rojo/Roblox)
    entries = []
    with path.open("r", encoding="utf-8", newline="") as f:
        reader = csv.DictReader(f)
        for row in reader:
            if not row:
                continue
            values = {}
            for k, v in row.items():
                if k and k not in ("Key", "Context", "Example", "Source") and v:
                    values[k] = v
            entries.append({
                "key": row.get("Key") or "",
                "context": row.get("Context") or "",
                "example": row.get("Example") or "",
                "source": row.get("Source") or "",
                "values": values,
            })
    contents_json = json.dumps(entries, ensure_ascii=False)
    props_xml = [f'<string name="Contents">{xml_escape(contents_json)}</string>']
    return render_item("LocalizationTable", name, props_xml, [], indent)


def build_from_file(path: Path, override_name: str | None, indent: str) -> str | None:
    fname = path.name
    if is_ignored_file(fname):
        return None
    if fname.endswith(".model.json"):
        inst_name = override_name or fname[: -len(".model.json")]
        return build_from_model_json(path, inst_name, indent)
    if fname.endswith(".csv"):
        inst_name = override_name or fname[: -len(".csv")]
        return build_from_csv(path, inst_name, indent)
    info = script_class_and_name(fname)
    if not info:
        return None
    cls, stem = info
    inst_name = override_name or stem
    source = path.read_text(encoding="utf-8", errors="replace")
    props = [f'<ProtectedString name="Source">{cdata(source)}</ProtectedString>']
    if cls == "Script":
        props.append('<token name="RunContext">0</token>')
    return render_item(cls, inst_name, props, [], indent)


def build_from_dir(dir_path: Path, inst_name: str, indent: str) -> str:
    # Cek apakah direktori memiliki sub-project `default.project.json` (paket Wally di Packages/_Index)
    sub_proj = dir_path / "default.project.json"
    if sub_proj.is_file():
        proj_data = json.loads(sub_proj.read_text(encoding="utf-8"))
        tree = proj_data.get("tree", {})
        if "$path" in tree:
            target = (dir_path / tree["$path"]).resolve()
            if target.is_dir():
                return build_from_dir(target, inst_name, indent)
            elif target.is_file():
                out = build_from_file(target, inst_name, indent)
                if out:
                    return out

    # Cek file init.* yang menjadikan direktori sebagai Script / ModuleScript kontainer
    init_file: Path | None = None
    init_cls = "Folder"
    for cand, cls in (
        ("init.server.luau", "Script"),
        ("init.server.lua", "Script"),
        ("init.client.luau", "LocalScript"),
        ("init.client.lua", "LocalScript"),
        ("init.luau", "ModuleScript"),
        ("init.lua", "ModuleScript"),
    ):
        p = dir_path / cand
        if p.is_file():
            init_file = p
            init_cls = cls
            break

    props: list[str] = []
    if init_file is not None:
        source = init_file.read_text(encoding="utf-8", errors="replace")
        props.append(f'<ProtectedString name="Source">{cdata(source)}</ProtectedString>')
        if init_cls == "Script":
            props.append('<token name="RunContext">0</token>')

    children_xml: list[str] = []
    child_indent = indent + "  "
    for entry in sorted(dir_path.iterdir(), key=lambda x: x.name.lower()):
        if init_file is not None and entry.resolve() == init_file.resolve():
            continue
        if entry.name == "default.project.json":
            continue
        if entry.is_dir():
            if entry.name.startswith(".") or entry.name in ("__pycache__", "build"):
                continue
            children_xml.append(build_from_dir(entry, entry.name, child_indent))
        elif entry.is_file():
            item = build_from_file(entry, None, child_indent)
            if item:
                children_xml.append(item)

    return render_item(init_cls, inst_name, props, children_xml, indent)


def build_tree_node(node: dict, name: str, base_dir: Path, indent: str) -> str:
    if "$path" in node:
        target = (base_dir / node["$path"]).resolve()
        if target.is_dir():
            return build_from_dir(target, name, indent)
        elif target.is_file():
            out = build_from_file(target, name, indent)
            assert out is not None, f"Gagal baca file $path: {target}"
            return out
        raise FileNotFoundError(f"Path tidak ditemukan: {target}")

    cls = node.get("$className", "Folder")
    children_xml: list[str] = []
    child_indent = indent + "  "
    for k, v in node.items():
        if k.startswith("$"):
            continue
        if isinstance(v, dict):
            children_xml.append(build_tree_node(v, k, base_dir, child_indent))
    return render_item(cls, name, [], children_xml, indent)


def main() -> int:
    proj_file = ROOT / "default.project.json"
    proj = json.loads(proj_file.read_text(encoding="utf-8"))
    root_name = proj.get("name", "Roader")
    root_tree = proj["tree"]

    root_xml = build_tree_node(root_tree, root_name, ROOT, "  ")
    full_xml = (
        '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">\n'
        "  <External>null</External>\n"
        "  <External>nil</External>\n"
        f"{root_xml}\n"
        "</roblox>\n"
    )

    BUILD_DIR.mkdir(parents=True, exist_ok=True)
    OUT_RBXMX.write_text(full_xml, encoding="utf-8")
    size_kb = OUT_RBXMX.stat().st_size / 1024.0
    print(f"[BUILD OK] {OUT_RBXMX} ({size_kb:.1f} KB, {ref_counter} instances)")

    # Validasi cepat XML dengan stdlib xml.etree.ElementTree
    import xml.etree.ElementTree as ET
    ET.parse(str(OUT_RBXMX))
    print("[XML VALID] Parsed cleanly with ElementTree!")

    # Auto-install ke folder Local Plugins Roblox Studio jika ada
    local_app = os.environ.get("LOCALAPPDATA")
    if local_app:
        plugins_dir = Path(local_app) / "Roblox" / "Plugins"
        plugins_dir.mkdir(parents=True, exist_ok=True)
        # Hapus Roader.rbxm versi lama jika ada agar tidak bentrok 2 tombol Roader di toolbar
        old_rbxm = plugins_dir / "Roader.rbxm"
        if old_rbxm.exists():
            old_rbxm.unlink()
            print(f"[CLEANUP] Removed old {old_rbxm}")
        dst = plugins_dir / "Roader.rbxmx"
        shutil.copy2(OUT_RBXMX, dst)
        print(f"[INSTALLED] {dst}")

    return 0


if __name__ == "__main__":
    sys.exit(main())
