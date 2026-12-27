"""Only pure decisions and synthetic files. Never launch the updater or app."""
import hashlib
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch, Mock

if sys.platform == 'win32':
    with patch.dict(sys.modules, {'fcntl': Mock()}):
        import update
else:
    import update


def meta_bytes(target, exact=False, missing=False):
    names = [] if exact else ['serverdeck-update-catalog-pq.txt']
    if not missing:
        names.append('ServerDeckSetup.exe')
    return json.dumps(dict(tag_name='v'+target, draft=False, prerelease=False,
        published_at='2026-01-01T00:00:00Z', assets=[dict(name=name, state='uploaded',
        size=42, digest='sha256:'+'1'*64, browser_download_url=update.BASE+target+'/'+name)
        for name in names])).encode()


ID = '00000000-0000-4000-8000-000000000001'


def persisted(path, current, target, generation):
    offer = dict(targetVersion=target, name=f'ServerDeck-{target}-{update.SUFFIX}', setupSize=3,
                 sha256='a'*64, notes='text', publishedUTC=123, bootstrapAbi=1, storeFormat=2,
                 compatibility='compatible', compatibilityReason='', platform=update.PLATFORM)
    return dict(offer, activePath=str(path), currentVersion=current, mode='automatic',
                policyGeneration=generation, preparedId=ID, preparedPath='/old', preparedGeneration=generation,
                preparedVersion=target, preparedAuthority='manual', prepared=offer, state='ready', bytes=3, offerId=ID)


class UnixUpdateTests(unittest.TestCase):
    def test_strict_version(self):
        for value in ('0.1.1-preview', '65536.0.0', '01.2.3', 'v1.2.3', '1.2.3+4'):
            with self.assertRaises(ValueError):
                update.version(value)
        self.assertGreater(update.version('1.10.0'), update.version('1.9.9'))

    def test_reservation_fences(self):
        state = dict(state='ready', preparedId='a', mode='automatic', policyGeneration=4,
                     preparedAuthority='automatic', preparedVersion='1.0.0', currentVersion='0.9.9',
                     activePath=str(update.APP), preparedPath=str(update.APP), preparedGeneration=4)
        self.assertTrue(update.authorized(state, 'a', 4))
        self.assertFalse(update.authorized(state, 'a', 3))
        self.assertFalse(update.authorized(state, 'b', 4))
        for change in (dict(mode='notify'), dict(mode='manual'), dict(currentVersion='1.0.0'),
                       dict(currentVersion='2.0.0'), dict(preparedCode='RELEASE_REVOKED')):
            self.assertFalse(update.authorized({**state, **change}, 'a', 4))

    def test_catalog_bounds_platform_and_verification(self):
        name = 'ServerDeck-1.0.0-' + update.SUFFIX
        data = (b'SDCATALOG003\nkey\n' + b'0'*6618 + b'\nSDRELEASES002\nSDUNIX001\n' +
                json.dumps(dict(version='1.0.0', published=123, issued=124, bootstrapAbi=1, storeFormat=2, notes='text',
                                assets={f'ServerDeck-1.0.0-{suffix}': [100,'a'*64] for suffix in
                                        ('macOS-universal.zip','Ubuntu-24.04-x64.tar.gz')})).encode() + b'\n')
        with patch.object(update, 'verify', side_effect=ValueError()):
            with self.assertRaises(ValueError):
                update.parse(data, '1.0.0')
        with patch.object(update, 'verify') as verifier:
            self.assertEqual(update.parse(data, '1.0.0')['name'], name)
            verifier.assert_called_once()
            malformed = data.replace(b'"bootstrapAbi": 1',b'"bootstrapAbi": 2').replace(name.encode(),b'invalid')
            state = persisted('/old','0.9.0','1.0.0',1)
            with patch.object(update, 'fetch', side_effect=[meta_bytes('1.0.0',True),malformed]), \
                    patch.object(update, 'retire') as retire, patch.object(Path, 'unlink') as remove:
                with self.assertRaises(ValueError):
                    update.revalidate_prepared(state)
                retire.assert_not_called()
                remove.assert_not_called()
                self.assertEqual(state['preparedId'], ID)
            for field in (b'bootstrapAbi',b'storeFormat'):
                old=field+(b'": 1' if field==b'bootstrapAbi' else b'": 2')
                with self.assertRaises(update.Incompatible):
                    update.parse(data.replace(old,field+b'": 3'), '1.0.0')
            with patch.object(update.time, 'time', return_value=100):
                update.parse(data.replace(b'124',b'400'), '1.0.0')
                for bad in (data.replace(b'124', b'401'), data.replace(b'123', b'125')):
                    with self.assertRaises(ValueError):
                        update.parse(bad, '1.0.0')
            for invalid in (data.replace(name.encode(), b'other'), data.replace(b'SDUNIX001', b'other'),
                            data.replace(b'100,', b'0,'), data + b' '*131072):
                with self.assertRaises((ValueError, KeyError)):
                    update.parse(invalid, '1.0.0')
            with self.assertRaises(ValueError):
                update.parse(data, '2.0.0')

    def test_archive_damage(self):
        with tempfile.TemporaryDirectory() as folder:
            archive = Path(folder)/'archive'
            state = dict(setupSize=3, sha256=hashlib.sha256(b'abc').hexdigest())
            for content, valid in ((b'abc', True), (b'xxx', False), (b'ab', False)):
                archive.write_bytes(content)
                self.assertEqual(update.digest_ok(state, archive), valid)

    def test_failed_registration_keeps_durable_revocation(self):
        stored = []
        initial = dict(mode='automatic', policyGeneration=7, state='ready',
                       preparedId='old', preparedAuthority='automatic', preparedVersion='1.0.0')
        with tempfile.TemporaryDirectory() as tmp, patch.object(update, 'ROOT', Path(tmp)), \
                patch.object(update.os, 'open', return_value=3), patch.object(update.os, 'close'), \
                patch.object(update, 'fcntl', Mock(LOCK_EX=2, LOCK_NB=4)), \
                patch.object(update.os, 'O_NOFOLLOW', 0, create=True), \
                patch.object(update, 'read_state', return_value=initial), \
                patch.object(update, 'save', side_effect=lambda state: stored.append(state.copy())), \
                patch.object(update, 'schedule', side_effect=OSError()), \
                patch.object(update.signal, 'alarm', create=True), \
                patch.object(update.os, 'getuid', return_value=0, create=True), \
                patch.object(Path, 'lstat', return_value=Mock(st_mode=0o40700, st_uid=0)):
            update.run(['mode', 'manual'])
        for state in stored:
            self.assertEqual(state['policyGeneration'], 7)
            self.assertEqual(state['mode'], 'manual')
            self.assertNotIn('preparedId', state)
        self.assertEqual(stored[-1]['schedulerCode'], 'SCHEDULER_UNAVAILABLE')

    def test_clock_rollback_and_manual_bypass(self):
        state = dict(lastAttempt=500, deferredUntil=3900, lastObservedUtc=501)
        self.assertFalse(update.due(state, 'scheduled', 400))
        self.assertEqual(state['clockRecoveryUntil'], 4000)
        self.assertEqual(state['lastAttempt'], 500)
        self.assertFalse(update.due(state, 'scheduled', 3999))
        self.assertFalse(update.due(state, 'scheduled', 200))
        self.assertEqual(state['clockRecoveryUntil'], 3800)
        self.assertTrue(update.due(state, 'manual', 201))
        self.assertFalse(update.due(state, 'scheduled', 3800))
        self.assertTrue(update.due(state, 'scheduled', 3900))

    def test_clock_report_precedes_network(self):
        state = dict(lastAttempt=100, lastObservedUtc=100)
        with patch.object(update, 'fetch') as fetch, patch.object(update.time, 'time', return_value=80):
            self.assertFalse(update.check(state, 'clockRollback'))
            fetch.assert_not_called()
        self.assertEqual(state['clockRecoveryUntil'], 3680)

    def test_manual_consent_survives_new_offer(self):
        state = dict(mode='automatic', preparedAuthority='manual', preparedVersion='1.0.0',
                     preparedId='a', currentVersion='0.8.0', policyGeneration=5, prepared={})
        self.assertTrue(update.startup_allowed(state))
        self.assertFalse(update.startup_allowed(dict(state, startupAttempt='a')))
        for origin in ('scheduled', 'restart'):
            self.assertFalse(update.auto_download(state, origin))
            self.assertTrue(update.auto_download(dict(state, preparedAuthority='automatic'), origin))
        with patch.object(update, 'fetch', side_effect=[
                meta_bytes('2.0.0'),
                meta_bytes('1.0.0', True), b'old', meta_bytes('2.0.0', True), b'catalog']), \
                patch.object(update, 'parse', side_effect=[{}, {'targetVersion':'2.0.0'}]), \
                patch.object(update, 'save'), patch.object(update, 'atomic'), \
                patch.object(update.signal, 'alarm', create=True), patch.object(update, 'download') as download:
            update.check(state, 'restart')
            download.assert_not_called()
        self.assertEqual(state['preparedId'], 'a')
        self.assertEqual(state['targetVersion'], '2.0.0')
        self.assertEqual(state['state'], 'available')

    def test_failed_download_preserves_package_and_reports_progress(self):
        state = dict(state='available', setupSize=3, name='test', targetVersion='2.0.0',
                     preparedId='a', preparedAuthority='manual', preparedVersion='1.0.0',
                     prepared=dict(sha256='a'*64), sha256='b'*64)
        snapshots = []
        with tempfile.TemporaryDirectory() as tmp, patch.object(update, 'ROOT', Path(tmp)), \
                patch.object(update, 'bounded', return_value=b'catalog'), patch.object(update, 'parse', return_value=state.copy()), \
                patch.object(update.signal, 'alarm', create=True), \
                patch.object(update, 'save', side_effect=lambda s: snapshots.append((s['state'],s['bytes']))), \
                patch.object(update, 'fetch', side_effect=lambda _, limit, sink: sink.write(b'bad')):
            previous = update.package_path(state)
            previous.write_bytes(b'old')
            with self.assertRaises(ValueError):
                update.download(state, 'manual', confirmed=True)
            self.assertEqual(previous.read_bytes(), b'old')
            self.assertEqual(state['preparedId'], 'a')
        self.assertIn(('downloading', 3), snapshots)
        self.assertIn(('verifying', 3), snapshots)

    def test_exact_revocation_ends_manual_hold_but_outage_does_not(self):
        state = dict(mode='automatic', preparedAuthority='manual', preparedVersion='1.0.0',
                     preparedId='a', currentVersion='0.8.0', policyGeneration=5, prepared={'sha256':'a'*64})
        with patch.object(update, 'fetch', side_effect=OSError()):
            with self.assertRaises(OSError):
                update.revalidate_prepared(state)
        self.assertIn('preparedId', state)
        with patch.object(update, 'fetch', side_effect=update.Revoked()), \
                patch.object(update, 'save') as save, patch.object(Path, 'unlink'):
            update.revalidate_prepared(state)
        recovered = json.loads(json.dumps(save.call_args.args[0]))
        self.assertNotIn('preparedAuthority', recovered)
        self.assertEqual(recovered['retired']['code'], 'RELEASE_REVOKED')
        self.assertTrue(update.auto_download(recovered, 'scheduled'))

    def test_active_installation_replaces_moved_path_and_reports_failure(self):
        state = dict(mode='automatic', activePath='/old', policyGeneration=5)
        with patch.object(update, 'save'), patch.object(update, 'schedule') as schedule:
            self.assertFalse(update.owns_schedule(state))
            update.bind_installation(state)
            self.assertTrue(update.owns_schedule(state))
            self.assertEqual(state['policyGeneration'], 6)
            schedule.assert_called_once_with(True)
            schedule.side_effect = OSError()
            update.bind_installation(state)
            self.assertEqual(state['schedulerCode'], 'SCHEDULER_UNAVAILABLE')
            with patch.object(update, 'APP', Path('/old')):
                self.assertFalse(update.owns_schedule(state))

    def test_relaunch_failure_is_durable_and_quit_is_final(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(update,'ROOT',Path(tmp)), \
                patch.object(update.os, 'kill', side_effect=ProcessLookupError()), \
                patch.object(update.subprocess, 'Popen', side_effect=OSError()) as launch, \
                patch.object(update, 'launch_failure') as failure:
            update.reopen('quit', 1)
            launch.assert_not_called()
            update.reopen('tray', 1)
            failure.assert_called_once()
        with patch.object(update.os, 'kill'), patch.object(update.time, 'sleep'), \
                patch.object(update, 'launch_failure') as failure:
            update.reopen('visible', 1)
            failure.assert_called_once()

    def test_retired_latest_cannot_be_offered_or_installed_again(self):
        state = dict(mode='automatic', preparedAuthority='manual', preparedVersion='1.0.0',
                     preparedId='a', currentVersion='0.8.0', policyGeneration=5, prepared={'sha256':'a'*64})
        meta = meta_bytes('1.0.0')
        with patch.object(update, 'fetch', side_effect=[meta, update.Revoked(), meta]), \
                patch.object(update, 'save'), patch.object(Path, 'unlink'), \
                patch.object(update.signal, 'alarm', create=True), patch.object(update,'download') as download:
            self.assertFalse(update.check(state, 'scheduled'))
            recovered = json.loads(json.dumps(state))
            self.assertFalse(update.check(recovered, 'manual'))
            self.assertEqual(recovered['code'], 'RELEASE_REVOKED')
            self.assertTrue(update.excluded(recovered, '1.0.0'))
            download.assert_not_called()
            self.assertFalse(update.authorized(dict(recovered, preparedId='a', preparedVersion='1.0.0',
                                                    preparedAuthority='automatic'), 'a', 5))

    def test_stale_writers_and_damaged_policy_fail_closed(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(update, 'HERE', Path(tmp)), \
                patch.object(update, 'STATE', Path(tmp)/'state'):
            (update.HERE/'version').write_text('1.0.0')
            update.STATE.write_bytes(json.dumps(dict(mode='manual', policyGeneration=6, currentVersion='1.0.0',bytes=0,state='idle')).encode())
            with self.assertRaises(PermissionError):
                update.save(dict(mode='automatic', policyGeneration=5))
            with patch.dict(update.os.environ, SERVERDECK_UPDATE_OWNER='123'), \
                    patch.object(update.os, 'getppid', return_value=456):
                with self.assertRaises(PermissionError):
                    update.fence(dict(policyGeneration=6))
            for broken in (b'{', b'{}', b'[]'):
                update.STATE.write_bytes(broken)
                with self.assertRaises(ValueError):
                    update.read_state()
                self.assertEqual(update.STATE.read_bytes(), broken)

    def test_http_and_disk_limits(self):
        with patch.object(Path, 'read_bytes', return_value=b'{"downloadHosts":[]}'), \
                patch.object(update.http.client, 'HTTPSConnection') as connect:
            response = connect.return_value.getresponse.return_value
            for status in (403, 429, 404, 500):
                response.status = status
                with self.assertRaises(ConnectionError):
                    update.fetch(update.LATEST, 100)
            response.status = 200
            response.read.side_effect = [b'abc', b'']
            update.fetch(update.LATEST, 3, Mock())
            response.read.assert_called_with(65536)
        with patch.object(update.shutil, 'disk_usage', return_value=Mock(free=64*1024*1024+1)):
            update.check_capacity(1)
            with self.assertRaises(update.DiskSpace):
                update.check_capacity(2)

    def test_failed_preparation_retains_install_outcome(self):
        for error, code in ((ConnectionError(), 'NETWORK_UNAVAILABLE'), (update.DiskSpace(), 'DISK_SPACE'),
                            (ValueError(), 'INVALID_ARTIFACT')):
            state = dict(state='verifying', targetVersion='2.0.0', lastOutcome={'state':'installed'})
            update.record_failure(state, False, error)
            recovered = json.loads(json.dumps(state))
            self.assertEqual(recovered['lastOutcome']['state'], 'installed')
            self.assertEqual(recovered['lastCheckOutcome']['code'], code)
            self.assertEqual(recovered['lastCheckOutcome']['targetVersion'], '2.0.0')

    def test_manual_and_restart_clear_both_delays(self):
        for origin in ('manual','restart'):
            state = dict(mode='manual', deferredUntil=100000, clockRecoveryUntil=200000, currentVersion='1.0.0')
            with patch.object(update, 'fetch', return_value=meta_bytes('1.0.0')), \
                    patch.object(update, 'parse', return_value={}), \
                    patch.object(update, 'save'), patch.object(update.signal, 'alarm', create=True):
                update.check(state, origin)
            self.assertNotIn('deferredUntil', state)
            self.assertNotIn('clockRecoveryUntil', state)

    def test_readiness_is_bound_to_attempt_and_early_exit_is_failure(self):
        child = Mock()
        marker = Mock()
        marker.read_text.return_value = 'token:1:1.0.0'
        child.poll.return_value = 1
        self.assertFalse(update.await_ready(child, marker, 'token:1:1.0.0'))
        child.poll.return_value = None
        self.assertTrue(update.await_ready(child, marker, 'token:1:1.0.0'))
        clock = Mock(side_effect=[0, 0, 15])
        self.assertFalse(update.await_ready(child, marker, 'other:2:1.0.0', clock, Mock()))

    def test_restart_releases_leases_before_open_even_after_failure(self):
        for result in (TimeoutError(), 76, OSError()):
            order = []
            def locked(args, handles):
                handles.callback(order.append, 'release')
                if isinstance(result, Exception):
                    raise result
                return result
            with patch.object(update, 'locked', side_effect=locked), \
                    patch.object(update.signal, 'alarm', create=True), \
                    patch.object(update, 'launch_failure') as failure, \
                    patch.object(update, 'reopen', side_effect=lambda intent, pid: order.append(intent)):
                update.run(['restart', 'a', '1', '123', 'visible'])
                failure.assert_called_once()
                self.assertEqual(order, ['release', 'visible'])
                update.run(['restart', 'a', '1', '123', 'quit'])
                failure.assert_called_once()
                self.assertEqual(order[-2:], ['release', 'quit'])

    def test_install_commit_and_double_fault_preserve_the_old_bundle(self):
        for fault in ('none', 'save', 'rollback', 'cleanup'):
            with tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp)/'root'
                root.mkdir()
                app = Path(tmp)/'ServerDeck'
                app.mkdir()
                (app/'version').write_text('1.0.0')
                state = dict(currentVersion='1.0.0', preparedVersion='2.0.0', preparedAuthority='manual',
                             preparedId='a', mode='manual', policyGeneration=1,
                             prepared={'sha256':'a'*64, 'setupSize':3})
                def extract(args, **kwargs):
                    folder = Path(args[args.index('-C')+1])/'ServerDeck'
                    folder.mkdir()
                    (folder/'version').write_text('2.0.0')
                def swap(left, right):
                    if fault == 'rollback' and (left/'version').read_text() == '2.0.0':
                        raise OSError()
                    third = Path(tmp)/'tmp'
                    left.rename(third)
                    right.rename(left)
                    third.rename(right)
                with patch.object(update, 'ROOT', root), patch.object(update, 'APP', app), \
                        patch.object(update, 'HERE', app), patch.object(update, 'MAC', False), \
                        patch.object(update, 'read_state', return_value=state), \
                        patch.object(update, 'fetch', return_value=meta_bytes('2.0.0')), \
                        patch.object(update, 'revalidate_prepared'), patch.object(update, 'digest_ok', return_value=True), \
                        patch.object(update.os, 'getuid', return_value=app.stat().st_uid, create=True), \
                        patch.object(update.signal, 'alarm', create=True), patch.object(update, 'atomic',
                            side_effect=lambda path, data: path.write_bytes(data)), \
                        patch.object(update.subprocess, 'run', side_effect=extract), \
                        patch.object(update, 'exchange', side_effect=swap), \
                        patch.object(update, 'STATE',root/'updates.json'), \
                        patch.object(update, 'save', side_effect=(lambda row:(root/'updates.json').write_text(json.dumps(row)))
                                      if fault in ('none','cleanup') else OSError()):
                    if fault=='cleanup':
                        with patch.object(Path, 'unlink', side_effect=OSError()):
                            update.install(state,'a',1)
                        self.assertEqual(state['currentVersion'],'2.0.0')
                        self.assertEqual(state['lastOutcome']['state'],'installed')
                        self.assertNotIn('preparedId',state)
                        self.assertEqual(update.stored_state(),state)
                        update.recover_exchange()
                        self.assertFalse((root/'pending-exchange.json').exists())
                        self.assertEqual(update.stored_state()['currentVersion'],'2.0.0')
                    elif fault=='none':
                        update.install(state, 'a', 1)
                    else:
                        with self.assertRaises(OSError):
                            update.install(state, 'a', 1)
                    self.assertEqual((app/'version').read_text(), '1.0.0' if fault=='save' else '2.0.0')
                    if fault=='rollback':
                        backup = Path(json.loads((root/'restore.json').read_bytes())['backup'])
                        self.assertEqual((backup/'version').read_text(), '1.0.0')

    def test_move_invalidates_only_automatic_preparation(self):
        for authority in ('manual', 'automatic'):
            state = dict(activePath='/old', policyGeneration=5, currentVersion='1.0.0',
                         preparedId='a', preparedGeneration=5, preparedPath='/old',
                         preparedVersion='2.0.0', preparedAuthority=authority, mode='automatic')
            self.assertEqual(update.startup_allowed(state), authority == 'manual')
            with patch.object(update, 'save'), patch.object(update, 'schedule'):
                update.bind_installation(state)
            self.assertEqual(state.get('preparedId') == 'a', authority == 'manual')
            self.assertEqual(update.startup_allowed(state), authority == 'manual')

    def test_recover_interrupted_exchange_from_synthetic_directories(self):
        for exchanged in (False, True):
            with tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp)/'root'
                root.mkdir()
                app = Path(tmp)/'ServerDeck'
                backup = Path(tmp)/'.serverdeck-restore-test'/'ServerDeck'
                app.mkdir()
                backup.mkdir(parents=True)
                (app/'version').write_text('2.0.0' if exchanged else '1.0.0')
                (backup/'version').write_text('1.0.0' if exchanged else '2.0.0')
                journal = root/'pending-exchange.json'
                journal.write_text(json.dumps(dict(activePath=str(app), backup=str(backup),
                    preparedId=ID, generation=5, previousVersion='1.0.0', targetVersion='2.0.0', utc=1)))
                state = root/'updates.json'
                state.write_text(json.dumps(persisted(app,'1.0.0','2.0.0',5)))
                with patch.object(update, 'APP', app), patch.object(update, 'HERE', app), \
                        patch.object(update, 'STATE', state), patch.object(update, 'ROOT', root), \
                        patch.object(update, 'atomic', side_effect=lambda path, data: path.write_bytes(data)):
                    before = (state.read_bytes(), journal.read_bytes())
                    with patch.object(update, 'APP', Path(tmp)/'stale'):
                        for action in ('tick', 'restart'):
                            self.assertFalse(update.recover_for(action))
                            self.assertEqual((state.read_bytes(), journal.read_bytes()), before)
                    self.assertTrue(update.recover_for('tick'))
                    update.recover_exchange()
                self.assertFalse(journal.exists())
                self.assertTrue(backup.exists())
                saved = json.loads(state.read_bytes())
                self.assertEqual(saved['lastOutcome']['state'], 'installed' if exchanged else 'failed')
                self.assertEqual(saved['currentVersion'], (app/'version').read_text())

    def test_strict_metadata_and_unconfirmed_denial(self):
        for exact in (False, True):
            raw = meta_bytes('1.0.0', exact)
            expected = '1.0.0' if exact else None
            self.assertEqual(update.metadata(raw, expected)['version'], '1.0.0')
            for invalid in (b'{}', raw.replace(b'false', b'"false"'),
                            raw.replace(b'42', b'true'), b'{"draft":false,'+raw[1:],
                            raw.replace(b'uploaded', b'incomplete')):
                with self.assertRaises(ValueError):
                    update.metadata(invalid, expected)
        state = dict(preparedAuthority='manual', preparedVersion='1.0.0', preparedId='a')
        with patch.object(update, 'fetch', return_value=raw.replace(b'false', b'"false"')), \
                patch.object(update, 'retire') as retire:
            with self.assertRaises(ValueError):
                update.revalidate_prepared(state)
            retire.assert_not_called()

    def test_newer_copy_keeps_still_applicable_manual_target(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(update, 'HERE', Path(tmp)), \
                patch.object(update, 'STATE', Path(tmp)/'state'), patch.object(update,'schedule'), \
                patch.object(update, 'atomic', side_effect=lambda path, data: path.write_bytes(data)):
            (update.HERE/'version').write_text('0.3.46')
            update.STATE.write_text(json.dumps(persisted('/old','0.3.45','0.3.47',1)))
            update.bind_installation(update.read_state())
            restored = update.read_state()
            self.assertTrue(update.startup_allowed(restored))
            self.assertEqual(restored['preparedId'], ID)
            self.assertEqual(restored['currentVersion'], '0.3.46')

    def test_failed_apply_does_not_repeat_on_open_but_permits_explicit_retry(self):
        state = dict(activePath=str(update.APP), policyGeneration=5, currentVersion='1.0.0',
                     preparedId='a', preparedGeneration=5, preparedPath=str(update.APP),
                     preparedVersion='2.0.0', preparedAuthority='automatic', mode='automatic',
                     state='ready')
        with patch.object(update, 'save') as save, patch.object(update, 'install', side_effect=OSError()) as attempt:
            with self.assertRaises(OSError):
                update.apply_once(state, 'a', 5)
            self.assertEqual(save.call_args.args[0]['startupAttempt'], 'a')
            update.record_failure(state, True, OSError())
            for _ in range(2):
                state = json.loads(json.dumps(state))
                self.assertFalse(update.startup_allowed(state))
            attempt.assert_called_once()
            attempt.side_effect = None
            update.apply_once(state, 'a', 5)
            self.assertEqual(attempt.call_count, 2)
            self.assertTrue(update.startup_allowed(dict(state, preparedId='b')))

    def test_late_schedule_cannot_override_manual_mode_or_deadlines(self):
        initial = dict(mode='manual', lastAttempt=5, lastObservedUtc=6, deferredUntil=30,
                       clockRecoveryUntil=40)
        with patch.object(update, 'fetch') as fetch, patch.object(update, 'save') as save:
            for origin in ('scheduled','clockRollback'):
                state = initial.copy()
                self.assertFalse(update.check(state, origin))
                self.assertEqual(state, initial)
            fetch.assert_not_called()
            save.assert_not_called()

    def test_inconsistent_ready_and_duplicate_mode_preserve_original(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(update, 'STATE', Path(tmp)/'state'):
            state = persisted('/old','1.0.0','1.1.0',1)
            raw = json.dumps(state).encode()
            for damaged in (b'{"mode":"manual",'+raw[1:],
                            json.dumps({k:v for k,v in state.items() if k!='preparedId'}).encode(),
                            json.dumps(dict(state,prepared={})).encode(),
                            json.dumps(dict(state,preparedAuthority='automatic',preparedGeneration=3)).encode()):
                update.STATE.write_bytes(damaged)
                with self.assertRaises(ValueError):
                    update.stored_state()
                self.assertEqual(update.STATE.read_bytes(),damaged)

    def test_bad_prepared_code_rejects_both_read_and_publication(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(update, 'STATE', Path(tmp)/'state'):
            state = persisted('/old','1.0.0','1.1.0',1)
            for code in (False,0,[],'','BAD'*64,'unexpected'):
                candidate = dict(state, preparedCode=code)
                update.STATE.write_bytes(json.dumps(state).encode())
                before = update.STATE.read_bytes()
                with self.assertRaises(ValueError):
                    update.save(candidate)
                self.assertEqual(update.STATE.read_bytes(), before)
                self.assertFalse(update.startup_allowed(candidate))
                raw = json.dumps(candidate).encode()
                update.STATE.write_bytes(raw)
                with self.assertRaises(ValueError):
                    update.stored_state()
                self.assertEqual(update.STATE.read_bytes(), raw)

    def test_publication_replaces_failed_attempt_before_final_save(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(update,'ROOT',Path(tmp)), \
                patch.object(update,'STATE',Path(tmp)/'state'), patch.object(update,'HERE',Path(tmp)), \
                patch.object(update,'APP','/app'), patch.object(update.signal,'alarm',create=True), \
                patch.object(update,'atomic',side_effect=lambda path,data:path.write_bytes(data)), \
                patch.object(update,'CATALOG',Path(tmp)/'catalog'):
            update.CATALOG.write_bytes(b'catalog')
            (update.HERE/'version').write_text('1.0.0')
            state = persisted('/app','1.0.0','1.1.0',1)
            state['startupAttempt'] = ID
            update.record_failure(state, True, OSError())
            update.save(state)
            state = update.read_state()
            offer = persisted('/app','1.0.0','1.2.0',1)['prepared']
            offer['sha256'] = hashlib.sha256(b'new').hexdigest()
            state.update(offer, state='available', offerId=str(update.uuid.uuid4()))
            with patch.object(update,'parse',return_value=offer), \
                    patch.object(update,'fetch',side_effect=lambda _, limit, sink:sink.write(b'new')):
                update.download(state,'manual', confirmed=True)
            update.save(state)
            next_state = update.read_state()
            self.assertNotIn('startupAttempt', next_state)
            self.assertNotEqual(next_state['preparedId'], ID)
            self.assertTrue(update.startup_allowed(next_state))

    def test_latest_without_setup_never_replaces_manual_target(self):
        for result in (update.Revoked(), ConnectionError(), meta_bytes('3.0.0', True)):
            state = persisted('/old','1.0.0','2.0.0',1)
            with patch.object(update, 'fetch', side_effect=[meta_bytes('3.0.0', missing=True),
                    meta_bytes('2.0.0', True), b'signed', result]), \
                    patch.object(update, 'parse', return_value=state['prepared']), \
                    patch.object(update,'save'), patch.object(update.signal,'alarm',create=True), \
                    patch.object(update, 'download') as download:
                if isinstance(result, update.Revoked):
                    self.assertFalse(update.check(state, 'scheduled'))
                    self.assertTrue(update.excluded(state,'3.0.0'))
                else:
                    with self.assertRaises(ConnectionError):
                        update.check(state, 'scheduled')
                    self.assertFalse(update.excluded(state,'3.0.0'))
                self.assertEqual(state['preparedId'], ID)
                download.assert_not_called()

    def test_exact_revocation_before_new_offer(self):
        state = dict(currentVersion='1.0.0',mode='automatic')
        with patch.object(update, 'fetch', side_effect=[meta_bytes('2.0.0'),update.Revoked()]), \
                patch.object(update,'save'),patch.object(update.signal,'alarm',create=True), \
                patch.object(update,'download') as download:
            self.assertFalse(update.check(state,'scheduled'))
            self.assertTrue(update.excluded(state,'2.0.0'))
            download.assert_not_called()

    def test_state_read_is_bounded_even_for_large_files(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(update,'STATE',Path(tmp)/'record'):
            with update.STATE.open('wb') as stream:
                stream.truncate(2*1024*1024)
            with self.assertRaises(ValueError):
                update.stored_state()
            self.assertEqual(update.STATE.stat().st_size,2*1024*1024)
            fake = Mock()
            fake.is_symlink.return_value=False
            fake.open.return_value = unittest.mock.MagicMock()
            read = fake.open.return_value.__enter__.return_value.read
            read.return_value = b'{}'
            update.bounded(fake)
            read.assert_called_once_with(1024*1024+1)

    def test_recovery_precedes_launch_failure(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(update,'ROOT',Path(tmp)):
            (update.ROOT/'restore.json').write_text(json.dumps(dict(activePath=str(update.APP), backup=tmp,
                targetVersion='2.0.0',utc=4)))
            (update.ROOT/'launch-error.json').write_text(json.dumps(dict(code='GUI_LAUNCH_FAILED',
                targetVersion='2.0.0',utc=5)))
            state = dict(currentVersion='2.0.0')
            update.project_recovery(state)
            self.assertEqual(state['lastOutcome']['code'],'RECOVERY_REQUIRED')

    def test_equal_or_older_version_requires_verified_catalog(self):
        for target in ('1.0.0','0.3.45'):
            for failure in (ConnectionError(), b'corrupt'):
                state = dict(mode='notify', currentVersion='1.0.0', lastSuccess=1)
                with patch.object(update, 'fetch', side_effect=[meta_bytes(target),failure]), \
                        patch.object(update, 'save'), patch.object(update.signal, 'alarm', create=True):
                    with self.assertRaises((ConnectionError,ValueError)):
                        update.check(state,'manual')
                self.assertNotEqual(state['state'],'current')
                self.assertEqual(state['lastSuccess'],1)
        with patch.object(update,'fetch',return_value=meta_bytes('0.3.44')), \
                patch.object(update,'save'), patch.object(update.signal,'alarm',create=True):
            with self.assertRaises(update.Incompatible):
                update.check(dict(mode='manual',currentVersion='0.3.45'),'manual')

    def test_exclusion_cannot_coexist_with_active_consent_or_offer(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(update, 'STATE',Path(tmp)/'state'), \
                patch.object(update,'HERE',Path(tmp)), patch.object(update,'APP','/old'):
            (update.HERE/'version').write_text('1.0.0')
            state = persisted('/old','1.0.0','1.1.0',1)
            state.update(excluded=['1.1.0'],preparedAuthority='automatic')
            for phase in ('ready','available','failed'):
                raw = json.dumps(dict(state,state=phase)).encode()
                update.STATE.write_bytes(raw)
                with self.assertRaises(ValueError):
                    update.bind_installation(update.read_state())
                self.assertEqual(update.STATE.read_bytes(),raw)
                self.assertFalse(update.startup_allowed(state))
            retired = {k:state[k] for k in ('preparedVersion','preparedAuthority','policyGeneration','preparedId','prepared')}
            retired.update(code='RELEASE_REVOKED')
            update.clear(state)
            update.validate_state(dict(state, retired=retired))
            for key in ('preparedId','policyGeneration','preparedAuthority'):
                invalid = {k:v for k,v in retired.items() if k!=key}
                with self.assertRaises(ValueError):
                    update.validate_state(dict(state, retired=invalid))

    def test_nested_policy_never_changes_mode_on_migration(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(update, 'HERE', Path(tmp)), \
                patch.object(update, 'STATE', Path(tmp)/'state'), patch.object(update, 'schedule') as schedule:
            (update.HERE/'version').write_text('1.0.1')
            state = persisted('/old','1.0.0','1.1.0',1)
            state.update(mode='manual', state='failed')
            state['prepared']['mode'] = 'automatic'
            raw = json.dumps(state).encode()
            update.STATE.write_bytes(raw)
            with self.assertRaises(ValueError):
                update.bind_installation(update.read_state())
            self.assertEqual(update.STATE.read_bytes(), raw)
            schedule.assert_not_called()

    def test_schedule_collision_move_and_removal(self):
        for mac in (False,True):
            with tempfile.TemporaryDirectory() as tmp, patch.object(update, 'ROOT',Path(tmp)), \
                    patch.object(Path,'home',return_value=Path(tmp)), patch.object(update,'MAC',mac), \
                    patch.object(update.os,'getuid',return_value=Path(tmp).stat().st_uid, create=True), \
                    patch.object(update,'atomic',side_effect=lambda path,data:path.write_bytes(data)), \
                    patch.object(update.subprocess,'run') as invoke:
                def fake(args, **kwargs):
                    if 'print' in args:
                        return Mock(returncode=113,stderr=b'Could not find service "ru.serverdeck.update"')
                    return Mock(returncode=0,stdout=b'LoadState=not-found\n')
                invoke.side_effect=fake
                target=next(iter(update.schedule_files('/old/update.py')))
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(b'other app')
                for enabled in (False,True):
                    with self.assertRaises(PermissionError):
                        update.schedule(enabled)
                invoke.assert_not_called()
                self.assertEqual(target.read_bytes(),b'other app')
                target.unlink()
                with patch.object(update,'HERE',Path('/old')):
                    update.schedule(True)
                with patch.object(update,'HERE',Path('/new')):
                    update.schedule(True)
                    self.assertEqual(target.read_bytes(),update.schedule_files(str(Path('/new/update.py')))[target])
                    update.schedule(False)
                    self.assertFalse(target.exists())

    def test_max_generation_still_allows_revocation(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(update,'ROOT',Path(tmp)), \
                patch.object(update,'STATE',Path(tmp)/'state'), patch.object(update,'APP','/old'), \
                patch.object(update,'atomic',side_effect=lambda path,data:path.write_bytes(data)), \
                patch.object(update,'schedule'):
            state = persisted('/old','1.0.0','1.1.0',2**63-1)
            state['preparedAuthority']='automatic'
            update.save(state)
            update.change_mode(state,'manual')
            result = update.stored_state()
            self.assertEqual(result['mode'],'manual')
            self.assertNotIn('preparedId',result)
            with self.assertRaises(ValueError):
                update.change_mode(result,'automatic')
            self.assertEqual(update.stored_state()['mode'],'manual')

    def test_tick_yields_to_gui_handoff_until_bound_or_expired(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(update,'ROOT',Path(tmp)), \
                patch.object(update,'atomic',side_effect=lambda path,data:path.write_bytes(data)), \
                patch.object(update,'boot_id',return_value='boot1') as boot, \
                patch.object(update.time,'monotonic',return_value=100) as clock:
            update.mark_launch()
            with patch.object(update.time,'time',return_value=0):
                self.assertTrue(update.launch_pending())
            boot.return_value='boot2'
            self.assertFalse(update.launch_pending())
            boot.return_value='boot1'
            self.assertTrue(update.launch_pending())
            clock.return_value=136
            self.assertFalse(update.launch_pending())
            update.mark_launch()
            self.assertTrue(update.launch_pending())
            (update.ROOT/'launch-intent.json').unlink()
            self.assertFalse(update.launch_pending())

    def test_partial_systemd_reload_allows_owned_repair_and_revocation(self):
        for retry in (True,False):
            with tempfile.TemporaryDirectory() as tmp, patch.object(update, 'ROOT',Path(tmp)), \
                    patch.object(Path,'home',return_value=Path(tmp)), patch.object(update,'MAC',False), \
                    patch.object(update.os,'getuid',return_value=Path(tmp).stat().st_uid, create=True), \
                    patch.object(update,'atomic',side_effect=lambda path,data:path.write_bytes(data)), \
                    patch.object(update.subprocess,'run') as invoke:
                def fake(args, **kwargs):
                    if 'show' in args:
                        file=Path(tmp)/'.config/systemd/user'/args[3]
                        result=f'LoadState=loaded\nFragmentPath={file}\nNeedDaemonReload=yes\n' if file.exists() else 'LoadState=not-found\n'
                        return Mock(returncode=0,stdout=result.encode())
                    if 'ExecStart' in args:
                        cmd=['/usr/bin/python3','-I',str(update.HERE/'update.py'),'tick']
                        return Mock(returncode=0,stdout=json.dumps(dict(data=[[cmd[0],cmd,False]])).encode())
                    return Mock(returncode=int('daemon-reload' in args and broken),stdout=b'')
                invoke.side_effect=fake
                broken=True
                with self.assertRaises(OSError):
                    update.schedule(True)
                broken=False
                update.schedule(retry)
                for path in update.schedule_files(str(update.HERE/'update.py')):
                    self.assertEqual(path.exists(),retry)

    def test_writer_conflict_still_marks_launch_before_owner_release(self):
        order = []
        locks = Mock(LOCK_EX=2, LOCK_NB=4)
        locks.flock.side_effect = [None, BlockingIOError()]
        with patch.object(update,'fcntl',locks),patch.object(update.os,'O_NOFOLLOW',0,create=True), \
                patch.object(Path, 'lstat',return_value=Mock(st_mode=0o40700,st_uid=0)), \
                patch.object(update.os,'getuid',return_value=0,create=True), \
                patch.object(update.os,'open',side_effect=[4,5]),patch.object(update.os,'close',side_effect=order.append), \
                patch.object(update.signal,'alarm',create=True),patch.object(update,'launch_failure'), \
                patch.object(update,'mark_launch',side_effect=lambda:order.append('mark')), \
                patch.object(update,'reopen',side_effect=lambda *args:order.append('open')):
            update.run(['restart','id','1','123','visible'])
        self.assertEqual(order,[5,'mark',4,'open'])

    def test_inconsistent_exact_identity_never_authorizes_swap(self):
        for authority in ('manual','automatic'):
            for mismatch in ('size','digest'):
                state = persisted('/old','1.0.0','1.1.0',1)
                state['preparedAuthority'] = authority
                original = state.copy()
                exact = json.loads(meta_bytes('1.1.0',True))
                exact['assets'][0][mismatch] = 43 if mismatch=='size' else 'sha256:'+'2'*64
                with patch.object(update, 'APP','/old'), patch.object(update.signal,'alarm',create=True), \
                        patch.object(update, 'fetch',side_effect=[meta_bytes('1.1.0'),json.dumps(exact).encode()]), \
                        patch.object(update,'exchange') as exchange:
                    with self.assertRaises(ValueError):
                        update.install(state, ID, 1)
                    exchange.assert_not_called()
                    self.assertEqual(state,original)

    def test_marker_failure_cannot_undo_install_or_lose_handoff(self):
        with patch.object(update,'mark_launch',side_effect=OSError()), \
                patch.object(update,'launch_failure',side_effect=OSError()) as failed, \
                patch.object(update,'save') as save:
            self.assertEqual(update.handoff_committed_startup(),10)
            failed.assert_called_once()
            save.assert_not_called()

    def test_restart_never_replaces_valid_preparation_with_older_latest(self):
        for target in ('0.3.46','0.3.48'):
            state = persisted('/old','0.3.45','0.3.47',1)
            state.update(preparedAuthority='automatic')
            offered = persisted('/old','0.3.45',target,1)['prepared']
            with patch.object(update, 'fetch', side_effect=[meta_bytes(target),meta_bytes('0.3.47',True),
                    b'old',meta_bytes(target,True),b'new']), \
                    patch.object(update, 'parse', side_effect=[state['prepared'],offered]), \
                    patch.object(update, 'save'),patch.object(update,'atomic'), \
                    patch.object(update.signal,'alarm',create=True),patch.object(update,'download') as download:
                update.check(state,'restart')
            if target == '0.3.46':
                download.assert_not_called()
                self.assertEqual(state['preparedId'],ID)
                self.assertEqual(state['preparedVersion'],'0.3.47')
                self.assertEqual(state['state'],'failed')
            else:
                download.assert_called_once()
        self.assertTrue(update.auto_download(dict(mode='automatic'),'scheduled','0.3.46'))

    def test_effective_action_must_match_known_commands(self):
        file=Path(__file__)
        helper='/old path/update.py'
        command=['/usr/bin/python3','-I',helper,'tick']
        for argv in (command,command+['extra'],command[:-1]+['other']):
            reply=Mock(returncode=0,stdout=json.dumps(dict(data=[[argv[0],argv,False]])).encode())
            printed=Mock(returncode=0,stdout=('\n'.join(['path = '+str(file),'program = /usr/bin/python3',
                'arguments = {',*argv,'}'])).encode())
            if argv==command:
                self.assertTrue(update.check_launch_agent(printed,file,[helper]))
                update.check_systemd_command(Mock(return_value=reply),[helper])
            else:
                with self.assertRaises(PermissionError):
                    update.check_launch_agent(printed,file,[helper])
                with self.assertRaises(PermissionError):
                    update.check_systemd_command(Mock(return_value=reply),[helper])
        with self.assertRaises(OSError):
            update.check_launch_agent(Mock(returncode=1,stderr=b'not permitted'),file,[helper])
