"""Unit tests for AXI DMA high-address acceptance checks.

These tests exercise validation logic without requiring the FPGA hardware.
"""

import unittest

import numpy as np

from check import in_high_ddr, integer_parameter, transfer


class Buffer(np.ndarray):
    def __new__(cls, words, physical_address):
        obj = np.zeros(words, dtype=np.uint32).view(cls)
        obj.physical_address = physical_address
        return obj

    def invalidate(self):
        pass


class Channel:
    def __init__(self, on_transfer=None, idle=True):
        self.on_transfer = on_transfer
        self.idle = idle
        self.error = False

    def transfer(self, buffer):
        if self.on_transfer:
            self.on_transfer(buffer)

    def wait(self):
        pass


class DMACheckTests(unittest.TestCase):
    def test_address_within_eight_gibibyte_module(self):
        self.assertTrue(in_high_ddr(Buffer(8, 0x800000000), "8GB"))
        self.assertTrue(in_high_ddr(Buffer(8, 0x980000000 - 32), "8GB"))
        self.assertFalse(in_high_ddr(Buffer(16, 0x980000000 - 32), "8GB"))
        self.assertFalse(in_high_ddr(Buffer(8, 0x800000000 - 4), "8GB"))

    def test_address_within_four_gibibyte_module(self):
        self.assertTrue(in_high_ddr(Buffer(8, 0x880000000 - 32), "4GB"))
        self.assertFalse(in_high_ddr(Buffer(16, 0x880000000 - 32), "4GB"))

    def test_address_parameter(self):
        self.assertEqual(integer_parameter({"C_ADDR_WIDTH": "0x40"}, "c_addr_width"), 64)
        with self.assertRaises(RuntimeError):
            integer_parameter({}, "C_ADDR_WIDTH")
        with self.assertRaises(RuntimeError):
            integer_parameter({"C_ADDR_WIDTH": 64, "c_addr_width": 64}, "C_ADDR_WIDTH")

    def test_dma_roundtrip(self):
        source = Buffer(64, 0x800000000)
        destination = Buffer(64, 0x800100000)
        source[:] = np.arange(64, dtype=np.uint32)
        received = []
        dma = type("DMA", (), {
            "recvchannel": Channel(lambda buffer: received.append(buffer)),
            "sendchannel": Channel(lambda buffer: np.copyto(received[0], buffer)),
        })()
        transfer(dma, source, destination, 0.2)
        np.testing.assert_array_equal(source, destination)

    def test_dma_timeout(self):
        source = Buffer(16, 0x800000000)
        destination = Buffer(16, 0x800100000)
        dma = type("DMA", (), {
            "recvchannel": Channel(idle=False),
            "sendchannel": Channel(idle=False),
        })()
        with self.assertRaises(TimeoutError):
            transfer(dma, source, destination, 0.001)


if __name__ == "__main__":
    unittest.main()
