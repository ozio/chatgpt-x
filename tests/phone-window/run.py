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

    def test_container(self):
        guid = '12345678-1234-1234-1234-123456789abc'
        old = '/var/mobile/Applications/'+guid
        self.assertEqual(phone.data_container(dict(Path=old+'/ChatGPTX.app')),old)
        bundle = '/private/var/mobile/Containers/Bundle/Application/'+guid+'/ChatGPTX.app'
        data = '/var/mobile/Containers/Data/Application/'+guid
        self.assertEqual(phone.data_container(dict(Path=bundle,Container=data)),data)
        for invalid in [None,old,data+'/..',bundle]:
            with self.assertRaises(RuntimeError):
                phone.data_container(dict(Path=bundle,Container=invalid))


if not unittest.main(exit=False).result.wasSuccessful():
    sys.exit(1)
print("PHONE_WINDOW_OK")
