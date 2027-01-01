"""Exercise KL03 framing and size limits with small in-memory planes."""
from io import BytesIO
from pathlib import Path
from struct import pack
import sys
import unittest
from unittest.mock import patch
import zlib

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import lightpack


def frame(encoded):
    return pack("<I", len(encoded)) + encoded


class LightPackTest(unittest.TestCase):
    plane = bytes(range(256)) * 16
    encoded = zlib.compress(plane)
    record = frame(encoded)

    def test_round_trip(self):
        for side in (512, 2048):
            dims = pack("<III", side, 40, side * 4)
            sizes = (len(self.plane),) * 42
            with self.subTest(side=side), patch.object(lightpack, "_plane_sizes", return_value=sizes):
                stream = BytesIO(b"KL03" + dims + self.record * 42)
                self.assertEqual(list(lightpack.unpack(stream, side)), [b"KL02" + dims] + [self.plane] * 42)

    def test_small_map_plane_dimensions(self):
        sky = bytes(range(256)) * 1024
        floor = sky * 16
        dims = pack("<III", 512, 40, 2048)
        data = b"KL03" + dims + frame(zlib.compress(sky)) * 40 + frame(zlib.compress(floor)) * 2
        raw_planes = [b"KL02" + dims] + [sky] * 40 + [floor] * 2
        self.assertEqual(list(lightpack.unpack(BytesIO(data), 512)), raw_planes)

    def test_layout(self):
        dims = pack("<III", 2048, 40, 8192)
        with patch.object(lightpack, "_plane_sizes", return_value=(len(self.plane),) * 2):
            for data in (b"", b"KL02" + dims, b"KL03" + bytes(12),
                         b"KL03" + pack("<III", 512, 40, 2048) + self.record * 2,
                         b"KL03" + pack("<III", 2048, 41, 8192) + self.record * 2,
                         b"KL03" + pack("<III", 2048, 40, 4096) + self.record * 2,
                         b"KL03" + dims + self.record, b"KL03" + dims + self.record * 3):
                with self.subTest(length=len(data)), self.assertRaises(ValueError):
                    list(lightpack.unpack(BytesIO(data)))

    def test_invalid_framing(self):
        for data in (b"", b"\x01", bytes(4), b"\xff" * 4, self.record[:-1], frame(b"junk"),
                     frame(self.encoded[:-1]), frame(self.encoded + b"x"),
                     frame(self.encoded + self.encoded)):
            with self.subTest(length=len(data)), self.assertRaises(ValueError):
                lightpack.decode_plane(BytesIO(data), len(self.plane))

    def test_wrong_decoded_size(self):
        for size in (len(self.plane) + 1, len(self.plane) - 1, 1 << 20):
            with self.subTest(size=size), self.assertRaises(ValueError):
                data = frame(zlib.compress(bytes(size)))
                lightpack.decode_plane(BytesIO(data), len(self.plane))

    def test_length_guard_before_read(self):
        stream = BytesIO(pack("<I", 4201) + bytes(4201))
        with self.assertRaises(ValueError):
            lightpack.decode_plane(stream, 4096)
        self.assertEqual(stream.tell(), 4)


if __name__ == "__main__":
    unittest.main()
