"""Name sources, the name gate and the build of the public settings alias map."""

from pathlib import Path
import re

BATTLETAG = re.compile(r'\w#\d{4,6}\b')


def _folders(path):
    try:
        return [p.name for p in path.iterdir() if p.is_dir() and p.name != 'SavedVariables']
    except OSError:
        return []


def private_names(game_root, env_values):
    game_root = Path(game_root)
    installs = {game_root} | set(game_root.parent.glob('_*_'))
    names = set()
    for install in installs:
        for account in _folders(install / 'WTF/Account'):
            names.add(account)
            for realm in _folders(install / 'WTF/Account' / account):
                names.add(realm)
                for character in _folders(install / 'WTF/Account' / account / realm):
                    names.add(character)
    for entry in env_values.get('WTF_PUBLIC_DENY', '').split(','):
        names.add(entry.strip())
    return frozenset(name for name in names if len(name) >= 2)


def contains_private(text, names):
    if BATTLETAG.search(text):
        return True
    for name in names:
        if name.isdecimal():
            if text == name:
                return True
        elif re.search(r'(?<![^\W_])' + re.escape(name) + r'(?![^\W_])', text, re.IGNORECASE):
            return True
    return False
