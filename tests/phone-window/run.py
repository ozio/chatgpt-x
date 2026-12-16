"""Offline checks for development window observations. No USB or device files."""
import json
from pathlib import Path
import struct
import sys
import time
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'scripts'))
import phone

out = Path(sys.argv.pop()).resolve()
out.mkdir(parents=True, exist_ok=True)


class WindowTests(unittest.TestCase):
    def setUp(self):
        self.root = patch.object(phone, 'R', out)
        self.root.start()
        self.addCleanup(self.root.stop)
        self.device = object.__new__(phone.Phone)
        self.device.udid = 'fixture'
        self.device.output = out
        self.device.receipt = {}
        self.device.save = Mock()
        self.device.capture_window = Mock(return_value='unsupported')
        self.source = out / 'window.png'
        self.source.write_bytes(b'\x89PNG\r\n\x1a\n\0\0\0\rIHDR' + struct.pack('>II',640,960))
        self.shot = dict(at=time.time(), used=False, sha256=phone.sha(self.source), nonce='a'*32)
        self.path = out / 'observation.json'
        self.store()

    def store(self, device='fixture'):
        phone.private_json(self.path, dict(udid=device, windowObservation=self.shot))

    def test_reject_without_dispatch(self):
        for x,y in [(-1,0),(640,0),(0,960),(None,0)]:
            with self.assertRaises(RuntimeError):
                self.device.window_action(self.path,'tap',x,y)
        self.store('wrong')
        with self.assertRaises(RuntimeError):
            self.device.window_action(self.path,'tap',1,1)
        for changes in [dict(at=0),dict(used=True),dict(sha256='bad'),dict(nonce='bad')]:
            original = self.shot.copy()
            self.shot.update(changes)
            self.store()
            with self.assertRaises(RuntimeError):
                self.device.window_action(self.path,'tap',1,1)
            self.shot = original
        self.device.capture_window.assert_not_called()

    def test_consumed_even_on_refusal(self):
        for _ in range(2):
            with self.assertRaises(RuntimeError):
                self.device.window_action(self.path,'tap',100,200)
        self.device.capture_window.assert_called_once_with('a'*32+' tap 100 200')
        self.assertTrue(json.loads(self.path.read_text())['windowObservation']['used'])

    def test_unknown_outcome_blocks_replay(self):
        pending = out / '.private/phone-active-input.json'
        self.addCleanup(pending.unlink, missing_ok=True)
        self.device.capture_window.side_effect = TimeoutError()
        with self.assertRaises(TimeoutError):
            self.device.window_action(self.path,'sample',1,2)
        self.assertTrue(pending.exists())
        self.store()
        with self.assertRaises(RuntimeError):
            self.device.window_action(self.path,'sample',1,2)
        self.device.capture_window.assert_called_once()

    def test_scroll_result_is_a_new_observation(self):
        image = self.source
        self.device.capture_window.side_effect = ['ok',image]
        with patch.object(phone.time, 'sleep'):
            result = self.device.window_action(self.path,'scroll',31,450,30,110)
        self.assertEqual(result,dict(action='scroll',window=str(image)))
        self.assertEqual(self.device.capture_window.call_count,2)
        self.assertEqual(self.device.capture_window.call_args_list[0].args, ('a'*32+' scroll 31 450 30 110',))

    def test_profile_after_restore(self):
        directory = out / 'devices'
        directory.mkdir(exist_ok=True)
        old = dict(ProductType='iPhone4,1',ProductVersion='8.4.1',BuildVersion='12H321')
        new = dict(ProductType='iPhone4,1',ProductVersion='9.3.6',BuildVersion='13G37')
        for name, identity in [('old',old), ('new',new)]:
            self.assertTrue(phone.phone_setup.supported(identity))
            phone.private_json(directory / (name+'.json'), dict(udid='fixture',identity=identity))
        self.assertFalse(phone.phone_setup.supported(dict(new, BuildVersion='12H321')))
        self.assertFalse(phone.phone_setup.supported(dict(new, ProductType='iPhone5,2')))
        args = Mock(profile=None, device=None)
        with patch.object(phone.phone_setup, 'DEVICES',directory), patch.object(
            phone.subprocess, 'check_output', return_value='fixture'), patch.object(
            phone.phone_setup, 'connected_devices', return_value=[('fixture',new)]) as connected:
            self.assertEqual(phone.resolve_profile(args), directory/'new.json')
            connected.return_value = [('fixture', dict(new,BuildVersion='other'))]
            with self.assertRaises(RuntimeError):
                phone.resolve_profile(args)

    def test_planned_stop(self):
        def record(active,phase):
            header=bytearray(b'CGX\x02')+bytes([active,phase,0,0,15])
            check=0x53
            for value in header:check^=value
            return bytes(header)+bytes([check])+b'{"version":"1.1.13 (434)"}'
        good=record(1,5)
        self.assertTrue(phone.planned_stop_marker(good,'434'))
        self.assertFalse(phone.planned_stop_marker(good,'435'))
        for other in (b'',good[:-1],good+bytes([0,6,5,0,167]),record(1,4),record(0,5),record(1,10)):
            self.assertFalse(phone.planned_stop_marker(other,'434'))
        self.device.helper=Mock(side_effect=[dict(matches=[]),dict(matches=[])])
        self.device.remote=Mock()
        self.device.stop_for_update(dict(Path='/fixture/ChatGPTX.app'))
        self.device.remote.assert_not_called()
        app=dict(Path='/var/mobile/Applications/12345678-1234-1234-1234-123456789abc/ChatGPTX.app',
                 CFBundleVersion='434')
        self.device.stage='/stage'
        self.device.profile={'host':'fixture'}
        self.device.copy=Mock(side_effect=lambda source,dest:dest.write_bytes(good))
        self.device.helper=Mock(side_effect=[dict(matches=[{}]),dict(matches=[]),dict(matches=[]),
                                           dict(sha256=phone.hashlib.sha256(good).hexdigest())])
        self.device.remote=Mock(return_value='present')
        self.device.stop_for_update(app)
        self.assertTrue(self.device.receipt['plannedStopMarkerArchived'])
        self.assertEqual(self.device.remote.call_args.args[0][0],'mv')

    def test_container(self):
        guid = '12345678-1234-1234-1234-123456789abc'
        old = '/var/mobile/Applications/'+guid
        self.assertEqual(phone.data_container(dict(Path=old+'/ChatGPTX.app')),old)
        bundle = '/private/var/mobile/Containers/Bundle/Application/'+guid+'/ChatGPTX.app'
        data = '/var/mobile/Containers/Data/Application/'+guid
        self.assertEqual(phone.data_container(dict(Path=bundle,Container=data)),data)
        ios9 = bundle.replace('/mobile/Containers/', '/containers/')
        self.assertEqual(phone.data_container(dict(Path=ios9,Container=data)),data)
        with self.assertRaises(RuntimeError):
            phone.data_container(dict(Path=ios9,Container=data.replace('/mobile/Containers/', '/containers/')))
        for invalid in [None,old,data+'/..',bundle]:
            with self.assertRaises(RuntimeError):
                phone.data_container(dict(Path=bundle,Container=invalid))


if not unittest.main(exit=False).result.wasSuccessful():
    sys.exit(1)
print("PHONE_WINDOW_OK")
