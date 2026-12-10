import contextlib
import hashlib
import importlib.util
import io
import json
from pathlib import Path
import plistlib
import struct
import tempfile
import unittest
import zipfile

SCRIPT = Path(__file__).resolve().parents[1] / 'package_unsigned_ipa.py'
spec = importlib.util.spec_from_file_location('ipa', SCRIPT)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class IpaTests(unittest.TestCase):
    def fixture(self, root, platform=2):
        app = root / 'Runner.app'
        app.mkdir()
        (app / 'Info.plist').write_bytes(plistlib.dumps({
            'CFBundleIdentifier': 'it.italic.italicapp',
            'CFBundleShortVersionString': '0.8.10', 'CFBundleVersion': '23',
            'CFBundleSupportedPlatforms': ['iPhoneOS'], 'CFBundleExecutable': 'Runner'}))
        header = struct.pack('<8I', 0xfeedfacf, 0x100000c, 0, 2, 1, 24, 0, 0)
        (app / 'Runner').write_bytes(header + struct.pack('<6I', 0x32, 24, platform, 0, 0, 0))
        assets = app / 'Frameworks/App.framework/flutter_assets'
        (assets / 'assets/italic').mkdir(parents=True)
        with zipfile.ZipFile(assets / 'assets/italic/italic-data.zip', 'w') as data:
            data.writestr('taxa.json', '{}')
        return app

    def package(self, app, root):
        with contextlib.redirect_stdout(io.StringIO()):
            return module.package(app, root / 'out.ipa', '0.8.10', '23')

    def test_real_device_payload_and_italic_data_are_packaged_with_provenance(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            app = self.fixture(root)
            data = app / 'Frameworks/App.framework/flutter_assets/assets/italic/italic-data.zip'
            report = self.package(app, root)
            self.assertFalse(report['signedForInstallation'])
            self.assertEqual(report['italicDataSha256'], hashlib.sha256(data.read_bytes()).hexdigest())
            with zipfile.ZipFile(root / 'out.ipa') as archive:
                self.assertIn('Payload/Runner.app/Runner', archive.namelist())

    def test_simulator_binary_cannot_be_presented_as_an_iphone_ipa(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            with self.assertRaises(ValueError):
                self.package(self.fixture(root, platform=7), root)
            self.assertFalse((root / 'out.ipa').exists())

    def test_wrong_release_or_damaged_data_prevents_packaging(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            app = self.fixture(root)
            with self.assertRaises(ValueError):
                module.package(app, root / 'out.ipa', '0.8.9', '23')
            (app / 'Frameworks/App.framework/flutter_assets/assets/italic/italic-data.zip').write_bytes(b'not a zip')
            with self.assertRaises(ValueError):
                self.package(app, root)
            self.assertFalse((root / 'out.ipa').exists())

    def test_bundled_data_must_match_the_release_source(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            app = self.fixture(root)
            target = app / 'Frameworks/App.framework/flutter_assets/assets/italic/italic-data.zip'
            source = root / 'italic-data.zip'
            source.write_bytes(target.read_bytes())
            with contextlib.redirect_stdout(io.StringIO()):
                report = module.package(app, root / 'out.ipa', '0.8.10', '23', source)
            self.assertEqual(report['italicDataBytes'], source.stat().st_size)
            with zipfile.ZipFile(target, 'w') as data:
                data.writestr('taxa.json', '{"other": 1}')
            with self.assertRaises(ValueError):
                module.package(app, root / 'bad.ipa', '0.8.10', '23', source)
            self.assertFalse((root / 'bad.ipa').exists())

if __name__ == '__main__':
    unittest.main()
