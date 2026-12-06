import importlib.util
import tempfile
import unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location(
    "sd25_boot", Path(__file__).with_name("sd25-boot.py")
)
sd25 = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sd25)


class SD25Test(unittest.TestCase):
    def setUp(self):
        self.source = b"\x00" * sd25.OFFSET + sd25.OLD + b"unchanged"
        self.target = b"\x00" * sd25.OFFSET + sd25.NEW + b"unchanged"

    def test_exact_frequency_cell(self):
        self.assertEqual(
            sd25.patch_frequency(
                self.source, sd25.digest(self.source), sd25.digest(self.target)
            ),
            self.target,
        )

    def test_wrong_input_rejected(self):
        with self.assertRaises(ValueError):
            sd25.patch_frequency(self.source, "0" * 64, sd25.digest(self.target))

    def test_wrong_output_rejected(self):
        with self.assertRaises(ValueError):
            sd25.patch_frequency(self.source, sd25.digest(self.source), "0" * 64)

    def test_unexpected_frequency_rejected(self):
        with self.assertRaises(ValueError):
            sd25.patch_frequency(self.target, sd25.digest(self.target), sd25.digest(self.target))

    def test_existing_output_preserved(self):
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "BOOT.BIN"
            output.write_bytes(self.source)
            with self.assertRaises(FileExistsError):
                sd25.write_exclusive(output, self.target)
            self.assertEqual(output.read_bytes(), self.source)


if __name__ == "__main__":
    unittest.main()
