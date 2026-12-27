"""Sign the two desktop archives with the same pinned publisher as Windows."""
import hashlib
import json
from pathlib import Path
import runpy
import sys
import time

seed, publisher, tag = sys.argv[1:]
codec = runpy.run_path("tools/pq-catalog.py")
policy = codec["load_policy"]("release/update-policy-pq.json")
version = tag[1:]
folder = Path("output/unix")
files = [f"ServerDeck-{version}-{suffix}" for suffix in
         ("macOS-universal.zip", "Ubuntu-24.04-x64.tar.gz")]
if sorted(p.name for p in folder.iterdir()) != sorted(files):
    raise ValueError("Unexpected archive set")
assets = {}
for name in files:
    path = folder / name
    size = path.stat().st_size
    if not 0 < size <= 1 << 30:
        raise ValueError("Archive size outside limits")
    with path.open("rb") as stream:
        assets[name] = [size, hashlib.file_digest(stream, "sha256").hexdigest()]
issued = int(time.time())
record = dict(version=version, issued=issued, published=issued, assets=assets,
              bootstrapAbi=1, storeFormat=policy['storeFormat'],
              notes=Path(f"release/notes/{version}.md").read_text(encoding="utf-8"))
payload = folder.parent / "unix-payload"
payload.write_bytes(b"SDRELEASES002\nSDUNIX001\n" + json.dumps(record).encode("ascii") + b"\n")
(folder / "serverdeck-unix-catalog-pq.txt").write_bytes(
    codec["sign"](payload, seed, policy, policy["keys"][0]["id"], publisher))
(folder / "SHA256SUMS").write_bytes("".join(
    f"{digest}  {name}\n" for name, (_, digest) in assets.items()).encode("ascii"))
