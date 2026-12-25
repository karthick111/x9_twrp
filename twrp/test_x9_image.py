import unittest
from x9_image import LIMIT, archive, inputs, inspect


class LayoutChecks(unittest.TestCase):
    def test_components(self):
        inputs()

    def test_overflow(self):
        with self.assertRaisesRegex(ValueError, "partition bounds"):
            inspect(bytes(LIMIT + 1))

    def test_unrelated_image(self):
        with self.assertRaisesRegex(ValueError, "Android header"):
            inspect(bytes(4096))

    def test_wrong_layout(self):
        with self.assertRaisesRegex(ValueError, "X9 layout"):
            inspect(b"ANDROID!" + bytes(2048))

    def test_bad_archive(self):
        with self.assertRaisesRegex(ValueError, "newc"):
            archive(b"not a ramdisk")
