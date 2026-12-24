"""Guard against accidentally bundling client credentials or restoring network access."""
import sys
import zipfile
from pathlib import Path
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parents[1]
manifest = ET.parse(root / 'android/app/src/main/AndroidManifest.xml')
assert manifest.find('application').get('{http://schemas.android.com/apk/res/android}allowBackup') == 'false', 'Disable Android backup for local records'
permissions = [p.get('{http://schemas.android.com/apk/res/android}name') for p in manifest.findall('uses-permission') if p.get('{http://schemas.android.com/tools}node') != 'remove']
assert 'android.permission.INTERNET' not in permissions, 'Classroom build must be offline'
offline = ET.parse(root / 'android/app/src/offline/AndroidManifest.xml')
assert any(
    p.get('{http://schemas.android.com/apk/res/android}name') == 'android.permission.INTERNET'
    and p.get('{http://schemas.android.com/tools}node') == 'remove'
    for p in offline.findall('uses-permission')
), 'Classroom manifest must remove network permissions from dependencies'
assert 'android.permission.RECORD_AUDIO' not in permissions, 'Still capture does not need microphone permission'
assert '- .env' not in (root / 'pubspec.yaml').read_text(), '.env must not be bundled'
for source in (root / 'lib').rglob('*.dart'):
    text = source.read_text()
    assert 'GEMINI_API_KEY' not in text and 'google_generative_ai' not in text, f'Cloud credentials restored in {source}'
if len(sys.argv) > 1:
    merged = root / 'build/app/intermediates/merged_manifest/release/processReleaseMainManifest/AndroidManifest.xml'
    assert merged.exists(), 'Build the release before checking its merged permissions'
    names = [p.get('{http://schemas.android.com/apk/res/android}name') for p in ET.parse(merged).findall('uses-permission')]
    assert 'android.permission.INTERNET' not in names, 'Dependency restored internet permission'
    for permission in ('RECORD_AUDIO', 'READ_PHONE_STATE', 'READ_EXTERNAL_STORAGE', 'WRITE_EXTERNAL_STORAGE'):
        assert f'android.permission.{permission}' not in names, f'Dependency restored {permission}'
    with zipfile.ZipFile(sys.argv[1]) as bundle:
        assert not any(Path(n).name == '.env' for n in bundle.namelist()), 'Secret asset in release bundle'
print('Offline asset checks passed')
