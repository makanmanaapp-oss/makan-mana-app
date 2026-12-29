#!/usr/bin/env python3
"""Prove that a Play bundle holds THIS build with our own shop data on.

    check_aab.py app-prod-release.aab config/own_data_prod.json

Flutter can report success while the bundle still holds old code (README.md).
So this reads the version label and the shop-data address out of the compiled
code itself, for every phone type in the bundle.
"""
import hashlib
import json
import re
import sys
import zipfile
from pathlib import Path


def problems(aab, settings, label):
    wanted = [label.encode(), settings["MM_OWN_DATA_URL"].encode(), settings["MM_OWN_DATA_PUBLISHABLE_KEY"].encode()]
    found = []
    with zipfile.ZipFile(aab) as z:
        names = set(z.namelist())
        libs = sorted(n for n in names if n.endswith("/libapp.so"))
        if "base/lib/arm64-v8a/libapp.so" not in libs:
            found.append("no 64-bit app code")
        for name in libs:
            code = z.read(name)
            # Negative control: a search that finds this finds anything.
            if b"mm-provenance-must-not-exist" in code:
                found.append(f"{name}: the search itself is broken")
            found += [f"{name}: missing {w.decode()[:32]}" for w in wanted if w not in code]
        if "base/manifest/AndroidManifest.xml" not in names:
            found.append("not a Play bundle")
        elif b"com.makanmana.apps.qa" in z.read("base/manifest/AndroidManifest.xml"):
            found.append("this is the QA app")
    return found


def main(aab, settings_file):
    source = Path("lib/core/constants/app_constants.dart").read_text(encoding="utf-8")
    label = re.search(r"kAppVersionLabel = '([^']+)'", source).group(1)
    bad = problems(aab, json.loads(Path(settings_file).read_text()), label)
    if bad:
        sys.exit("\n".join(["This bundle must NOT be uploaded:", *bad]))
    print(label, hashlib.sha256(Path(aab).read_bytes()).hexdigest())


if __name__ == "__main__":
    main(*sys.argv[1:])
