"""Lossless per-plane storage for supported R8 light bakes."""
from pathlib import Path
import struct
import zlib


def _header(magic, side):
    if side not in (512, 2048):
        raise ValueError('Unsupported light field dimensions')
    return struct.pack('<4sIII', magic, side, 40, side * 4)


def _plane_sizes(side):
    return (side**2,) * 40 + ((side * 4)**2,) * 2


def exact(stream, size):
    data = stream.read(size)
    if len(data) != size:
        raise ValueError('Truncated light field')
    return data


def decode_plane(stream, size):
    length, = struct.unpack('<I', exact(stream, 4))
    if not 0 < length <= size + size // 100 + 64:
        raise ValueError('Invalid light plane length')
    decoder = zlib.decompressobj()
    try:
        data = decoder.decompress(exact(stream, length), size + 1)
    except zlib.error as exc:
        raise ValueError('Invalid light plane') from exc
    if len(data) != size or not decoder.eof or decoder.unused_data or decoder.unconsumed_tail:
        raise ValueError('Invalid light plane dimensions or trailing bytes')
    return data


def unpack(stream, side=2048):
    """Yield a KL02 header and 42 planes with a bounded inflate per plane."""
    if exact(stream, 16) != _header(b'KL03', side):
        raise ValueError('Unexpected packed light field header')
    yield _header(b'KL02', side)
    for size in _plane_sizes(side):
        yield decode_plane(stream, size)
    if stream.read(1):
        raise ValueError('Unexpected data after the final light plane')


def pack(source: Path, destination: Path, side=2048):
    """Leave the development bake untouched. Only export a verified copy."""
    with source.open('rb') as src:
        if exact(src, 16) != _header(b'KL02', side):
            raise ValueError('Unexpected light bake header')
        with destination.open('xb') as dst:
            dst.write(_header(b'KL03', side))
            for size in _plane_sizes(side):
                encoded = zlib.compress(exact(src, size), 6)
                dst.write(struct.pack('<I', len(encoded)))
                dst.write(encoded)
            if src.read(1):
                raise ValueError('Trailing bytes in the light bake')
        src.seek(0)
        with destination.open('rb') as packed:
            for plane in unpack(packed, side):
                if plane != exact(src, len(plane)):
                    raise ValueError('Light plane changed during export')
