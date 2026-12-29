"""Real macOS codesign/xattr regressions, isolated from the installed app/Finder."""
import hashlib
import json
from pathlib import Path
import os
import plistlib
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
SOURCE = Path(sys.argv[1]).resolve()
CHECKS = {}


def command(*args, ok=True):
    result = subprocess.run([str(a) for a in args], capture_output=True, text=True)
    if ok and result.returncode:
        raise AssertionError(result.stdout + result.stderr)
    return result


def check(name, value):
    CHECKS[name] = bool(value)
    print(('PASS' if value else 'FAIL'), name, flush=True)


def helper(app, *args, ok=True):
    return command('/bin/bash', ROOT / 'install-app.sh', '--app', app, *args, ok=ok)


def digest(app):
    return {str(p.relative_to(app)): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in app.rglob('*') if p.is_file()}


def entitlements(ext):
    result = command('/usr/bin/codesign', '-d', '--entitlements', '-', '--xml', ext, ok=False)
    if result.returncode:
        result = command('/usr/bin/codesign', '-d', '--entitlements', ':-', ext)
    return plistlib.loads(result.stdout.encode())


def resign(app, ext=None, ent=None):
    if ext:
        args = ['/usr/bin/codesign', '--force', '--sign', '-', '--timestamp=none']
        if ent:
            args += ['--entitlements', ent]
        else:
            args += ['--preserve-metadata=identifier,entitlements,flags']
        command(*args, ext)
    command('/usr/bin/codesign', '--force', '--sign', '-', '--timestamp=none', app)


with tempfile.TemporaryDirectory(prefix='PeekKit distribution tests ') as tmp:
    base = Path(tmp).resolve()
    app = base / 'Copy with spaces' / 'PeekKit.app'

    def fresh():
        if app.exists():
            shutil.rmtree(app)
        app.parent.mkdir(exist_ok=True)
        command('/usr/bin/ditto', '--norsrc', SOURCE, app)
        return app

    command('/bin/bash', ROOT / 'Tools/verify-app.sh', SOURCE)
    check('validBuiltBundle', True)
    fresh()
    before = digest(app)
    check('checkOnlyDoesNotModifyCode', helper(app, '--check-only').returncode == 0 and before == digest(app))
    check('doesNotRequireDeveloperTools', command('/usr/bin/env', 'DEVELOPER_DIR=/nonexistent', '/bin/bash', ROOT / 'install-app.sh', '--app', app, '--check-only').returncode == 0)
    check('unknownOptionRejected', helper(app, '--unknown', ok=False).returncode != 0)
    check('missingBundleRejected', helper(base / 'Missing.app', '--check-only', ok=False).returncode != 0)
    command('/usr/bin/xattr', '-w', 'com.apple.quarantine', '0083;00000000;PeekKitTest;', app)
    command('/usr/bin/xattr', '-w', 'org.peekkit.test', 'preserve me', app)
    nested = app / 'Contents/PlugIns/PeekKitFolderPreview.appex'
    command('/usr/bin/xattr', '-w', 'com.apple.quarantine', '0083;00000000;PeekKitTest;', nested)
    check('checkOnlyDoesNotRemoveQuarantine', helper(app, '--check-only').returncode == 0 and
          command('/usr/bin/xattr', '-p', 'com.apple.quarantine', app).returncode == 0)
    check('requiresExplicitTrustEvenWithResign', helper(app, '--prepare-only', '--resign', ok=False).returncode != 0 and
          digest(app) == before and command('/usr/bin/xattr', '-p', 'com.apple.quarantine', app).returncode == 0)
    expected = {k: entitlements(app / f'Contents/PlugIns/PeekKit{k}Preview.appex') for k in ('Folder', 'Markdown')}
    helper(app, '--prepare-only', '--allow-quarantine-removal', '--resign')
    check('explicitQuarantineRemovalIsRecursive', all(command('/usr/bin/xattr', '-p', 'com.apple.quarantine', p, ok=False).returncode != 0 for p in (app, nested)))
    check('unrelatedExtendedAttributesPreserved', command('/usr/bin/xattr', '-p', 'org.peekkit.test', app).stdout.strip() == 'preserve me')
    check('resigningPreservesBothEntitlements', all(entitlements(app / f'Contents/PlugIns/PeekKit{k}Preview.appex') == expected[k] for k in expected))
    check('resignedBundleRemainsValid', command('/bin/bash', ROOT / 'Tools/verify-app.sh', app).returncode == 0)
    check('preparationIsIdempotent', helper(app, '--prepare-only', '--allow-quarantine-removal').returncode == 0)

    fresh()
    link = base / 'Linked' / 'PeekKit.app'
    link.parent.mkdir()
    link.symlink_to(app, target_is_directory=True)
    check('symlinkAppRejected', helper(link, '--check-only', ok=False).returncode != 0)
    (app / 'Contents/Resources/escape').symlink_to(base)
    check('symlinkInsideBundleRejected', helper(app, '--check-only', ok=False).returncode != 0)
    fresh()
    (app / 'Contents/Resources/Welcome.md').write_text('tampered test')
    command('/usr/bin/xattr', '-w', 'com.apple.quarantine', '0083;00000000;PeekKitTest;', app)
    check('tamperedBundleNotBlessed', helper(app, '--prepare-only', '--allow-quarantine-removal', '--resign', ok=False).returncode != 0 and
          command('/usr/bin/xattr', '-p', 'com.apple.quarantine', app).returncode == 0)
    fresh()
    ext = app / 'Contents/PlugIns/PeekKitFolderPreview.appex'
    info = ext / 'Contents/Info.plist'
    data = plistlib.loads(info.read_bytes())
    data['CFBundleVersion'] = '99999'
    info.write_bytes(plistlib.dumps(data))
    resign(app, ext)
    check('signedVersionMismatchRejected', helper(app, '--check-only', ok=False).returncode != 0)
    fresh()
    bad_ent = base / 'network.plist'
    bad_ent.write_bytes(plistlib.dumps({**expected['Folder'], 'com.apple.security.network.client': True}))
    resign(app, ext, bad_ent)
    check('networkEntitlementRejected', helper(app, '--check-only', ok=False).returncode != 0)
    fresh()
    shutil.rmtree(app / 'Contents/PlugIns/PeekKitMarkdownPreview.appex')
    resign(app)
    check('missingExtensionRejected', helper(app, '--check-only', ok=False).returncode != 0)
    fresh()
    command('/usr/bin/ditto', ext, app / 'Contents/PlugIns/Unexpected.appex')
    resign(app)
    check('extraExtensionRejected', helper(app, '--check-only', ok=False).returncode != 0)

    # install.sh: replaces only PeekKit, and never leaves the user without an app.
    place = base / 'Install here'
    place.mkdir()
    target = place / 'PeekKit.app'

    def install(*args, script=ROOT / 'install.sh'):
        return command('/bin/bash', script, *args, '--from', SOURCE, '--no-register', ok=False)

    def clean():
        return not list(place.glob('.PeekKit-install.*'))

    check('installFresh', install(target).returncode == 0 and digest(target) == digest(SOURCE) and clean())
    (target / 'Contents/old-marker').write_text('old')
    check('installReplacesPreviousPeekKit', install(target).returncode == 0 and digest(target) == digest(SOURCE) and clean())

    precious = base / 'precious'
    precious.mkdir()
    (precious / 'keep.txt').write_text('keep')
    check('installRefusesOtherFolders', all(install(p).returncode != 0 for p in (precious, base, '/', '')) and (precious / 'keep.txt').exists())
    other = base / 'Other' / 'PeekKit.app'
    (other / 'Contents').mkdir(parents=True)
    (other / 'keep.txt').write_text('keep')
    refused = install(other).returncode != 0
    (other / 'Contents/Info.plist').write_bytes(plistlib.dumps({'CFBundleIdentifier': 'com.example.other'}))
    check('installRefusesOtherApps', refused and install(other).returncode != 0 and (other / 'keep.txt').exists())
    linked = base / 'Install link' / 'PeekKit.app'
    linked.parent.mkdir()
    linked.symlink_to(target, target_is_directory=True)
    check('installRefusesSymlink', install(linked).returncode != 0 and linked.is_symlink() and target.exists())
    check('installRejectsBadArguments', all(install(*a).returncode != 0 for a in ((target, target), ('--unknown',), (base / 'missing' / 'PeekKit.app',))))

    before = digest(target)
    broken = base / 'Broken' / 'PeekKit.app'
    command('/usr/bin/ditto', SOURCE, broken)
    (broken / 'Contents/Resources/Welcome.md').write_text('tampered')
    result = command('/bin/bash', ROOT / 'install.sh', target, '--from', broken, '--no-register', ok=False)
    check('installKeepsOldAppWhenNewIsInvalid', result.returncode != 0 and digest(target) == before and clean())

    # Force the second rename to fail, after the old app has been moved aside.
    fake = base / 'Failing copy'
    (fake / 'Tools').mkdir(parents=True)
    shutil.copy(ROOT / 'Tools/verify-app.sh', fake / 'Tools')
    text = (ROOT / 'install.sh').read_text()
    swap = '/bin/mv "$STAGE/PeekKit.app" "$TARGET"'
    assert text.count(swap) == 1
    (fake / 'install.sh').write_text(text.replace(swap, '[[ ! -e "$TARGET" ]] && echo moved-aside; false'))
    (target / 'Contents/old-marker').write_text('old')
    result = install(target, script=fake / 'install.sh')
    check('installRestoresOldAppWhenSwapFails', result.returncode != 0 and 'moved-aside' in result.stdout and (target / 'Contents/old-marker').exists() and clean())
    (target / 'Contents/old-marker').unlink()

    # Stand-ins for a running installed copy and an unrelated process of the same name.
    # Compiled here because macOS 15 kills re-signed copies of Apple's arm64e tools.
    sleeper = base / 'sleeper'
    (base / 'sleeper.c').write_text('#include <unistd.h>\nint main(void) { sleep(60); return 0; }\n')
    command('/usr/bin/xcrun', 'clang', '-arch', 'arm64', base / 'sleeper.c', '-o', sleeper)

    def running(folder):
        folder.mkdir(parents=True, exist_ok=True)
        program = folder / 'PeekKit'
        shutil.copy(sleeper, program)
        return subprocess.Popen([str(program)])

    inside, outside = running(target / 'Contents/Helpers'), running(base / 'Unrelated')
    time.sleep(0.5)
    alive = (inside.poll(), outside.poll())
    done = install(target)
    time.sleep(0.5)
    ended = (inside.poll(), outside.poll())
    stopped = alive == (None, None) and done.returncode == 0 and ended[0] is not None and ended[1] is None
    if not stopped:
        print('before:', alive, 'after:', ended, 'install:', done.returncode, done.stderr)
    check('installStopsOnlyTheReplacedCopy', stopped)
    for process in (inside, outside):
        process.kill()
        process.wait()

    if os.geteuid() != 0:
        place.chmod(0o555)
        blocked = install(target)
        place.chmod(0o755)
        check('installExplainsUnwritableFolder', blocked.returncode != 0 and 'cannot write' in blocked.stderr and target.exists())

report = ROOT / '.build/test-results/Distribution-Validation.json'
report.parent.mkdir(parents=True, exist_ok=True)
report.write_text(json.dumps({'passed': all(CHECKS.values()), 'checks': CHECKS}, indent=2) + '\n')
assert all(CHECKS.values()), CHECKS
print(f'{len(CHECKS)}/{len(CHECKS)} distribution checks passed')
