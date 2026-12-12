"""Synthetic codec/publisher unit tests; no product, network or release workflow."""
import importlib.util
import json
from pathlib import Path
import tempfile
import subprocess
import unittest

TOOLS = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('pq_catalog', TOOLS / 'pq-catalog.py')
codec = importlib.util.module_from_spec(spec)
spec.loader.exec_module(codec)
PUBLISHER = TOOLS.parent / 'build/crypto/signature/Release/serverdeck_pq_publisher.exe'


class PolicyTest(unittest.TestCase):
    def test_pq_three_roots_size_and_schema_separation(self):
        policy = json.loads((TOOLS.parent / 'native/tests/fixtures/pq/pq.json').read_bytes())
        policy['keys'] = [{'id': f'key-{index}', 'mldsa65': 'ab' * 1952} for index in range(3)]
        canonical = codec.packaging.canonical_policy(json.dumps(policy).encode(), 2, True, pq=True)
        self.assertGreater(len(canonical), 8192)
        self.assertLessEqual(len(canonical), 16384)
        for bad in [dict(policy, schema=1), dict(policy, keys=policy['keys'] * 2),
                    dict(policy, keys=[dict(policy['keys'][0], mldsa65='00')]),
                    dict(policy, keys=[policy['keys'][0]] * 2), dict(policy, unknown=True)]:
            with self.assertRaises(ValueError):
                codec.packaging.canonical_policy(json.dumps(bad).encode(), 2, True, pq=True)
        with self.assertRaises(ValueError):
            codec.packaging.canonical_policy(canonical, 2, True)


@unittest.skipUnless(PUBLISHER.is_file(), 'Build isolated native publisher before its unit adapters')
class PublisherAdapterTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.seed = self.root / 'synthetic.seed'
        self.seed.write_bytes(bytes(32))
        public = self.root / 'public'
        codec.native(PUBLISHER, 'public', self.seed, public)
        self.policy = json.loads((TOOLS.parent / 'native/tests/fixtures/pq/pq.json').read_bytes())
        self.policy['keys'] = [{'id': 'unit', 'mldsa65': public.read_bytes().hex()}]
        self.payload = self.root / 'payload'
        self.payload.write_bytes(b'SDRELEASES002\n100000\n1\n0.9.9\nsynthetic-public-payload\n')

    def signed(self):
        catalog = self.root / 'catalog'
        catalog.write_bytes(codec.sign(self.payload, self.seed, self.policy, 'unit', PUBLISHER))
        return catalog

    def test_sign_verify_tampering_wrong_seed_unknown_root_and_length(self):
        catalog = self.signed()
        original = catalog.read_bytes()
        self.assertEqual(codec.verify(catalog, self.policy, PUBLISHER), self.payload.read_bytes())
        for bad in [original[:-2] + b'x\n', original.replace(b'SDCATALOG003', b'SDCATALOG002', 1),
                    original.replace(b'\nunit\n', b'\nunknown\n', 1), original[:100], b'x' * 131073]:
            catalog.write_bytes(bad)
            with self.assertRaises(ValueError):
                codec.verify(catalog, self.policy, PUBLISHER)
        self.seed.write_bytes(bytes([1]) * 32)
        with self.assertRaises(ValueError):
            codec.sign(self.payload, self.seed, self.policy, 'unit', PUBLISHER)

    def test_pair_requires_identical_payloads_and_exact_file_hashes(self):
        catalog = self.signed()
        (self.root / 'serverdeck-update-catalog-pq.txt').write_bytes(catalog.read_bytes())
        old = self.root / 'serverdeck-update-catalog.txt'
        with self.assertRaises(OSError):
            codec.pair_identity(self.root)
        old.write_bytes(b'SDCATALOG002\nunit\n' + b'a' * 128 + b'\n' + self.payload.read_bytes())
        identity = codec.pair_identity(self.root)
        self.assertEqual(identity['version'], '0.9.9')
        old.write_bytes(old.read_bytes()[:-2] + b'x\n')
        with self.assertRaises(ValueError):
            codec.pair_identity(self.root)

    def test_provision_repeat_interruption_mismatch_and_missing_seed(self):
        policy = self.root / 'policy.json'
        keys = self.root / 'protected-keys'
        command = ['pwsh', '-NoProfile', '-File', str(TOOLS / 'initialize-pq-signing.ps1'),
                   '-Policy', str(policy), '-KeyDirectory', str(keys), '-KeyId', 'unit', '-Publisher', str(PUBLISHER)]

        def run(success, *extra):
            result = subprocess.run(command + list(extra), capture_output=True, text=True)
            self.assertEqual(result.returncode == 0, success, result.stdout + result.stderr)
            self.assertNotIn('PRIVATE KEY', result.stdout + result.stderr)

        run(True)
        seed = keys / 'unit.seed'
        original_seed = seed.read_bytes()  # Synthetic temporary provisioning, never publisher material.
        original_policy = policy.read_bytes()
        run(True)
        self.assertEqual(seed.read_bytes(), original_seed)
        self.assertEqual(policy.read_bytes(), original_policy)
        policy.unlink()
        run(False)
        self.assertFalse(policy.exists())
        run(True, '-RecoverExistingSeed')
        self.assertEqual(json.loads(policy.read_bytes()), json.loads(original_policy))
        seed.write_bytes(bytes(32))
        run(False)
        self.assertEqual(policy.read_bytes(), original_policy)
        seed.unlink()
        run(False)
        self.assertFalse(seed.exists())

    def test_provision_rejects_foreign_owner_reparse_and_busy_initializer(self):
        quote = lambda value: "'" + str(value).replace("'", "''") + "'"
        script = f"""
$ErrorActionPreference = 'Stop'
$root = {quote(self.root)}
$script = {quote(TOOLS / 'initialize-pq-signing.ps1')}
$publisher = {quote(PUBLISHER)}
$keys = Join-Path $root 'protected'; $policy = Join-Path $root 'policy.json'
& $script -Policy $policy -KeyDirectory $keys -KeyId unit -Publisher $publisher
if ($LASTEXITCODE) {{ throw 'Fixture provisioning failed' }}
$busy = [IO.File]::Open((Join-Path $keys 'pq-initialize.lock'), 'Open', 'ReadWrite', 'None')
try {{
  & $script -Policy $policy -KeyDirectory $keys -KeyId unit -Publisher $publisher 2>$null
  if (!$LASTEXITCODE) {{ throw 'Concurrent initializer accepted' }}
}} finally {{ $busy.Dispose() }}
$junction = Join-Path $root 'junction'
New-Item -ItemType Junction -Path $junction -Target $keys | Out-Null
try {{
  & $script -Policy $policy -KeyDirectory $junction -KeyId unit -Publisher $publisher 2>$null
  if (!$LASTEXITCODE) {{ throw 'Reparse path accepted' }}
}} finally {{ Remove-Item -LiteralPath $junction }}
$foreign = Join-Path $root 'foreign'; New-Item -ItemType Directory -Path $foreign | Out-Null
function global:Get-Acl {{
  param($LiteralPath)
  $acl = [Security.AccessControl.DirectorySecurity]::new()
  $acl.SetOwner([Security.Principal.SecurityIdentifier]::new('S-1-5-18'))
  return $acl
}}
& $script -Policy (Join-Path $root 'foreign.json') -KeyDirectory $foreign -KeyId unit -Publisher $publisher 2>$null
if (!$LASTEXITCODE -or (Test-Path -LiteralPath (Join-Path $foreign 'unit.seed'))) {{ throw 'Foreign owner accepted' }}
exit 0
"""
        result = subprocess.run(['pwsh', '-NoProfile', '-Command', script], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == '__main__':
    unittest.main()
