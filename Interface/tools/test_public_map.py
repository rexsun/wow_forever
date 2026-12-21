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
        self.assertEqual(names, {'ACC1', '70', 'Hero', 'ACC2', '91', 'Alt', 'Guildy', 'Old Realm'})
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


if __name__ == "__main__":
    unittest.main()
