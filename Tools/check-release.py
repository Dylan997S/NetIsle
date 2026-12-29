"""Review the Git index for accidental exports and machine-specific settings. No network access."""
from pathlib import Path, PurePosixPath
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
DIRECTORIES = {'App', 'Tests', 'UITests', 'NetIsle.xcodeproj', 'Web', 'Tools', 'docs'}
TOP = {'.gitignore', '.swift-format', 'project.yml', 'README.md', 'SECURITY.md',
       'CONTRIBUTING.md', 'LICENSE'}
TYPES = {'.swift', '.strings', '.html', '.svg', '.js', '.cjs', '.css', '.py', '.command',
         '.md', '.plist', '.pbxproj', '.xcworkspacedata', '.xcprivacy', '.xcscheme'}
MEDIA = {'.png', '.jpg', '.gif', '.wav'}
EXCLUDE = {'xcuserdata', 'build', 'deriveddata', 'delivery', 'private', 'evidence',
           'research', 'node_modules', '__pycache__', '.git'}
RULES = {
    'absolute home path': re.compile(r'/(?:Users|home)/[^/\s]+/|[A-Za-z]:\\Users\\', re.I),
    'nonempty signing team': re.compile(r'^\s*(?:DEVELOPMENT_TEAM|DevelopmentTeam)\s*[:=]\s*(?!\s*""\s*;?\s*$)\S', re.M),
    'key material': re.compile(r'-----BEGIN [A-Z ]*PRIVATE KEY-----'),
    'personal signing identity': re.compile(r'Apple (?:Developer|Development|Distribution):\s+\S'),
    'private local URL': re.compile(r'file:/{3}(?!app\x22)[A-Za-z]'),
    'provisioning profile': re.compile(r'^\s*PROVISIONING_PROFILE(?:_SPECIFIER)?\s*[:=]\s*"?[A-Za-z0-9]', re.M),
}


def git(*args):
    return subprocess.check_output(['git', *args], cwd=ROOT)


def review(filename, mode, data):
    p = PurePosixPath(filename)
    if mode not in ('100644', '100755') or any(part.lower() in EXCLUDE for part in p.parts[:-1]):
        return 'private directory, symlink or submodule'
    if len(p.parts) == 1:
        if filename not in TOP:
            return 'unexpected top-level item'
    elif p.parts[0] not in DIRECTORIES:
        return 'unexpected directory'
    elif p.suffix in MEDIA:
        if not filename.startswith(('App/Assets.xcassets/', 'App/Effects/', 'Web/assets/', 'docs/media/')):
            return 'unexpected media location'
        if p.suffix == '.wav' and p.name not in {'switch.wav', 'confirm.wav'}:
            return 'unexpected audio'
        if len(data) > 8 * 1024 * 1024:
            return 'review large media separately'
        return None
    elif p.suffix == '.json':
        if not filename.startswith('App/Assets.xcassets/') or p.name != 'Contents.json':
            return 'possible library export'
    elif p.suffix not in TYPES and filename != 'Tools/build':
        return 'file type outside the public source set'
    try:
        text = data.decode('utf-8')
    except UnicodeDecodeError:
        return 'unexpected binary file'
    for label, rule in RULES.items():
        if rule.search(text):
            return label
    return None


def main():
    entries = git('ls-files', '-s', '-z').split(b'\0')
    count, errors = 0, []
    for entry in entries:
        if not entry:
            continue
        lead, name = entry.decode().split('\t', 1)
        mode, oid, stage = lead.split()
        count += 1
        issue = ('unresolved entry' if stage != '0' or mode == '160000'
                 else review(name, mode, git('cat-file', 'blob', oid)))
        if issue:
            errors.append((name, issue))
    if errors or not count:
        for name, issue in errors:
            print(f'{name} — {issue}', file=sys.stderr)
        sys.exit('Release check failed. Review the index before sharing.')
    print(f'{count} tracked files passed the file and signing checks. Review media and fixtures manually.')


if __name__ == '__main__':
    main()
