"""Bounded public catalog codec; cryptography stays in the pinned native publisher."""
import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import subprocess
import tempfile

_spec = importlib.util.spec_from_file_location('installer_packaging', Path(__file__).with_name('package-installer.py'))
packaging = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(packaging)
LIMIT = 131072


def load_policy(path):
    raw = Path(path).read_bytes()
    policy = json.loads(raw, object_pairs_hook=packaging._unique_object)
    packaging.canonical_policy(raw, policy['storeFormat'], True, pq=True)
    return policy


def native(publisher, *args):
    result = subprocess.run([str(Path(publisher).resolve()), *map(str, args)],
                            capture_output=True, check=False)
    if result.returncode:
        raise ValueError('Native publisher rejected input')


def payload_valid(data):
    if not data or len(data) > LIMIT - 6700 or not data.startswith(b'SDRELEASES002\n') or not data.endswith(b'\n'):
        raise ValueError('Invalid payload bounds or version')
    if any(c > 126 or (c < 32 and c != 10) for c in data):
        raise ValueError('Invalid payload characters')


def verify(catalog, policy, publisher):
    data = Path(catalog).read_bytes()
    if len(data) > LIMIT:
        raise ValueError('Catalog exceeds bounds')
    parts = data.split(b'\n', 3)
    if len(parts) != 4 or parts[0] != b'SDCATALOG003' or not re.fullmatch(b'[0-9a-f]{6618}', parts[2]):
        raise ValueError('Invalid PQ envelope')
    key_id = parts[1].decode('ascii')
    keys = [key for key in policy['keys'] if key['id'] == key_id]
    if len(keys) != 1:
        raise ValueError('Unknown PQ root')
    payload_valid(parts[3])
    with tempfile.TemporaryDirectory(prefix='serverdeck-pq-verify-') as name:
        root = Path(name)
        (root / 'public').write_bytes(bytes.fromhex(keys[0]['mldsa65']))
        (root / 'signature').write_bytes(bytes.fromhex(parts[2].decode('ascii')))
        (root / 'payload').write_bytes(parts[3])
        native(publisher, 'verify', root / 'public', root / 'payload', root / 'signature')
    return parts[3]


def sign(payload, seed, policy, key_id, publisher):
    data = Path(payload).read_bytes()
    payload_valid(data)
    keys = [key for key in policy['keys'] if key['id'] == key_id]
    if len(keys) != 1:
        raise ValueError('Unknown signing root')
    with tempfile.TemporaryDirectory(prefix='serverdeck-pq-sign-') as name:
        root = Path(name)
        native(publisher, 'public', Path(seed).resolve(), root / 'public')
        if (root / 'public').read_bytes().hex() != keys[0]['mldsa65']:
            raise ValueError('Seed differs from immutable trust root')
        native(publisher, 'sign', Path(seed).resolve(), Path(payload).resolve(), root / 'signature')
        result = b'SDCATALOG003\n' + key_id.encode('ascii') + b'\n' + (root / 'signature').read_bytes().hex().encode('ascii') + b'\n' + data
        (root / 'catalog').write_bytes(result)
        if verify(root / 'catalog', policy, publisher) != data:
            raise ValueError('Signature verification failed')
        return result


def pair_identity(directory):
    root = Path(directory)
    assets = {}
    payloads = []
    for name, header, signature_length in [('serverdeck-update-catalog.txt', b'SDCATALOG002', 128),
                                            ('serverdeck-update-catalog-pq.txt', b'SDCATALOG003', 6618)]:
        data = (root / name).read_bytes()
        if len(data) > LIMIT:
            raise ValueError('Catalog exceeds bounds')
        parts = data.split(b'\n', 3)
        if (len(parts) != 4 or parts[0] != header or not re.fullmatch(b'[a-z0-9-]{1,32}', parts[1]) or
                not re.fullmatch(b'[0-9a-f]{' + str(signature_length).encode() + b'}', parts[2])):
            raise ValueError('Invalid pair envelope')
        payload_valid(parts[3])
        payloads.append(parts[3])
        assets[name] = {'size': len(data), 'sha256': hashlib.sha256(data).hexdigest()}
    if payloads[0] != payloads[1]:
        raise ValueError('Catalog payloads differ')
    lines = payloads[0].split(b'\n')
    version = lines[3].decode('ascii')
    packaging.version_tuple(version)
    return {'schema': 1, 'version': version, 'payloadSha256': hashlib.sha256(payloads[0]).hexdigest(), 'assets': assets}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command', choices=['sign', 'verify', 'commit-pair', 'check-pair', 'check-policy'])
    for name in ['policy', 'publisher', 'catalog', 'payload', 'seed', 'directory']:
        parser.add_argument('--' + name, type=Path)
    parser.add_argument('--key-id', default='serverdeck-updates-pq-v1')
    args = parser.parse_args()
    try:
        if args.command == 'check-policy':
            load_policy(args.policy)
        elif args.command == 'sign':
            data = sign(args.payload, args.seed, load_policy(args.policy), args.key_id, args.publisher)
            with args.catalog.open('xb') as stream:
                stream.write(data)
                stream.flush()
                import os
                os.fsync(stream.fileno())
        elif args.command == 'verify':
            payload = verify(args.catalog, load_policy(args.policy), args.publisher)
            if args.payload:
                args.payload.write_bytes(payload)
        else:
            identity = pair_identity(args.directory)
            marker = args.directory / 'catalog-pair.json'
            if args.command == 'check-pair':
                if json.loads(marker.read_bytes()) != identity:
                    raise ValueError('Incomplete or changed catalog pair')
            else:
                # Last atomic visibility point: files must already exist and match.
                if marker.exists():
                    if json.loads(marker.read_bytes()) != identity:
                        raise ValueError('Existing pair is immutable')
                else:
                    import os
                    temporary = marker.with_name('catalog-pair.' + next(tempfile._get_candidate_names()) + '.tmp')
                    try:
                        with temporary.open('xb') as stream:
                            stream.write((json.dumps(identity, sort_keys=True, indent=2) + '\n').encode())
                            stream.flush()
                            os.fsync(stream.fileno())
                        # Windows rename never replaces an existing marker.
                        temporary.rename(marker)
                    finally:
                        temporary.unlink(missing_ok=True)
    except (ValueError, KeyError, TypeError, OSError, UnicodeError):
        parser.exit(1, 'PQ catalog operation failed; check bounded inputs, immutable roots and complete assets.\n')


if __name__ == '__main__':
    main()
