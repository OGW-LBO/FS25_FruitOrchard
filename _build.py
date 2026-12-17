"""Prueft FS25_FruitOrchard und packt die ZIP.

Die ZIP bleibt in diesem Ordner und wird nicht in den Mods-Ordner kopiert.
"""

import os
import re
import xml.dom.minidom
import zipfile

os.chdir(os.path.dirname(os.path.abspath(__file__)))

MOD_NAME = "FS25_FruitOrchard"
ICON = "icon_FruitOrchard.dds"
DESC_VERSION = "117"
MAX_LINES = 450
LANGUAGES = {"de", "en", "fr"}
FORBIDDEN = ("pcall", "xpcall", "load", "loadstring", "collectgarbage")
DATA_FOLDERS = ("xml", "placeables", "models", "textures")
DATA_SKIP = (".png",)


def languages(node):
    return {k.tagName for k in node.childNodes if k.nodeType == k.ELEMENT_NODE}


def files_in(folder):
    return [os.path.join(root, name).replace(os.sep, "/")
            for root, _, names in os.walk(folder) for name in names]


dom = xml.dom.minidom.parse("modDesc.xml")
assert dom.documentElement.getAttribute("descVersion") == DESC_VERSION

scripts = [k.getAttribute("filename") for tag in ("specialization", "sourceFile")
           for k in dom.getElementsByTagName(tag) if k.getAttribute("filename")]
assert sorted(scripts) == sorted(files_in("scripts")), "modDesc und scripts/ passen nicht zusammen"

texts = {}
for node in dom.getElementsByTagName("l10n")[0].getElementsByTagName("text"):
    name = node.getAttribute("name")
    assert name not in texts, "l10n doppelt: %s" % name
    assert languages(node) == LANGUAGES, "Sprache fehlt bei %s" % name
    texts[name] = node
for tag in ("title", "description"):
    assert languages(dom.getElementsByTagName(tag)[0]) == LANGUAGES, "Sprache fehlt bei %s" % tag

data_files = [name for folder in DATA_FOLDERS for name in files_in(folder) if not name.endswith(DATA_SKIP)]
store_items = [k.getAttribute("xmlFilename") for k in dom.getElementsByTagName("storeItem")]
for name in store_items:
    assert name in data_files, "storeItem fehlt: %s" % name

for name in data_files:
    if name.endswith((".xml", ".i3d")):
        xml.dom.minidom.parse(name)
    with open(name, encoding="utf-8", errors="replace") as file:
        content = file.read()
    for key in re.findall(r"\$l10n_(fruitOrchard_\w+)", content):
        assert key in texts, "Text fehlt: %s (%s)" % (key, name)

for name in scripts:
    with open(name, encoding="utf-8") as file:
        code = file.read()
    assert code.count("\n") <= MAX_LINES, "%s ist zu lang" % name
    for call in FORBIDDEN:
        assert not re.search(r"(?<![.:\w])%s\s*\(" % call, code), "%s nutzt %s()" % (name, call)

assert os.path.getsize(ICON) == 131200

zip_name = MOD_NAME + ".zip"
with zipfile.ZipFile(zip_name, "w", zipfile.ZIP_DEFLATED) as archive:
    for name in ["modDesc.xml", ICON] + scripts + data_files:
        archive.write(name, name)
print("%s: %d Bytes, %d Skripte, %d Datendateien, %d Texte"
      % (zip_name, os.path.getsize(zip_name), len(scripts), len(data_files), len(texts)))
