"""Install one submitted P800 package in an isolated release export, never on a device."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import sys
from zipfile import ZipFile, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from tools.audit_toolbox_release import audit
from tools.check_port import check
from tools.make_sd_image import (STORAGE_DIR, audio_files_in_html, card_name_83,
                                 finder_labels, open_volume, populate, prepare_host_files)

BUILD = ROOT / "build"
DISK = BUILD / "development.img"
CAP = BUILD / "capabilities.json"
ZIP = BUILD / "JS_KU5P.zip"
CATALOG = STORAGE_DIR / "submitted.json"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def install(source, slug, caption):
    if not re.fullmatch(r"[A-Z0-9]{1,8}\.HTML", source.name) or not re.fullmatch(r"[a-z0-9_-]+", slug):
        raise ValueError("Invalid card name or game folder")
    name = card_name_83(source.name)
    catalog = json.loads(CATALOG.read_text()) if CATALOG.exists() else {}
    vol = open_volume(DISK)
    names = {n.upper() for n, _ in vol.list_root_info()}
    previous = catalog.get(name, {})
    if previous.get("slug") != slug and (previous or any(Path(n).stem == source.stem for n in names)):
        raise ValueError(f"{source.stem} already belongs to another card program.")
    if any(v["slug"] == slug and k != name for k, v in catalog.items()):
        raise ValueError("A previous submission used another card name.")
    report = check(source)
    if report["errors"]:
        raise ValueError(" ".join(report["errors"]))
    files = [source, source.with_suffix(".ARTX")]
    files += [source.parent / n for n in audio_files_in_html(source.read_bytes())]
    for f in files:
        if f.parent != source.parent or f.is_symlink() or not f.is_file():
            raise ValueError(f"Missing package file {f.name}")
        target = STORAGE_DIR / f.name
        if target.exists() and (not previous or f.suffix == ".WAV") and target.read_bytes() != f.read_bytes():
            raise ValueError(f"Storage name already taken: {f.name}")
        target.write_bytes(f.read_bytes())
    pairs, _ = prepare_host_files([STORAGE_DIR / source.name])
    updates = dict(pairs)
    for n, data in updates.items():
        if n in names and (not previous or n.endswith(".WAV")) and vol.read_file(n) != data:
            raise ValueError(f"Card filename conflict: {n}")
    (STORAGE_DIR / (source.stem + ".JSH")).write_bytes(updates[source.stem + ".JSH"])
    catalog[name] = dict(slug=slug, caption=caption, sha256=digest(source.read_bytes()))
    CATALOG.write_text(json.dumps(catalog, sort_keys=True, indent=2) + "\n")
    html = {n: vol.read_file(n) for n in sorted(names) if n.endswith(".HTM")}
    html[name] = source.read_bytes()
    updates["CARD.SYS"] = vol.read_file("CARD.SYS")[:40] + finder_labels(sorted(html.items()))
    if len(updates["CARD.SYS"]) > 4096:
        raise ValueError("Finder caption list is full.")
    changed = [(n,d) for n,d in updates.items() if n not in names or vol.read_file(n) != d]
    if changed:
        DISK.write_bytes(populate(bytearray(vol.card.image), changed))
    result = open_volume(DISK)
    for n in names | updates.keys():
        if result.read_file(n) != (updates[n] if n in updates else vol.read_file(n)):
            raise ValueError(f"Card verification failed for {n}")
    print("Disk files verified. Checking all resident programs.", flush=True)


def audio_names(catalog):
    for name in catalog:
        yield from audio_files_in_html((STORAGE_DIR / (Path(name).stem + ".HTML")).read_bytes())


def finish():
    report = audit(ROOT, DISK)
    if not report["passed"]:
        raise ValueError("\n".join(report["errors"]))
    report.update(source_root=".", disk="build/development.img")
    info = json.loads(CAP.read_text())
    old = info["sha256"]["build/development.img"]
    info["sha256"]["build/development.img"] = report["disk_sha256"]
    info["programs"] = len(report["programs"])
    info["resident_clients"] = sum(p["resident"] for p in report["programs"])
    info["physical_acceptance"] = "pending"
    CAP.write_text(json.dumps(info, indent=2) + "\n")
    readme = ROOT / "README.md"
    readme.write_text(readme.read_text().replace(old[:8] + "…", report["disk_sha256"][:8] + "…"))
    catalog = json.loads(CATALOG.read_text())
    pack_archive(report, catalog)


def pack_archive(report, catalog):
    additions = {"storage/submitted.json", "tools/import_game.py",
                 "tests/check_compact_host.py", "tests/check_holochess.py"}
    # Include titles already shipped on the card before the submission catalog.
    additions.update("storage/" + p.name for p in STORAGE_DIR.iterdir()
                     if p.suffix.upper() in {".HTML", ".ARTX", ".JSH"})
    additions.update("storage/" + n for n in audio_names(catalog))
    for name in catalog:
        additions.update("storage/" + p.name for p in STORAGE_DIR.glob(Path(name).stem + ".*"))
    with ZipFile(ZIP) as original:
        paths = {n.removeprefix("JS_KU5P/") for n in original.namelist()} | additions
        paths.discard("SHA256SUMS")
        sums = []
        with ZipFile(ZIP.with_suffix(".tmp"), "w", ZIP_DEFLATED) as out:
            for n in sorted(paths):
                if n == "build/disk-audit.json":
                    data = (json.dumps(report, indent=2) + "\n").encode()
                elif (ROOT / n).is_file():
                    data = (ROOT / n).read_bytes()
                else:
                    data = original.read("JS_KU5P/" + n)
                out.writestr("JS_KU5P/" + n, data)
                sums.append(f"{digest(data)}  {n}\n")
            out.writestr("JS_KU5P/SHA256SUMS", "".join(sums))
    ZIP.with_suffix(".tmp").replace(ZIP)
    with ZipFile(ZIP) as archive:
        if archive.testzip():
            raise ValueError("Release archive failed CRC verification")
    paths = [line.split()[1] for line in (BUILD / "SHA256SUMS").read_text().splitlines()]
    (BUILD / "SHA256SUMS").write_text("".join(f"{digest((ROOT/n).read_bytes())}  {n}\n" for n in paths))
    print(f"Validated {len(report['programs'])} programs and the release ZIP.", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("slug")
    parser.add_argument("caption")
    args = parser.parse_args()
    if (ROOT / ".git").exists():
        parser.error("Use Submit in Agent_learning to prepare a temporary export.")
    install(args.source.resolve(), args.slug, args.caption)
    finish()
