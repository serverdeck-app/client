#!/usr/bin/python3 -I
"""User-scoped updater shared by the desktop owner and the scheduled job."""
import ctypes
import datetime
from contextlib import ExitStack
import fcntl
import hashlib
import http.client
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import time
from urllib.parse import urljoin, urlsplit
import uuid

MAC = sys.platform == 'darwin'
HERE = Path(__file__).resolve().parent
APP = HERE.parents[2] if MAC else HERE
LIB = HERE.parent.parent / 'Frameworks/libserverdeck_crypto.dylib' if MAC else HERE / 'lib/libserverdeck_crypto.so'
PLATFORM = 'macos-universal' if MAC else 'ubuntu-24.04-x64'
SUFFIX = 'macOS-universal.zip' if MAC else 'Ubuntu-24.04-x64.tar.gz'
LATEST = 'https://serverdeck.ru/v1/updates/latest'
BASE = 'https://github.com/serverdeck-app/client/releases/download/v'
ROOT = Path.home() / '.serverdeck-preview'
if not os.path.lexists(ROOT):
    ROOT = Path.home() / '.serverdeck'
STATE = ROOT / 'updates.json'
CATALOG = ROOT / 'update.catalog'


def version(text):
    if not re.fullmatch(r'(?:0|[1-9]\d{0,4})(?:\.(?:0|[1-9]\d{0,4})){2}', text, re.ASCII):
        raise ValueError()
    parts = tuple(map(int, text.split('.')))
    if max(parts) > 65535:
        raise ValueError()
    return parts


def atomic(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        tmp.write(data)
        tmp.flush()
        os.fsync(tmp.fileno())
    os.replace(tmp.name, path)
    fd = os.open(path.parent, os.O_RDONLY)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def valid_id(value):
    return isinstance(value, str) and re.fullmatch(
        '[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}', value)


OFFER_FIELDS = frozenset(('targetVersion','setupSize','sha256','name','notes','publishedUTC',
                          'platform','compatibility','compatibilityReason','bootstrapAbi','storeFormat'))
PREPARED_FIELDS = frozenset(('prepared','preparedAuthority','preparedVersion','preparedId',
                             'preparedPath','preparedGeneration','preparedCode'))


def validate_offer(row, target, nested=True):
    if nested and (not isinstance(row,dict) or set(row) != OFFER_FIELDS):
        raise ValueError()
    if (not isinstance(row, dict) or row.get('targetVersion') != target
            or row.get('name') != f'ServerDeck-{target}-{SUFFIX}'
            or not isinstance(row.get('sha256'),str) or not re.fullmatch('[a-f0-9]{64}',row['sha256'])
            or type(row.get('setupSize')) is not int or not 1 <= row['setupSize'] <= 1 << 30
            or type(row.get('publishedUTC')) is not int or row['publishedUTC'] < 1
            or not isinstance(row.get('notes'),str) or len(row['notes'].encode('utf-16-le')) > 32768
            or row.get('platform') != PLATFORM or row.get('compatibility') != 'compatible'
            or row.get('compatibilityReason') != '' or type(row.get('bootstrapAbi')) is not int
            or row['bootstrapAbi'] != 1 or type(row.get('storeFormat')) is not int or row['storeFormat'] != 2):
        raise ValueError()


def bounded(path, limit=1024*1024):
    if path.is_symlink() or not path.is_file():
        raise ValueError()
    with path.open('rb') as stream:
        raw = stream.read(limit+1)
    if len(raw) > limit:
        raise ValueError()
    return raw


def stored_state():
    raw = bounded(STATE)
    state = json.loads(raw.decode('utf-8'), object_pairs_hook=unique_object)
    return validate_state(state)


def validate_state(state):
    if (not isinstance(state, dict) or state.get('mode') not in ('manual','notify','automatic')
            or type(state.get('policyGeneration')) is not int or not 1 <= state['policyGeneration'] < 2**63
            or not isinstance(state.get('currentVersion'), str)
            or state.get('state') not in ('idle','checking','current','available','downloading','verifying','ready','failed')
            or type(state.get('bytes')) is not int or not 0 <= state['bytes'] <= 1 << 30
            or not isinstance(state.get('excluded',[]),list)):
        raise ValueError()
    def code(value):
        if value is not None and (not isinstance(value, str) or not re.fullmatch('[A-Z][A-Z0-9_]{0,63}',value)):
            raise ValueError()
    for key in ('code', 'schedulerCode', 'preparedCode'):
        code(state.get(key))
    if state.get('preparedCode') not in (None, 'INVALID_ARTIFACT', 'SOURCE_CHANGED'):
        raise ValueError()
    if state.get('schedulerCode') not in (None, 'SCHEDULER_UNAVAILABLE'):
        raise ValueError()
    if 'activePath' in state and (not isinstance(state['activePath'],str) or not state['activePath'] or '\0' in state['activePath']):
        raise ValueError()
    if state.get('retired') is not None:
        record = state['retired']
        if not isinstance(record,dict) or record.get('preparedVersion') not in state.get('excluded',[]):
            raise ValueError()
        if record.get('code') not in ('RELEASE_INCOMPATIBLE','RELEASE_REVOKED','SOURCE_CHANGED'):
            raise ValueError()
        if (not valid_id(record.get('preparedId')) or
                record.get('preparedAuthority') not in ('manual','automatic') or
                type(record.get('policyGeneration')) is not int or
                not 1 <= record['policyGeneration'] <= state['policyGeneration']):
            raise ValueError()
        validate_offer(record.get('prepared'), record['preparedVersion'])
    current = version(state['currentVersion'])
    for item in state.get('excluded', []):
        version(item)
    for key in ('lastAttempt','lastSuccess','lastObservedUtc','deferredUntil','clockRecoveryUntil','total'):
        if key in state and (type(state[key]) is not int or not 0 <= state[key] < 2**63):
            raise ValueError()
    for key in ('lastOutcome','lastCheckOutcome'):
        if key not in state:
            continue
        outcome = state[key]
        allowed = ('failed','waiting','ok') if key == 'lastCheckOutcome' else ('failed','waiting','applying','installed')
        if (not isinstance(outcome, dict) or type(outcome.get('utc')) is not int
                or not 0 <= outcome['utc'] < 2**63 or outcome.get('state') not in allowed):
            raise ValueError()
        code(outcome.get('code'))
        if outcome.get('targetVersion') is not None:
            version(outcome['targetVersion'])
        if outcome.get('stage') is not None and (not isinstance(outcome['stage'],str) or len(outcome['stage']) > 16):
            raise ValueError()
    if state['state'] in ('available','downloading','verifying','ready'):
        if not valid_id(state.get('offerId')) or not isinstance(state.get('targetVersion'),str):
            raise ValueError()
        if version(state['targetVersion']) <= current or excluded(state,state['targetVersion']):
            raise ValueError()
        validate_offer(state, state['targetVersion'], nested=False)
    if state['state'] == 'ready' or any(k.startswith('prepared') or k=='startupAttempt' for k in state):
        if (not valid_id(state.get('preparedId')) or state.get('preparedAuthority') not in ('manual','automatic')
                or not isinstance(state.get('preparedVersion'),str) or version(state['preparedVersion']) <= current
                or type(state.get('preparedGeneration')) is not int or state['preparedGeneration'] < 1
                or not isinstance(state.get('preparedPath'),str) or not state['preparedPath'].startswith('/')
                or state.get('startupAttempt',state['preparedId']) != state['preparedId']):
            raise ValueError()
        if excluded(state,state['preparedVersion']):
            raise ValueError()
        validate_offer(state.get('prepared'), state['preparedVersion'])
        if state['state'] == 'ready' and any(state.get(k) != v for k,v in state['prepared'].items()):
            raise ValueError()
        if state['preparedAuthority'] == 'automatic' and (
                state['mode'] != 'automatic' or state.get('activePath') != state['preparedPath']
                or state['preparedGeneration'] != state['policyGeneration']):
            raise ValueError()
    return state


def fence(state):
    parent = os.getenv('SERVERDECK_UPDATE_OWNER')
    if parent and int(parent) != os.getppid():
        raise PermissionError()
    if STATE.exists():
        current = stored_state()
        if current['policyGeneration'] > state['policyGeneration']:
            raise PermissionError()


def save(state):
    fence(state)
    data = json.dumps(validate_state(state), allow_nan=False).encode()
    if len(data) > 1024*1024:
        raise ValueError()
    atomic(STATE, data)


def read_state():
    current = (HERE / 'version').read_text().strip()
    version(current)
    state = stored_state() if STATE.exists() else {}
    if state.get('currentVersion') != current:
        previous = state
        state = dict(currentVersion=current, mode=state.get('mode', 'notify'),
                     policyGeneration=state.get('policyGeneration', 1), state='idle', bytes=0,
                     schedulerCode=state.get('schedulerCode'), excluded=state.get('excluded', []),
                     retired=state.get('retired'))
        if (previous.get('preparedAuthority') == 'manual' and previous.get('preparedId')
                and version(previous['preparedVersion']) > version(current)
                and not excluded(previous, previous['preparedVersion'])):
            state.update({k:v for k,v in previous.items() if k in PREPARED_FIELDS})
            state.update({k:state['prepared'][k] for k in OFFER_FIELDS}, state='ready', offerId=state['preparedId'])
            if previous.get('startupAttempt') == state['preparedId']:
                state['startupAttempt'] = state['preparedId']
    if state.get('preparedAuthority') == 'automatic' and (
            state.get('preparedPath') != str(APP) or state.get('activePath') != str(APP)
            or state.get('preparedGeneration') != state['policyGeneration'] or state['mode'] != 'automatic'):
        clear(state)
    return state


def unique_object(items):
    result = dict(items)
    if len(result) != len(items):
        raise ValueError()
    return result


def metadata(data, expected=None):
    if len(data) > 524288:
        raise ValueError()
    row = json.loads(data.decode('utf-8'), object_pairs_hook=unique_object)
    required = {'tag_name','draft','prerelease','published_at','assets'}
    if not isinstance(row, dict) or not required.issubset(row):
        raise ValueError()
    tag = row['tag_name']
    if (type(tag) is not str or not tag.startswith('v') or
            type(row['draft']) is not bool or type(row['prerelease']) is not bool or
            row['draft'] or row['prerelease'] or (expected and tag != 'v'+expected)):
        raise ValueError()
    version(tag[1:])
    row['version'] = tag[1:]
    date = row['published_at']
    if not isinstance(date,str) or not re.fullmatch(r'[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z',date):
        raise ValueError()
    if datetime.datetime.strptime(date,'%Y-%m-%dT%H:%M:%SZ').year < 1970:
        raise ValueError()
    if not isinstance(row['assets'], list) or not 1 <= len(row['assets']) <= 128:
        raise ValueError()
    # The v1 service projects only the Windows catalog and installer. Unix
    # asset identity comes from the independently signed Unix record.
    required_name = 'ServerDeckSetup.exe' if expected else 'serverdeck-update-catalog-pq.txt'
    names = set()
    for item in row['assets']:
        if not isinstance(item, dict) or not isinstance(item.get('name'),str):
            raise ValueError()
        name = item['name']
        if name not in ('ServerDeckSetup.exe','serverdeck-update-catalog-pq.txt','serverdeck-update-catalog.txt'):
            continue
        maximum = 1 << 30 if name == 'ServerDeckSetup.exe' else 131072
        if (name in names or item.get('state') != 'uploaded' or
                type(item.get('size')) is not int or not 0 < item['size'] <= maximum
                or not isinstance(item.get('digest'), str)
                or not re.fullmatch('sha256:[0-9a-f]{64}',item['digest'])
                or item.get('browser_download_url') != BASE+tag[1:]+'/'+name):
            raise ValueError()
        names.add(name)
    if required_name not in names:
        raise ValueError()
    row['hasSetup'] = 'ServerDeckSetup.exe' in names
    return row


class Revoked(Exception):
    pass


class Incompatible(ValueError):
    pass


class DiskSpace(Exception):
    pass


def check_capacity(size):
    if shutil.disk_usage(ROOT).free < size + 64 * 1024 * 1024:
        raise DiskSpace()


def network(operation, *args, **kwargs):
    try:
        return operation(*args, **kwargs)
    except TimeoutError:
        raise
    except (OSError, http.client.HTTPException) as exc:
        raise ConnectionError() from exc


def fetch(url, limit, sink=None):
    hosts = json.loads((HERE / 'update-policy-pq.json').read_bytes())['downloadHosts']
    for _ in range(4):
        parsed = urlsplit(url)
        if (parsed.scheme != 'https' or parsed.port not in (443, None) or parsed.username is not None
                or parsed.fragment or (not url.startswith('https://serverdeck.ru/v1/updates/') and parsed.hostname not in hosts)):
            raise ValueError()
        conn = http.client.HTTPSConnection(parsed.hostname, timeout=30)
        try:
            network(conn.request, 'GET', parsed.path + ('?' + parsed.query if parsed.query else ''),
                         headers={'User-Agent': 'ServerDeck','Accept':'application/json' if parsed.hostname=='serverdeck.ru' else '*/*'})
            response = network(conn.getresponse)
            if response.status in (301, 302, 303, 307, 308) and parsed.hostname in hosts:
                url = urljoin(url, response.getheader('Location'))
                continue
            if response.status == 410 and url.startswith('https://serverdeck.ru/v1/updates/tags/'):
                raise Revoked()
            if response.status != 200:
                raise ConnectionError()
            if sink is None:
                data = network(response.read, limit + 1)
                if len(data) > limit:
                    raise ValueError()
                return data
            if conn.sock:
                conn.sock.settimeout(60)
            remaining = limit
            while True:
                block = network(response.read, 65536)
                if not block:
                    if remaining:
                        raise ValueError()
                    return
                remaining -= len(block)
                if remaining < 0:
                    raise ValueError()
                sink.write(block)
        finally:
            conn.close()
    raise ValueError()


def verify(key_id, signature, data):
    keys = json.loads((HERE / 'update-policy-pq.json').read_bytes())['keys']
    key, = [bytes.fromhex(k['mldsa65']) for k in keys if k['id'] == key_id]
    check = ctypes.CDLL(str(LIB)).sd_mldsa65_verify
    check.argtypes = [ctypes.c_char_p, ctypes.c_size_t] * 3
    if check(key, len(key), signature, len(signature), data, len(data)):
        raise ValueError()


def parse(data, target):
    if len(data) > 131072:
        raise ValueError()
    header, key, signature, body = data.split(b'\n', 3)
    if header != b'SDCATALOG003' or not re.fullmatch(b'[0-9a-f]{6618}', signature):
        raise ValueError()
    verify(key.decode('ascii'), bytes.fromhex(signature.decode()), body)
    prefix = b'SDRELEASES002\nSDUNIX001\n'
    if not body.startswith(prefix) or not body.endswith(b'\n'):
        raise ValueError()
    row = json.loads(body[len(prefix):], object_pairs_hook=unique_object)
    version(target)
    if (row['version'] != target or not isinstance(row['notes'], str)
            or len(row['notes'].encode('utf-16-le')) > 32768 or '\0' in row['notes']):
        raise ValueError()
    for field in ('issued', 'published', 'bootstrapAbi', 'storeFormat'):
        if type(row.get(field)) is not int or row[field] <= 0:
            raise ValueError()
    if row['issued'] > int(time.time()) + 300 or row['published'] > row['issued']:
        raise ValueError()
    names = {f'ServerDeck-{target}-{suffix}' for suffix in
             ('macOS-universal.zip', 'Ubuntu-24.04-x64.tar.gz')}
    if not isinstance(row.get('assets'),dict) or set(row['assets']) != names:
        raise ValueError()
    for entry in row['assets'].values():
        if (not isinstance(entry,list) or len(entry)!=2 or type(entry[0]) is not int
                or not 0 < entry[0] <= 1 << 30 or not isinstance(entry[1],str)
                or not re.fullmatch('[a-f0-9]{64}', entry[1])):
            raise ValueError()
    if row['bootstrapAbi'] != 1 or row['storeFormat'] != 2:
        raise Incompatible()
    name = f'ServerDeck-{target}-{SUFFIX}'
    size, digest = row['assets'][name]
    return dict(targetVersion=target, setupSize=size, sha256=digest, name=name,
                notes=row['notes'], publishedUTC=row['published'], platform=PLATFORM,
                compatibility='compatible', compatibilityReason='', bootstrapAbi=row['bootstrapAbi'], storeFormat=row['storeFormat'])


def package_path(state):
    digest = state['prepared']['sha256']
    if not re.fullmatch('[a-f0-9]{64}', digest):
        raise ValueError()
    return ROOT / ('update-' + digest + '.pkg')


def digest_ok(state, path):
    with path.open('rb') as stream:
        if os.fstat(stream.fileno()).st_size != state['setupSize']:
            return False
        digest = hashlib.sha256()
        for block in iter(lambda: stream.read(262144), b''):
            digest.update(block)
        return digest.hexdigest() == state['sha256']


def clear(state):
    for key in ('preparedId', 'preparedAuthority', 'preparedVersion', 'prepared', 'preparedCode',
                'preparedGeneration', 'preparedPath',
                'offerId', 'total', 'startupAttempt'):
        state.pop(key, None)
    state.update(state='idle', bytes=0, code=None)


def due(state, origin, now):
    if origin in ('manual', 'restart'):
        return True
    recovery = state.get('clockRecoveryUntil')
    if (origin == 'clockRollback' or state.get('lastObservedUtc', 0) > now
            or (not recovery and state.get('lastAttempt', 0) > now)):
        state.update(lastObservedUtc=now, clockRecoveryUntil=now+3600)
        return False
    state['lastObservedUtc'] = now
    return now >= max(recovery or state.get('lastAttempt', 0)+60, state.get('deferredUntil', 0))


def retire(state, code):
    # The tombstone and pointer removal share one atomic write. No later
    # package can be removed by cleanup for an earlier consent.
    old = package_path(state)
    target = state['preparedVersion']
    retired = dict(state)
    retired['retired'] = {k: state[k] for k in ('preparedId', 'preparedAuthority',
                                               'preparedVersion', 'prepared', 'policyGeneration')}
    retired['retired']['code'] = code
    retired['excluded'] = sorted(set(state.get('excluded', [])) | {target})
    clear(retired)
    retired.update(lastOutcome=dict(state='failed', code=code, targetVersion=target, utc=int(time.time())))
    save(retired)
    state.clear()
    state.update(retired)
    try:
        old.unlink(missing_ok=True)
    except OSError:
        pass


def excluded(state, target):
    return target in state.get('excluded', []) or (state.get('retired') or {}).get('preparedVersion') == target


def revalidate_prepared(state, latest=None):
    if not state.get('preparedId'):
        return
    if excluded(state, state['preparedVersion']):
        retire(state, 'RELEASE_REVOKED')
        return
    target = state['preparedVersion']
    if not confirm_release(state, target, latest if latest and latest['version']==target else None):
        return
    try:
        verified = parse(fetch(BASE + target + '/serverdeck-unix-catalog-pq.txt', 131072), target)
    except Incompatible:
        retire(state, 'RELEASE_INCOMPATIBLE')
        return
    if verified != state['prepared']:
        retire(state, 'SOURCE_CHANGED')


def confirm_release(state, target, latest=None):
    if excluded(state, target):
        return False
    version(target)
    try:
        exact = metadata(fetch('https://serverdeck.ru/v1/updates/tags/v' + target, 524288), target)
    except Revoked:
        if state.get('preparedVersion') == target:
            retire(state, 'RELEASE_REVOKED')
        else:
            state['excluded'] = sorted(set(state.get('excluded', [])) | {target})
            state.update(state='failed', code='RELEASE_REVOKED')
            save(state)
        return False
    if latest is not None:
        if not latest['hasSetup']:
            raise ConnectionError()
        def setup(row):
            a, = [a for a in row['assets'] if a['name']=='ServerDeckSetup.exe']
            return a['size'], a['digest']
        if setup(latest) != setup(exact):
            raise ValueError()
    return True


def auto_download(state, origin, target=None):
    source = state.get('preparedAuthority')
    if origin == 'restart' and target and state.get('preparedVersion'):
        if version(target) <= version(state['preparedVersion']):
            return False
    return (state['mode'] == 'automatic' and source != 'manual' and
            (origin == 'scheduled' or (origin == 'restart' and source == 'automatic')))


def check(state, origin):
    if origin not in ('manual', 'restart', 'clockRollback', 'scheduled'):
        raise ValueError()
    if origin in ('scheduled', 'clockRollback') and state.get('mode') == 'manual':
        return False
    now = int(time.time())
    if not due(state, origin, now):
        return False
    state.pop('clockRecoveryUntil', None)
    if origin in ('manual', 'restart'):
        state.pop('deferredUntil', None)
    signal.alarm(30)
    state.update(lastAttempt=now, lastObservedUtc=now, code=None, state='checking')
    save(state)
    meta = metadata(fetch(LATEST, 524288))
    target = meta['version']
    if meta['draft'] or meta['prerelease'] or meta['tag_name'] != 'v' + target:
        raise ValueError()
    revalidate_prepared(state, meta)
    if excluded(state, target) or ((not meta['hasSetup'] or version(target) > version(state['currentVersion']))
                                   and not confirm_release(state, target, meta)):
        state.update(state='failed', code='RELEASE_REVOKED', lastCheckOutcome=dict(
            state='failed', code='RELEASE_REVOKED', targetVersion=target, utc=now))
        return False
    if version(target) < (0, 3, 45):
        # Older Windows releases cannot attest to the Unix installation.
        raise Incompatible()
    data = fetch(BASE + target + '/serverdeck-unix-catalog-pq.txt', 131072)
    offer = parse(data, target)
    if (origin == 'restart' and state.get('preparedVersion')
            and version(target) < version(state['preparedVersion'])):
        state.update(state='failed', code='SOURCE_CHANGED', lastCheckOutcome=dict(
            state='failed', code='SOURCE_CHANGED', targetVersion=target, utc=now))
        return False
    if version(target) <= version(state['currentVersion']):
        if state.get('preparedAuthority') == 'automatic':
            state['preparedCode'] = 'SOURCE_CHANGED'
        state.update(state='current', lastSuccess=now, lastCheckOutcome=dict(state='ok', utc=now))
        return True
    state.update(lastSuccess=now, lastCheckOutcome=dict(state='ok', targetVersion=target, utc=now))
    if state.get('preparedId'):
        if state['prepared'] == offer and package_path(state).exists() and digest_ok(offer, package_path(state)):
            state.update(offer, state='ready', preparedCode=None, offerId=state['preparedId'])
            return True
        if state.get('preparedAuthority') != 'manual' or target == state.get('preparedVersion'):
            state['preparedCode'] = 'SOURCE_CHANGED'
    atomic(CATALOG, data)
    state.update(offer, offerId=str(uuid.uuid4()), state='available', bytes=0)
    if auto_download(state, origin, target):
        download(state, 'automatic', confirmed=True)
    return True


class Progress:
    def __init__(self, sink, state):
        self.sink, self.state, self.next = sink, state, 0

    def write(self, block):
        self.sink.write(block)
        self.state['bytes'] += len(block)
        if time.monotonic() >= self.next:
            save(self.state)
            self.next = time.monotonic() + .5


def download(state, authority, confirmed=False):
    signal.alarm(30)
    if state['state'] != 'available' or excluded(state, state['targetVersion']):
        raise ValueError()
    if not confirmed and not confirm_release(state, state['targetVersion']):
        state.update(state='failed', code='RELEASE_REVOKED')
        return
    signal.alarm(1800)
    offer = parse(bounded(CATALOG,131072), state['targetVersion'])
    if any(state[k] != v for k, v in offer.items()):
        raise ValueError()
    state.update(state='downloading', total=state['setupSize'], bytes=0)
    save(state)
    check_capacity(state['setupSize'])
    partial = ROOT / 'update.partial'
    partial.unlink(missing_ok=True)
    try:
        with partial.open('xb') as sink:
            fetch(BASE + state['targetVersion'] + '/' + state['name'], state['setupSize'], Progress(sink, state))
            sink.flush()
            os.fsync(sink.fileno())
        state.update(state='verifying')
        save(state)
        if not digest_ok(offer, partial):
            raise ValueError()
        prepared = dict(state, state='ready', prepared=offer, preparedCode=None,
                        preparedVersion=offer['targetVersion'], preparedId=str(uuid.uuid4()),
                        preparedAuthority=authority, preparedGeneration=state['policyGeneration'],
                        preparedPath=str(APP))
        prepared.pop('startupAttempt', None)
        fence(state)
        partial.replace(package_path(prepared))
        save(prepared)
        state.clear()
        state.update(prepared)
        for path in ROOT.glob('update-*.pkg'):
            if path != package_path(state) and re.fullmatch(r'update-[a-f0-9]{64}\.pkg', path.name):
                try:
                    path.unlink()
                except OSError:
                    pass
    finally:
        partial.unlink(missing_ok=True)


def schedule_files(helper):
    if any(c in helper for c in '\r\n\0'):
        raise ValueError()
    command = ['/usr/bin/python3', '-I', helper, 'tick']
    if MAC:
        label = 'ru.serverdeck.update'
        file = Path.home() / 'Library/LaunchAgents' / (label + '.plist')
        return {file: plistlib.dumps(dict(Label=label, ProgramArguments=command, StartInterval=60))}
    folder = Path.home() / '.config/systemd/user'
    cmd = ' '.join(json.dumps(arg, ensure_ascii=False).replace('%', '%%').replace('$', '$$') for arg in command)
    return {folder/'serverdeck-update.service': f'[Service]\nType=oneshot\nExecStart={cmd}\n'.encode(),
            folder/'serverdeck-update.timer': b'[Timer]\nOnActiveSec=60\nOnUnitActiveSec=60\nAccuracySec=1s\n[Install]\nWantedBy=timers.target\n'}


def check_launch_agent(result, file, known):
    if result.returncode:
        # A failed query is not evidence that the label is free.
        if (result.returncode in (3,113) and
                b'Could not find service "ru.serverdeck.update"' in result.stderr):
            return False
        raise OSError()
    lines = [line.strip() for line in result.stdout.decode().splitlines()]
    if (not file.exists() or 'path = '+str(file) not in lines or
            'program = /usr/bin/python3' not in lines or lines.count('arguments = {') != 1):
        raise PermissionError()
    start = lines.index('arguments = {')+1
    args = lines[start:lines.index('}',start)]
    if not any(args == ['/usr/bin/python3','-I',helper,'tick'] for helper in known):
        raise PermissionError()
    return True


def check_systemd_command(execute, known):
    # Use the structured D-Bus property so whitespace in an installation
    # path cannot be confused with another argument.
    result = execute('/usr/bin/busctl','--user','--json=short','get-property',
                     'org.freedesktop.systemd1',
                     '/org/freedesktop/systemd1/unit/serverdeck_2dupdate_2eservice',
                     'org.freedesktop.systemd1.Service','ExecStart')
    if result.returncode:
        raise OSError()
    jobs = json.loads(result.stdout,object_pairs_hook=unique_object)['data']
    if (not isinstance(jobs,list) or len(jobs)!=1 or len(jobs[0])<3
            or jobs[0][0]!='/usr/bin/python3' or jobs[0][2] is not False or
            not any(jobs[0][1] == ['/usr/bin/python3','-I',helper,'tick'] for helper in known)):
        raise PermissionError()


def schedule(enabled):
    # Remember exact old actions across a move or an interrupted registration.
    record = ROOT/'schedule-owner.json'
    known = json.loads(bounded(record)) if record.exists() else []
    helper = str(HERE/'update.py')
    files = schedule_files(helper)
    previous = [schedule_files(path) for path in known]
    for path in files:
        if os.path.lexists(path):
            if (path.is_symlink() or path.lstat().st_uid != os.getuid() or
                    bounded(path, 65536) not in [entry[path] for entry in previous]):
                raise PermissionError()
    if not enabled and not known:
        return

    def execute(binary, *args):
        return subprocess.run([binary, *args], capture_output=True, timeout=5)

    def ctl(*args):
        result = execute('/usr/bin/systemctl', '--user', *args)
        if result.returncode:
            raise OSError()
        return result.stdout.decode()

    if MAC:
        file, = files
        domain = f'gui/{os.getuid()}'
        job = domain + '/ru.serverdeck.update'
        loaded = execute('/bin/launchctl','print',job)
        if check_launch_agent(loaded,file,known):
            if execute('/bin/launchctl','bootout',job).returncode:
                raise OSError()
    else:
        reload_owned = False
        for path in files:
            description = ctl('show',path.name,'-p','LoadState','-p','FragmentPath','-p','DropInPaths','-p','NeedDaemonReload')
            properties = dict(line.split('=',1) for line in description.splitlines() if '=' in line)
            fragment = properties.get('FragmentPath')
            if (properties.get('LoadState') not in ('not-found','loaded') or
                    properties.get('DropInPaths') or (fragment and fragment != str(path))):
                raise PermissionError()
            if properties['LoadState']=='loaded':
                if fragment != str(path):
                    raise PermissionError()
                if path.suffix=='.service':
                    check_systemd_command(execute,known)
            if properties.get('NeedDaemonReload') == 'yes' or (fragment and not path.exists()):
                # All existing files matched a previously recorded command
                # above. This also covers a failed reload after removal.
                if not known or (fragment and fragment != str(path)):
                    raise PermissionError()
                reload_owned = True
        if reload_owned:
            ctl('daemon-reload')
    if enabled:
        atomic(record,json.dumps(sorted(set(known+[helper]))).encode())
        for path, content in files.items():
            path.parent.mkdir(parents=True,exist_ok=True)
            atomic(path,content)
        if MAC:
            if execute('/bin/launchctl','bootstrap',domain,str(file)).returncode:
                raise OSError()
        else:
            ctl('daemon-reload')
            ctl('enable','--now','serverdeck-update.timer')
            ctl('is-active','serverdeck-update.timer')
        atomic(record,json.dumps([helper]).encode())
    else:
        if not MAC and any(path.exists() for path in files):
            ctl('disable','--now','serverdeck-update.timer')
        for path in files:
            path.unlink(missing_ok=True)
        if not MAC:
            ctl('daemon-reload')
        record.unlink(missing_ok=True)


def authorized(state, prepared, generation):
    return (state.get('preparedId') == prepared and state.get('preparedCode') is None
            and not excluded(state, state.get('preparedVersion'))
            and state['policyGeneration'] == generation
            and (state['preparedAuthority'] == 'manual' or
                 (state['preparedAuthority'] == 'automatic' and state['mode'] == 'automatic'
                  and owns_schedule(state) and state.get('preparedGeneration') == generation
                  and state.get('preparedPath') == str(APP)))
            and version(state['preparedVersion']) > version(state['currentVersion']))


def exchange(left, right):
    libc = ctypes.CDLL(None, use_errno=True)
    a, b = os.fsencode(left), os.fsencode(right)
    result = libc.renamex_np(a, b, 2) if MAC else libc.renameat2(-100, a, -100, b, 2)
    if result:
        raise OSError(ctypes.get_errno(), 'Atomic swap failed')


def install(state, prepared, generation):
    if not authorized(state, prepared, generation):
        raise PermissionError()
    target = state['preparedVersion']
    signal.alarm(30)
    latest = metadata(fetch(LATEST, 524288))
    if not latest['hasSetup'] and latest['version'] != target:
        confirm_release(state, latest['version'], latest)
    revalidate_prepared(state, latest)
    if not latest['hasSetup'] and not excluded(state, latest['version']):
        raise ConnectionError()
    if state.get('preparedId') != prepared:
        raise Revoked()
    if state['preparedAuthority'] == 'manual':
        verified = state['prepared']
    else:
        if latest['tag_name'] != 'v' + target or latest['draft'] or latest['prerelease']:
            state['preparedCode'] = 'SOURCE_CHANGED'
            raise ValueError()
        verified = parse(fetch(BASE + target + '/serverdeck-unix-catalog-pq.txt', 131072), target)
    signal.alarm(600)
    archive = package_path(state)
    if state['prepared'] != verified or not digest_ok(verified, archive):
        state['preparedCode'] = 'INVALID_ARTIFACT'
        raise ValueError()
    name = 'ServerDeck.app' if MAC else 'ServerDeck'
    if APP.name != name or APP.stat().st_uid != os.getuid() or ROOT.resolve().is_relative_to(APP):
        raise PermissionError()
    if not MAC:
        allowed = {'serverdeck','lib','data','serverdeck-mcp','update.py','version','update-policy-pq.json','mldsa-native-LICENSE.txt'}
        if any(item.name not in allowed for item in APP.iterdir()):
            raise PermissionError()
    # Until the commit (or rollback) is durable, tmp can contain the only
    # surviving old installation. It must not be auto-deleted on unwinding.
    tmp = tempfile.mkdtemp(dir=APP.parent, prefix='.serverdeck-restore-')
    cleanup = True
    try:
        package = Path(tmp) / name
        command = (['/usr/bin/ditto', '-x', '-k', str(archive), tmp] if MAC else
                   ['/usr/bin/tar', '-xzf', str(archive), '-C', tmp, '--no-same-owner'])
        subprocess.run(command, check=True, capture_output=True, timeout=300)
        if MAC:
            subprocess.run(['/usr/bin/codesign', '--verify', '--deep', '--strict', str(package)], check=True)
        if (package / HERE.relative_to(APP) / 'version').read_text().strip() != target:
            raise ValueError()
        if not authorized(read_state(), prepared, generation):
            raise PermissionError()
        committed = state.copy()
        clear(committed)
        committed.update(currentVersion=target, lastOutcome=dict(state='installed', targetVersion=target, utc=int(time.time())))
        journal = ROOT / 'pending-exchange.json'
        if journal.exists():
            raise PermissionError()
        attempt = dict(activePath=str(APP), backup=str(package), targetVersion=target,
                       previousVersion=state['currentVersion'], preparedId=prepared,
                       generation=generation, utc=int(time.time()))
        atomic(journal, json.dumps(attempt).encode())
        cleanup = False
        try:
            exchange(APP, package)
        except OSError:
            # The atomic exchange syscall failed without changing either path.
            cleanup = True
            journal.unlink(missing_ok=True)
            raise
        try:
            save(committed)
        except Exception:
            try:
                exchange(APP, package)
                cleanup = True
            except Exception:
                # The verified new package remains live. Preserve the previous
                # bundle for recovery even if recording the failure also fails.
                atomic(ROOT / 'restore.json', json.dumps(attempt).encode())
            journal.unlink(missing_ok=True)
            raise
        state.clear()
        state.update(committed)
        # Publication is final. A failed cleanup leaves the journal *and*
        # backup to the recovery reader, never a stale failure snapshot.
        try:
            journal.unlink(missing_ok=True)
        except OSError:
            return
        cleanup = True
        try:
            archive.unlink()
        except OSError:
            pass
    finally:
        if cleanup:
            shutil.rmtree(tmp, ignore_errors=True)


def recover_exchange():
    """Only under both leases. Never delete an old bundle based on JSON paths."""
    journal = ROOT / 'pending-exchange.json'
    if not journal.exists():
        return
    attempt = json.loads(bounded(journal), object_pairs_hook=unique_object)
    original = stored_state()
    if attempt['activePath'] != str(APP):
        # A different installation must not consume this attempt.
        atomic(ROOT / 'restore.json', bounded(journal))
        journal.unlink()
        return
    target = attempt['targetVersion']
    installed = (HERE / 'version').read_text().strip()
    backup = Path(attempt['backup'])
    same = (original.get('preparedId') == attempt['preparedId'] and
            original.get('preparedVersion') == target and
            original.get('policyGeneration') == attempt['generation'])
    committed = (original['currentVersion'] == target and
                 original.get('lastOutcome', {}).get('state') == 'installed')
    prior = backup / HERE.relative_to(APP) / 'version'
    if (installed == target and (same or committed) and
            backup.parent.parent == APP.parent and backup.name == APP.name and
            prior.is_file() and prior.read_text().strip() == attempt['previousVersion']):
        clear(original)
        original.update(currentVersion=target, lastOutcome=dict(
            state='installed', targetVersion=target, utc=attempt['utc']))
        save(original)
        # Keep the location of the retained copy for manual recovery.
        atomic(ROOT / 'previous-bundle.json', bounded(journal))
    elif installed == attempt['previousVersion'] and same:
        original.update(state='failed', code='UPDATE_INTERRUPTED', startupAttempt=attempt['preparedId'],
                        lastOutcome=dict(state='failed', code='UPDATE_INTERRUPTED',
                                         targetVersion=target, utc=attempt['utc']))
        save(original)
    else:
        atomic(ROOT / 'restore.json', bounded(journal))
    journal.unlink()


def owns_schedule(state):
    return state.get('activePath') == str(APP)


def bind_installation(state):
    # Only the foreground owner holding owner.lock may select another copy.
    moved = not owns_schedule(state)
    if moved:
        if state.get('preparedAuthority') == 'automatic':
            clear(state)
        if state['policyGeneration'] == 2**63-1:
            if state['mode'] == 'automatic':
                state.update(mode='notify',schedulerCode='SCHEDULER_UNAVAILABLE')
        else:
            state['policyGeneration'] += 1
        state['activePath'] = str(APP)
    if state['mode'] == 'automatic' or state.get('schedulerCode'):
        state.update(schedulerCode='SCHEDULER_UNAVAILABLE')
        save(state)
        try:
            schedule(state['mode'] == 'automatic')
            state.update(schedulerCode=None)
        except Exception:
            pass
    save(state)


def record_failure(state, applying, exc):
    phase = state['state']
    now = int(time.time())
    code = (state.get('preparedCode') if applying else None) or (
        'DISK_SPACE' if isinstance(exc, DiskSpace) else
        'NETWORK_UNAVAILABLE' if isinstance(exc, ConnectionError) else
        'TIMEOUT' if isinstance(exc, TimeoutError) else
        'CANCELLED' if isinstance(exc, InterruptedError) else
        'INVALID_ARTIFACT' if phase == 'verifying' else
        'RELEASE_INCOMPATIBLE' if isinstance(exc, Incompatible) else
        'INVALID_CATALOG' if isinstance(exc, ValueError) else
        'STORAGE_IO')
    state.update(state='failed', code=code)
    target = state.get('preparedVersion' if applying else 'targetVersion')
    outcome = dict(state='failed', utc=now, code=code, targetVersion=target)
    if isinstance(exc, Revoked):
        state['code'] = state['retired']['code']
    elif applying:
        state['lastOutcome'] = outcome
    else:
        state['lastCheckOutcome'] = outcome


def change_mode(state, mode):
    if mode not in ('manual','notify','automatic'):
        raise ValueError()
    if state['mode'] != mode:
        if mode == 'automatic':
            if state['policyGeneration'] == 2**63-1:
                raise ValueError()
            state['policyGeneration'] += 1
        elif state.get('preparedAuthority') == 'automatic':
            clear(state)
        state['mode'] = mode
    state.update(activePath=str(APP),schedulerCode='SCHEDULER_UNAVAILABLE')
    save(state)
    try:
        schedule(mode=='automatic')
        state.update(schedulerCode=None)
    except Exception:
        pass


def boot_id():
    if MAC:
        value = subprocess.check_output(['/usr/sbin/sysctl','-n','kern.bootsessionuuid'], timeout=2)
        return str(uuid.UUID(value.decode().strip()))
    return str(uuid.UUID(Path('/proc/sys/kernel/random/boot_id').read_text().strip()))


def mark_launch():
    atomic(ROOT/'launch-intent.json',json.dumps(dict(
        path=str(APP), attempt=uuid.uuid4().hex, boot=boot_id(), created=time.monotonic(), utc=time.time())).encode())


def launch_pending():
    marker = ROOT/'launch-intent.json'
    if not marker.exists():
        return False
    record = json.loads(bounded(marker, 8192), object_pairs_hook=unique_object)
    return (record['path'] == str(APP) and 0 <= time.monotonic()-record['created'] < 35
            and record.get('boot') == boot_id())


def run(args):
    with ExitStack() as handles:
        if args[0] != 'restart':
            return locked(args, handles)
        intent, old_pid = args[4], int(args[3])
        try:
            status = locked(args, handles)
            if status:
                raise OSError()
        except Exception:
            if intent != 'quit':
                try:
                    launch_failure()
                except Exception:
                    pass
        finally:
            signal.alarm(0)
            try:
                handles.close()
            finally:
                # Restart belongs to the accepted user intent even if no
                # update could be applied. APP is always the live bundle.
                reopen(intent, old_pid)


def recover_for(action):
    if action in ('tick', 'restart') and not owns_schedule(stored_state()):
        return False
    recover_exchange()
    return True


def apply_once(state, prepared, generation):
    # A normal launch may not retry this exact handoff. Explicit restarts
    # and later scheduled checks remain eligible with valid authority.
    if not authorized(state, prepared, generation):
        raise PermissionError()
    state['startupAttempt'] = prepared
    save(state)
    install(state, prepared, generation)


def project_recovery(state):
    restore = ROOT / 'restore.json'
    if restore.exists():
        prior = json.loads(bounded(restore), object_pairs_hook=unique_object)
        if (prior['activePath'] == str(APP) and prior['targetVersion'] == state['currentVersion']
                and Path(prior['backup']).is_dir()):
            state['lastOutcome'] = dict(state='failed', code='RECOVERY_REQUIRED',
                                        targetVersion=state['currentVersion'], utc=prior['utc'])
            return
    error = ROOT / 'launch-error.json'
    if error.exists():
        failure = json.loads(bounded(error), object_pairs_hook=unique_object)
        if failure['targetVersion'] == state['currentVersion']:
            state['lastOutcome'] = failure


def locked(args, handles):
    action = args[0]
    info = ROOT.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o077:
        raise PermissionError()
    if action in ('tick', 'restart', 'startup'):
        lock = os.open(ROOT / 'owner.lock', os.O_RDWR | os.O_NOFOLLOW)
        handles.callback(os.close, lock)
        if action == 'restart':
            signal.alarm(20)
            fcntl.flock(lock, fcntl.LOCK_EX)
            signal.alarm(0)
            if args[4]!='quit':
                # Register while holding the owner lease, before update.lock
                # can fail. The callback runs before releasing owner.lock.
                handles.callback(mark_launch)
        else:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    # A UI-owned child can outlive its parent. All state publishers, including
    # startup, acquire this second lease before reading policy. Never wait for
    # it while holding an exclusive UI reservation.
    if action not in ('live', 'snapshot'):
        writer = os.open(ROOT / 'update.lock', os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW, 0o600)
        handles.callback(os.close, writer)
        try:
            fcntl.flock(writer, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return 76
        if action=='tick' and launch_pending():
            return
        if not recover_for(action):
            return 76 if action == 'restart' else 0
    state = read_state()
    if action == 'bind':
        (ROOT/'launch-intent.json').unlink(missing_ok=True)
        bind_installation(state)
        return
    if action == 'startup' and state['currentVersion'] != args[1]:
        return
    applying = action in ('restart', 'startup')
    try:
        if action in ('snapshot', 'live'):
            if action == 'snapshot' and state['state'] in ('checking', 'downloading', 'verifying'):
                state.update(state='failed', code='UPDATE_INTERRUPTED')
            project_recovery(state)
            print(json.dumps(state))
            return
        if action == 'mode':
            change_mode(state,args[1])
        elif action == 'defer':
            state.update(deferredUntil=int(time.time()) + 3600)
        elif action == 'check':
            check(state, args[1])
        elif action == 'download':
            if [state['targetVersion'], state['offerId']] != args[1:]:
                raise ValueError()
            download(state, 'manual')
        elif action == 'startup':
            if not startup_allowed(state):
                return
            apply_once(state, state['preparedId'], state['policyGeneration'])
            return handoff_committed_startup()
        elif action == 'restart':
            apply_once(state, args[1], int(args[2]))
        elif action == 'tick':
            if state['mode'] != 'automatic':
                return
            checked = check(state, 'scheduled')
            save(state)
            if checked and state.get('preparedAuthority') == 'automatic' and state.get('preparedCode') is None:
                applying = True
                apply_once(state, state['preparedId'], state['policyGeneration'])
        else:
            raise ValueError()
    except Exception as exc:
        record_failure(state, applying, exc)
    finally:
        signal.alarm(0)
    save(state)


def handoff_committed_startup():
    # The bundle was already exchanged and its durable installed outcome is
    # final. Even an unavailable launch marker must force the old GUI out.
    try:
        mark_launch()
    except Exception:
        try:
            launch_failure()
        except Exception:
            pass
    return 10


def startup_allowed(state):
    return (state.get('preparedId') is not None and state.get('preparedCode') is None and
            state.get('startupAttempt') != state['preparedId'] and
            authorized(state, state['preparedId'], state['policyGeneration']))


def launch_failure():
    # Keep launch errors separate from package state so a late helper cannot
    # overwrite another owner's update policy or newer installation.
    atomic(ROOT / 'launch-error.json', json.dumps(dict(
        state='failed', code='GUI_LAUNCH_FAILED', utc=int(time.time()),
        targetVersion=(HERE / 'version').read_text().strip())).encode())


def await_ready(child, marker, expected, clock=time.monotonic, sleep=time.sleep):
    deadline = clock() + 15
    while clock() < deadline:
        if child.poll() is not None:
            return False
        try:
            if marker.read_text() == expected:
                return True
        except FileNotFoundError:
            pass
        sleep(.05)
    return False


def reopen(intent, pid):
    if intent not in ('visible', 'tray'):
        return
    for _ in range(150):
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            break
        time.sleep(.1)
    else:
        launch_failure()
        return
    exe = APP / ('Contents/MacOS/ServerDeck' if MAC else 'serverdeck')
    token = uuid.uuid4().hex
    env = dict(os.environ, SERVERDECK_RESTORE=intent, SERVERDECK_SKIP_STARTUP='1',
               SERVERDECK_READY=token)
    folder = ROOT / ('launch-' + token)
    try:
        folder.mkdir(mode=0o700)
        try:
            child = subprocess.Popen([str(exe)], cwd=APP.parent, start_new_session=True, env=env)
            version_id = (HERE / 'version').read_text().strip()
            if not await_ready(child, folder / 'ready', f'{token}:{child.pid}:{version_id}'):
                launch_failure()
                return
            (ROOT / 'launch-error.json').unlink(missing_ok=True)
        finally:
            shutil.rmtree(folder, ignore_errors=True)
    except OSError:
        launch_failure()


def interrupt(signum, _frame):
    if signum == signal.SIGALRM:
        raise TimeoutError()
    raise InterruptedError()


if __name__ == '__main__':
    os.umask(0o077)
    signal.signal(signal.SIGALRM, interrupt)
    signal.signal(signal.SIGTERM, interrupt)
    try:
        if sys.argv[1] == 'reopen':
            reopen('visible', int(sys.argv[2]))
        else:
            sys.exit(run(sys.argv[1:]) or 0)
    except BlockingIOError:
        sys.exit(75)
    except Exception:
        sys.exit(1)
