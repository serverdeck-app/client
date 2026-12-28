"""Synthetic inputs for the Android release number and manifest check."""
import importlib.util
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

TOOLS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TOOLS))
try:
    from android_version import version_code

    spec = importlib.util.spec_from_file_location('audit_android', TOOLS / 'audit-android-release.py')
    audit_android = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(audit_android)
finally:
    sys.path.pop(0)


class AndroidVersionTest(unittest.TestCase):
    def test_published_codes_and_increasing_boundaries(self):
        examples = [
            ('0.0.1', 1), ('0.3.10', 3010), ('0.3.52', 3052),
            ('0.3.53', 3053), ('0.3.54', 3054), ('0.3.999', 3999),
            ('0.4.0', 4000), ('0.999.999', 999999), ('1.0.0', 1000000),
            ('2100.0.0', 2100000000),
        ]
        for version, expected in examples:
            with self.subTest(version=version):
                self.assertEqual(version_code(version), expected)

    def test_invalid_or_overlapping_versions(self):
        for version in ('', '0.0.0', '0.3', 'v0.3.53', '0.3.53+1', '0.3.53-rc1',
                        '00.3.53', '0.03.53', '0.3.053', '0.3.-1', '0.3.53\n',
                        '0.3.1000', '0.1000.0', '2100.0.1', '2101.0.0'):
            with self.subTest(version=version), self.assertRaises(ValueError):
                version_code(version)

    @patch.object(audit_android.subprocess, 'run')
    def test_manifest_with_previous_build_number_is_rejected(self, run):
        run.return_value.stdout = (
            "package: name='com.unng.serverdeck' versionCode='3052' versionName='0.3.53'"
        )
        with self.assertRaisesRegex(ValueError, 'APK identity mismatch'):
            audit_android.audit('synthetic.apk', 'aapt', '0.3.53')
