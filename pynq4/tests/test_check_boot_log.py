import importlib.util
from pathlib import Path
import unittest

MODULE_PATH = Path(__file__).resolve().parents[1] / "check-boot-log.py"
spec = importlib.util.spec_from_file_location("check_boot_log", MODULE_PATH)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class BootLogTests(unittest.TestCase):
    def test_complete_boot(self):
        raw = (b"Xilinx Zynq MP First Stage Boot Loader\r\n"
               b"NOTICE: BL31: Built\nU-Boot 2025.2\n"
               b"Linux version 6.12.40\n\x1b[1;32mPYNQ login:\x1b[0m ")
        finding = module.inspect(raw)
        self.assertTrue(finding["uart_sequence_passed"])
        self.assertTrue(all(finding["stages"].values()))
        self.assertFalse(finding["physical_sd_boot_verified"])

    def test_incomplete_boot(self):
        finding = module.inspect(b"U-Boot 2025.2\nStarting kernel...\n")
        self.assertFalse(finding["uart_sequence_passed"])
        self.assertIn("linux_kernel", finding["missing_required_stages"])

    def test_kernel_panic(self):
        raw = b"U-Boot\nLinux version 6.12.40\nKernel panic - not syncing\npynq login:\n"
        finding = module.inspect(raw)
        self.assertFalse(finding["uart_sequence_passed"])
        self.assertIn("kernel_panic", finding["fatal_indicators"])

    def test_empty_log(self):
        finding = module.inspect(b"")
        self.assertFalse(finding["uart_sequence_passed"])
        self.assertEqual(finding["bytes_captured"], 0)

    def test_invalid_utf8(self):
        finding = module.inspect(b"\xffU-Boot\rLinux version 6.12\rAUP-ZU3 login:")
        self.assertFalse(finding["uart_sequence_passed"])
        self.assertIn("fsbl", finding["missing_required_stages"])

    def test_missing_early_firmware(self):
        finding = module.inspect(b"U-Boot 2025.2\\nLinux version 6.12\\nAUP-ZU3 login:")
        self.assertFalse(finding["uart_sequence_passed"])
        self.assertIn("tf_a", finding["missing_required_stages"])

    def test_out_of_order_stages(self):
        raw = (b"Xilinx Zynq MP First Stage Boot Loader\\n"
               b"Linux version 6.12\\nNOTICE: BL31\\n"
               b"U-Boot 2025.2\\nAUP-ZU3 login:")
        finding = module.inspect(raw)
        self.assertTrue(all(finding["stages"].values()))
        self.assertFalse(finding["stages_in_order"])
        self.assertFalse(finding["uart_sequence_passed"])


if __name__ == "__main__":
    unittest.main()
