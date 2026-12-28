"""Derive the Android release versionCode from ServerDeck's stable version."""
import argparse
import re


def version_code(version: str) -> int:
    if not re.fullmatch(r'(0|[1-9][0-9]{0,3})(?:\.(?:0|[1-9][0-9]{0,2})){2}', version):
        raise ValueError('Expected stable major.minor.patch with minor and patch in 0..999')
    major, minor, patch = map(int, version.split('.'))
    code = major * 1_000_000 + minor * 1_000 + patch
    if not 1 <= code <= 2_100_000_000:
        raise ValueError('Android versionCode must be in 1..2100000000')
    return code


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('version')
    try:
        print(version_code(parser.parse_args().version))
    except ValueError as error:
        parser.error(str(error))
