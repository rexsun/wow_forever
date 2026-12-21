import importlib.util
import json
from pathlib import Path
import tempfile
import unittest


SPEC = importlib.util.spec_from_file_location("public_map", Path(__file__).with_name("public_map.py"))
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class NameGateTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)

    def tearDown(self):
        self.temp.cleanup()

    def test_private_names_from_every_install_and_deny_list(self):
        game = self.root / 'game'
        (game / 'WTF/Account/ACC1/70/Hero').mkdir(parents=True)
        (game / 'WTF/Account/ACC1/SavedVariables').mkdir()
        (game / 'WTF/Account/ACC1/70/Hero/SavedVariables').mkdir()
        (game / 'WTF/Account/SavedVariables').mkdir()
        (self.root / '_classic_beta_/WTF/Account/ACC2/91/Alt').mkdir(parents=True)
        names = MODULE.private_names(game, {'WTF_PUBLIC_DENY': ' Guildy , Old Realm,, '})
        self.assertEqual(names, {'ACC1', '70', 'Hero', 'ACC2', '91', 'Alt', 'Guildy', 'Old Realm', 'OldRealm'})
        self.assertNotIn('SavedVariables', names)

    def test_short_names_are_ignored(self):
        game = self.root / 'game'
        (game / 'WTF/Account/ACC1/70/X').mkdir(parents=True)
        names = MODULE.private_names(game, {'WTF_PUBLIC_DENY': 'Y, '})
        self.assertNotIn('X', names)
        self.assertNotIn('Y', names)
        self.assertIn('ACC1', names)

    def test_contains_private_whole_words(self):
        self.assertTrue(MODULE.contains_private('Hero frames', {'Hero'}))
        self.assertTrue(MODULE.contains_private('hero-Realm', {'Hero'}))
        self.assertFalse(MODULE.contains_private('Heroic', {'Hero'}))
        self.assertFalse(MODULE.contains_private('Superhero', {'Hero'}))

    def test_contains_private_digits_whole_string(self):
        self.assertTrue(MODULE.contains_private('70', {'70'}))
        self.assertFalse(MODULE.contains_private('1700', {'70'}))
        self.assertFalse(MODULE.contains_private('70 fps', {'70'}))

    def test_battletag_shape_refused(self):
        self.assertTrue(MODULE.contains_private('Name#1234', frozenset()))
        self.assertFalse(MODULE.contains_private('#1 priority', frozenset()))


class Encoder:
    def __init__(self):
        self.strings = {}
        self.numbers = {}

    def text(self, value):
        return self.strings.setdefault(value, f"text-{len(self.strings) + 1:07d}")

    def number(self, value):
        return self.numbers.setdefault(json.dumps(value), f"number-{len(self.numbers) + 1:07d}")

    def encode(self, value):
        if isinstance(value, str):
            return {"$text": self.text(value)}
        if isinstance(value, bool) or value is None:
            return value
        if isinstance(value, (int, float)):
            return {"$number": self.number(value)}
        entries = [{"key": self.encode(k), "value": self.encode(v)} for k, v in value.items()]
        return {"$table": entries}

    @property
    def data(self):
        return {'version': 1, 'strings': self.strings, 'numbers': self.numbers}


def parse_map(text):
    values = {}
    for line in text.splitlines():
        if line and not line.startswith('#'):
            key, raw = line.split('=', 1)
            values[key] = json.loads(raw) if raw.startswith('"') else raw
    return values


class BuildTests(unittest.TestCase):
    NAMES = frozenset({'ACC1', 'Hero', 'Old Realm'})

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.bundle = Path(self.temp.name) / 'WTF'
        self.enc = Encoder()
        self.enc.text('ACC1')
        self.enc.text('Hero-Old Realm')
        self.enc.text('Main')

    def tearDown(self):
        self.temp.cleanup()

    def write(self, stem, values, account='ACC1'):
        path = self.bundle / 'scopes/Account' / self.enc.text(account) / 'SavedVariables' / (stem + '.json')
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(self.enc.encode(values)))
        return path

    def write_defaults(self, dbm_extra=None):
        dbm = {'DBM_AllSavedOptions': {'Default': {'AutoRespond': False, **(dbm_extra or {})},
                                       'Hero-Old Realm': {'AutoRespond': True}}}
        self.write('DBM-Core', dbm)
        self.write('Details', {'_detalhes_global': {'__profiles': {'Main': {'row_height': 14}}, 'current_profile': 'Main'}})

    def build(self, names=None):
        return MODULE.build_public_map(self.enc.data, self.bundle, self.NAMES if names is None else names)

    def decoded(self, built, stem):
        values = parse_map(built.text)
        alias_text = {alias: values['WTF_TEXT_' + alias.split('-')[1]] for alias in self.enc.strings.values()
                      if 'WTF_TEXT_' + alias.split('-')[1] in values}
        path = next(self.bundle.rglob(stem + '.json'))
        def walk(node):
            if isinstance(node, dict) and '$text' in node:
                return alias_text[node['$text']]
            if isinstance(node, dict) and '$number' in node:
                return json.loads(values['WTF_NUMBER_' + node['$number'].split('-')[1]])
            if isinstance(node, dict):
                return {walk(e['key']): walk(e['value']) for e in node['$table']}
            return node
        return walk(json.loads(path.read_text()))

    def test_profiles_renamed_and_references_follow(self):
        self.write_defaults()
        built = self.build()
        self.assertEqual(built.refusals, ())
        dbm = self.decoded(built, 'DBM-Core')['DBM_AllSavedOptions']
        self.assertEqual(set(dbm), {'Default', 'Forever 2'})
        details = self.decoded(built, 'Details')['_detalhes_global']
        self.assertEqual(set(details['__profiles']), {'Forever 3'})
        self.assertEqual(details['current_profile'], 'Forever 3')
        self.assertNotIn('Hero', built.text)
        self.assertNotIn('Old Realm', built.text)

    def test_account_alias_never_published(self):
        self.write_defaults()
        built = self.build()
        self.assertNotIn('WTF_TEXT_0000001=', built.text)
        self.assertNotIn('ACC1', built.text)

    def test_numbers_published(self):
        self.write_defaults({'scale': 0.8})
        built = self.build()
        alias = self.enc.numbers['0.8'].split('-')[1]
        self.assertIn(f'WTF_NUMBER_{alias}="0.8"', built.text.splitlines())

    def test_gate_refuses_name_inside_a_value(self):
        self.write_defaults({'note': 'Guildy bank'})
        built = self.build(self.NAMES | {'Guildy'})
        self.assertIsNone(built.text)
        self.assertEqual(built.refusals, ('DBM-Core DBM_AllSavedOptions.Default.note contains a private name',))
        self.assertNotIn('Guildy', ' '.join(built.refusals))

    def test_gate_refuses_space_stripped_realm_name(self):
        self.write_defaults({'friend': 'Someone-ClassicBetaPvP'})
        built = self.build(MODULE.private_names(self.bundle / 'nogame', {'WTF_PUBLIC_DENY': 'Classic Beta PvP'}))
        self.assertIsNone(built.text)
        self.assertTrue(built.refusals)

    def test_gate_refuses_apostrophe_stripped_realm_name(self):
        self.write_defaults({'friend': 'Someone-KelThuzad'})
        built = self.build(MODULE.private_names(self.bundle / 'nogame', {'WTF_PUBLIC_DENY': "Kel'Thuzad"}))
        self.assertIsNone(built.text)
        self.assertTrue(built.refusals)

    def test_gate_refusal_masks_a_private_key(self):
        self.write_defaults({'Guildy': 1})
        built = self.build(self.NAMES | {'Guildy'})
        self.assertIsNone(built.text)
        self.assertTrue(built.refusals)
        self.assertNotIn('Guildy', ' '.join(built.refusals))

    def test_numeric_name_ignores_number_values(self):
        self.write_defaults({'threshold': 70})
        names = self.NAMES | {'70'}
        built = self.build(names)
        self.assertEqual(built.refusals, ())
        self.assertIsNotNone(built.text)

    def test_numeric_name_ignores_number_keys(self):
        self.write_defaults({'coords': {70: 5}})
        built = self.build(self.NAMES | {'70'})
        self.assertEqual(built.refusals, ())

    def test_numeric_name_refuses_a_string_value(self):
        self.write_defaults({'threshold': '70'})
        built = self.build(self.NAMES | {'70'})
        self.assertIsNone(built.text)
        self.assertEqual(len(built.refusals), 1)

    def test_two_account_scopes_refused(self):
        self.write_defaults()
        self.write('DBM-Core', {'DBM_AllSavedOptions': {}}, account='ACC9')
        built = self.build()
        self.assertIsNone(built.text)
        self.assertEqual(built.refusals, ('the public map supports one account',))

    def test_header_and_sorted_lines(self):
        self.write_defaults({'scale': 0.8})
        lines = self.build().text.splitlines()
        self.assertEqual(tuple(lines[:3]), MODULE.MAP_HEADER)
        self.assertEqual(lines[3:], sorted(lines[3:]))
        self.assertTrue(self.build().text.endswith('\n'))

    def test_forever_name_already_used_gets_a_suffix(self):
        self.write_defaults({'label': 'Forever 2'})
        built = self.build()
        dbm = self.decoded(built, 'DBM-Core')['DBM_AllSavedOptions']
        self.assertEqual(set(dbm), {'Default', 'Forever 2.2'})
        self.assertEqual(dbm['Default']['label'], 'Forever 2')
        details = self.decoded(built, 'Details')['_detalhes_global']
        self.assertEqual(set(details['__profiles']), {'Forever 3'})

    def test_profile_names_stable_across_exports(self):
        enc = Encoder()
        for filler in ('ACC1', 'f2', 'f3', 'f4', 'P5', 'f6', 'f7', 'f8', 'P9'):
            enc.text(filler)
        self.enc = enc
        self.write('DBM-Core', {'DBM_AllSavedOptions': {'Default': {'a': True}, 'P5': {'a': True}, 'P9': {'a': True}}})
        first = self.decoded(self.build(), 'DBM-Core')['DBM_AllSavedOptions']
        self.assertEqual(set(first), {'Default', 'Forever 5', 'Forever 9'})
        self.write('DBM-Core', {'DBM_AllSavedOptions': {'Default': {'a': True}, 'P9': {'a': True}}})
        second = self.decoded(self.build(), 'DBM-Core')['DBM_AllSavedOptions']
        self.assertEqual(set(second), {'Default', 'Forever 9'})

    def test_profile_container_names(self):
        for name in ('profiles', '__profiles', 'DBM_AllSavedOptions', 'DBMPartyVanilla_AllSavedVars'):
            self.assertTrue(MODULE.is_profile_container(name))
        for name in ('profile', 'global', 'AllSavedVars', 'x_AllSavedOptionsExtra'):
            self.assertFalse(MODULE.is_profile_container(name))


if __name__ == "__main__":
    unittest.main()
