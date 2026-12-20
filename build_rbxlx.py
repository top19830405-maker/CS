#!/usr/bin/env python3
"""
build_rbxlx.py — One-click builder for RIVALS.rbxlx
Uses only the Python standard library to package src/shared, src/server, and src/client
into a valid Roblox Studio XML Place file (/home/antigravity/CS/RIVALS.rbxlx).
"""

from pathlib import Path
import xml.etree.ElementTree as ET
from xml.sax.saxutils import escape

ROOT_DIR = Path(__file__).resolve().parent
SRC_DIR = ROOT_DIR / "src"
OUTPUT_FILE = ROOT_DIR / "RIVALS.rbxlx"

_ref_counter = 0


def next_ref() -> str:
    global _ref_counter
    _ref_counter += 1
    return f"RBX{_ref_counter:08X}"


def wrap_cdata(text: str) -> str:
    # Safely split any accidental ']]>' inside Luau strings/comments
    safe = text.replace("]]>", "]]]]><![CDATA[>")
    return f"<![CDATA[{safe}]]>"


def classify_luau_file(path: Path) -> tuple[str, str]:
    """Return (RobloxClassName, InstanceName) for a .luau file."""
    fname = path.name
    if fname.endswith(".server.luau"):
        return "Script", fname[: -len(".server.luau")]
    if fname.endswith(".client.luau"):
        return "LocalScript", fname[: -len(".client.luau")]
    if fname.endswith(".luau"):
        return "ModuleScript", fname[: -len(".luau")]
    raise ValueError(f"Unsupported file: {path}")


def build_script_item(path: Path, indent: int) -> str:
    cls, name = classify_luau_file(path)
    source = path.read_text(encoding="utf-8")
    pad = "\t" * indent
    lines = [
        f'{pad}<Item class="{cls}" referent="{next_ref()}">',
        f"{pad}\t<Properties>",
        f'{pad}\t\t<string name="Name">{escape(name)}</string>',
        f'{pad}\t\t<ProtectedString name="Source">{wrap_cdata(source)}</ProtectedString>',
    ]
    if cls in ("Script", "LocalScript"):
        lines.append(f'{pad}\t\t<bool name="Disabled">false</bool>')
    lines.extend([
        f"{pad}\t</Properties>",
        f"{pad}</Item>",
    ])
    return "\n".join(lines)


def build_folder_from_dir(folder_name: str, directory: Path, indent: int) -> tuple[str, list[str]]:
    pad = "\t" * indent
    luau_files = sorted(directory.glob("*.luau"))
    children_xml = [build_script_item(p, indent + 1) for p in luau_files]
    names = [f"{classify_luau_file(p)[0]}:{classify_luau_file(p)[1]}" for p in luau_files]

    xml_block = "\n".join([
        f'{pad}<Item class="Folder" referent="{next_ref()}">',
        f"{pad}\t<Properties>",
        f'{pad}\t\t<string name="Name">{escape(folder_name)}</string>',
        f"{pad}\t</Properties>",
        *children_xml,
        f"{pad}</Item>",
    ])
    return xml_block, names


def build_rbxlx() -> None:
    shared_xml, shared_items = build_folder_from_dir("Shared", SRC_DIR / "shared", 2)
    server_xml, server_items = build_folder_from_dir("Server", SRC_DIR / "server", 2)
    client_xml, client_items = build_folder_from_dir("Client", SRC_DIR / "client", 3)

    cam_ref = next_ref()

    xml_content = f"""<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">
\t<External>null</External>
\t<External>nil</External>
\t<Item class="Workspace" referent="{next_ref()}">
\t\t<Properties>
\t\t\t<string name="Name">Workspace</string>
\t\t\t<float name="Gravity">196.2</float>
\t\t\t<Ref name="CurrentCamera">{cam_ref}</Ref>
\t\t\t<bool name="FilteringEnabled">true</bool>
\t\t</Properties>
\t\t<Item class="Camera" referent="{cam_ref}">
\t\t\t<Properties>
\t\t\t\t<string name="Name">Camera</string>
\t\t\t\t<float name="FieldOfView">80</float>
\t\t\t</Properties>
\t\t</Item>
\t\t<Item class="Terrain" referent="{next_ref()}">
\t\t\t<Properties>
\t\t\t\t<string name="Name">Terrain</string>
\t\t\t</Properties>
\t\t</Item>
\t\t<Item class="SpawnLocation" referent="{next_ref()}">
\t\t\t<Properties>
\t\t\t\t<string name="Name">LobbySpawn</string>
\t\t\t\t<bool name="Anchored">true</bool>
\t\t\t\t<bool name="CanCollide">false</bool>
\t\t\t\t<float name="Transparency">1</float>
\t\t\t\t<int name="Duration">0</int>
\t\t\t\t<CoordinateFrame name="CFrame">
\t\t\t\t\t<X>0</X>
\t\t\t\t\t<Y>1.5</Y>
\t\t\t\t\t<Z>52</Z>
\t\t\t\t\t<R00>1</R00><R01>0</R01><R02>0</R02>
\t\t\t\t\t<R10>0</R10><R11>1</R11><R12>0</R12>
\t\t\t\t\t<R20>0</R20><R21>0</R21><R22>1</R22>
\t\t\t\t</CoordinateFrame>
\t\t\t\t<Vector3 name="size">
\t\t\t\t\t<X>12</X><Y>1</Y><Z>12</Z>
\t\t\t\t</Vector3>
\t\t\t</Properties>
\t\t</Item>
\t</Item>
\t<Item class="Lighting" referent="{next_ref()}">
\t\t<Properties>
\t\t\t<string name="Name">Lighting</string>
\t\t\t<float name="ClockTime">14</float>
\t\t\t<float name="Brightness">2.2</float>
\t\t\t<bool name="GlobalShadows">true</bool>
\t\t\t<Color3 name="Ambient">
\t\t\t\t<R>0.30</R><G>0.33</G><B>0.38</B>
\t\t\t</Color3>
\t\t\t<Color3 name="OutdoorAmbient">
\t\t\t\t<R>0.45</R><G>0.48</G><B>0.55</B>
\t\t\t</Color3>
\t\t</Properties>
\t\t<Item class="BloomEffect" referent="{next_ref()}">
\t\t\t<Properties>
\t\t\t\t<string name="Name">Bloom</string>
\t\t\t\t<bool name="Enabled">true</bool>
\t\t\t\t<float name="Intensity">0.35</float>
\t\t\t\t<float name="Size">20</float>
\t\t\t\t<float name="Threshold">1.2</float>
\t\t\t</Properties>
\t\t</Item>
\t</Item>
\t<Item class="ReplicatedStorage" referent="{next_ref()}">
\t\t<Properties>
\t\t\t<string name="Name">ReplicatedStorage</string>
\t\t</Properties>
{shared_xml}
\t</Item>
\t<Item class="ServerScriptService" referent="{next_ref()}">
\t\t<Properties>
\t\t\t<string name="Name">ServerScriptService</string>
\t\t</Properties>
{server_xml}
\t</Item>
\t<Item class="StarterPlayer" referent="{next_ref()}">
\t\t<Properties>
\t\t\t<string name="Name">StarterPlayer</string>
\t\t\t<token name="CameraMode">1</token>
\t\t\t<float name="CharacterWalkSpeed">20</float>
\t\t\t<float name="CharacterJumpHeight">8.5</float>
\t\t\t<bool name="CharacterUseJumpPower">false</bool>
\t\t</Properties>
\t\t<Item class="StarterPlayerScripts" referent="{next_ref()}">
\t\t\t<Properties>
\t\t\t\t<string name="Name">StarterPlayerScripts</string>
\t\t\t</Properties>
{client_xml}
\t\t</Item>
\t\t<Item class="StarterCharacterScripts" referent="{next_ref()}">
\t\t\t<Properties>
\t\t\t\t<string name="Name">StarterCharacterScripts</string>
\t\t\t</Properties>
\t\t</Item>
\t</Item>
\t<Item class="StarterGui" referent="{next_ref()}">
\t\t<Properties>
\t\t\t<string name="Name">StarterGui</string>
\t\t</Properties>
\t</Item>
\t<Item class="SoundService" referent="{next_ref()}">
\t\t<Properties>
\t\t\t<string name="Name">SoundService</string>
\t\t</Properties>
\t</Item>
</roblox>
"""

    OUTPUT_FILE.write_text(xml_content, encoding="utf-8")

    # Validate XML well-formedness using Python's ElementTree
    tree = ET.parse(OUTPUT_FILE)
    root = tree.getroot()
    if root.tag != "roblox":
        raise RuntimeError(f"Unexpected root XML tag: {root.tag}")

    print(f"[OK] Generated and validated: {OUTPUT_FILE} ({OUTPUT_FILE.stat().st_size:,} bytes)")
    print(f"  ReplicatedStorage.Shared ({len(shared_items)}): {', '.join(shared_items)}")
    print(f"  ServerScriptService.Server ({len(server_items)}): {', '.join(server_items)}")
    print(f"  StarterPlayerScripts.Client ({len(client_items)}): {', '.join(client_items)}")


if __name__ == "__main__":
    build_rbxlx()
