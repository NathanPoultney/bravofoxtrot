"""Packs game/content into a zip that Slate mounts with vfs_mount_archive on the web."""
import sys, zipfile, pathlib
src = pathlib.Path(sys.argv[1]); out = pathlib.Path(sys.argv[2])
out.parent.mkdir(parents=True, exist_ok=True)
with zipfile.ZipFile(out, "w", zipfile.ZIP_STORED) as z:
    for f in sorted(src.rglob("*")):
        if f.is_file():
            z.write(f, f.relative_to(src).as_posix())
print(f"packed {out} ({out.stat().st_size // 1024} KB)")
