"""Check release metadata and, optionally, a signed universal Android APK."""
import argparse
import gzip
import hashlib
import re
import subprocess
from pathlib import Path
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
CLASSROOM_ID = "io.github.rithvick18.ph_analyzer"
# Verified against both APKs distributed with v1.0.0-build4.
CERTIFICATE = "29c2ea2df85527a2ab5606b7634119d5e9d219858805e0d2c26ea8792b9469ad"
MODEL_HASH = "e24338a717c1b7ad8d159666677ef400babb7f33b8ad60c4d96db4ecf694cd25"


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag")
    parser.add_argument("--apk", type=Path)
    parser.add_argument("--edition", choices=["classroom", "research"])
    parser.add_argument("--build-tools", type=Path)
    args = parser.parse_args()
    pubspec = (ROOT / "pubspec.yaml").read_text()
    name, build = re.search(r"^version: (\d+\.\d+\.\d+)\+(\d+)$", pubspec, re.M).groups()
    version = f"{name}+{build}"
    tag = f"v{name}-build{build}"
    require(args.tag in (None, tag), f"Expected release tag {tag}")
    require(f'version: "{version}"' in (ROOT / "CITATION.cff").read_text().splitlines(),
            "CITATION.cff version differs from pubspec")
    require(f"const appVersion = '{version}';" in (ROOT / "lib/app_version.dart").read_text().splitlines(),
            "About version differs from pubspec")
    assets = re.findall(r"^    - (assets/[^\n]+)$", pubspec, re.M)
    require(assets and all((ROOT / p).is_file() for p in assets), "Missing runtime asset")
    require(hashlib.sha256((ROOT / "assets/models/magic_touch.tflite").read_bytes()).hexdigest()
            == MODEL_HASH, "Model differs from the licensed release input")
    if not args.apk:
        require(not args.edition and not args.build_tools, "Supply --apk to inspect a binary")
        print(tag)
        return
    require(args.edition and args.build_tools, "Supply --edition and --build-tools with --apk")
    require(args.apk.name == f"Labzo-{tag}-{args.edition}.apk", "Unexpected APK filename")
    certs = subprocess.check_output(
        [args.build_tools / "apksigner", "verify", "--print-certs", args.apk], text=True)
    signers = re.findall(r"^Signer #\d+ certificate SHA-256 digest: (\w+)$", certs, re.M)
    require(signers == [CERTIFICATE], "Unexpected signing identity")
    manifest = subprocess.check_output([args.build_tools / "aapt", "dump", "badging", args.apk], text=True)
    tree = subprocess.check_output(
        [args.build_tools / "aapt", "dump", "xmltree", args.apk, "AndroidManifest.xml"], text=True)
    require(re.search(r"android:allowBackup\(0x[0-9a-f]+\)=\(type 0x12\)0x0\s*$", tree, re.M),
            "Android backups must be disabled")
    research = args.edition == "research"
    label = "Labzo Research" if research else "Labzo"
    require(f"application-label:'{label}'" in manifest.splitlines(), "Wrong launcher name")
    app_id = CLASSROOM_ID + (".research" if research else "")
    require(f"package: name='{app_id}' versionCode='{build}' versionName='{name}'" in manifest,
            "Wrong application ID or version")
    require("sdkVersion:'24'" in manifest and "application-debuggable" not in manifest,
            "Unexpected minimum Android version or debuggable APK")
    permissions = set(re.findall(r"^uses-permission[^:]*: name='([^']+)'", manifest, re.M))
    require(("android.permission.INTERNET" in permissions) == research, "Wrong internet permission")
    forbidden = {f"android.permission.{name}" for name in (
        "RECORD_AUDIO", "READ_PHONE_STATE", "READ_EXTERNAL_STORAGE", "WRITE_EXTERNAL_STORAGE"
    )}
    require("android.permission.CAMERA" in permissions, "Missing camera permission")
    require(not permissions & forbidden, f"Unexpected permissions: {permissions & forbidden}")
    with ZipFile(args.apk) as apk:
        require(not any(Path(n).name.startswith(".env") or n.endswith((".jks", ".keystore"))
                        or Path(n).name == "key.properties" for n in apk.namelist()), "Private file in APK")
        for asset in assets:
            require(apk.read(f"assets/flutter_assets/{asset}") == (ROOT / asset).read_bytes(),
                    f"Packaged asset differs from source: {asset}")
        notices = gzip.decompress(apk.read("assets/flutter_assets/NOTICES.Z")).decode()
        for component in ("Labzo", "MediaPipe MagicTouch", "Apache License", "flutter"):
            require(component in notices, f"Missing bundled notice for {component}")
    print(f"Verified {args.apk.name}, signer {CERTIFICATE}, permissions {sorted(permissions)}")


if __name__ == "__main__":
    main()
