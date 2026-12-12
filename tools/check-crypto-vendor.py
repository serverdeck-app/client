"""Read-only source/provenance audit. Never imports or runs vendor code."""
import hashlib
import json
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[1]
PINS = {
    "mlkem-native": ("2.1.0", "4d69d6b0358e678e3a694ea1bb8404a41770f68e"),
    "mldsa-native": ("2.1.0", "c9999d77599a9f0f0281ad745ad59a83f177b22c"),
}


def check():
    for name, (version, commit) in PINS.items():
        root = ROOT / "third_party" / name
        metadata = json.loads((root / "UPSTREAM.json").read_text(encoding="utf-8"))
        if (metadata["version"], metadata["commit"]) != (version, commit):
            raise ValueError("Unexpected crypto upstream identity")
        expected = metadata["files"]
        for path, digest in expected.items():
            relative = PurePosixPath(path)
            if relative.is_absolute() or ".." in relative.parts or "\\" in path:
                raise ValueError("Invalid crypto source path")
            source = root / relative
            if source.is_symlink() or not source.resolve().is_relative_to(root.resolve()):
                raise ValueError("Invalid crypto source location")
            if hashlib.sha256(source.read_bytes()).hexdigest() != digest:
                raise ValueError("Crypto source/provenance mismatch: " + path)
        actual = {p.relative_to(root).as_posix() for p in root.rglob("*") if p.is_file()}
        if actual != set(expected) | {"UPSTREAM.json"}:
            raise ValueError("Unexpected crypto vendor files")
    print("Crypto source provenance passed: " + ", ".join(PINS))


if __name__ == "__main__":
    check()
