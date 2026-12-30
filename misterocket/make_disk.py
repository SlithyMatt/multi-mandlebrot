#!/usr/bin/env python3
"""Make the smallest FAT12 disk image that holds the given files.

    make_disk.py DISK.DAT FILE=PATH_ON_DISK ...

The image has no partition table, 512-byte sectors and clusters, one FAT and a
root directory just big enough, which is what the MicroPython port for
MiSTeRocket mounts. It has no free space. PATH_ON_DISK may include folders, and
names (ASCII only) are kept as long file names.
"""
import struct
import sys

SECTOR = 512
ENTRY = 32
DATE = (2018 - 1980) << 9 | 1 << 5 | 1  # fixed, so the image is reproducible
DIRECTORY = 0x10
ARCHIVE = 0x20


def sectors(size):
    return (size + SECTOR - 1) // SECTOR


def short_name(number):
    # Only needed to be unique in its folder: the long name is what's used.
    return b"F~%-6d   " % number


def dir_entry(name, attr, cluster, size):
    return struct.pack("<11sB8xH2xHHI", name, attr, DATE, DATE, cluster, size)


def named_entries(name, number, attr, cluster, size):
    """The long file name entries for name, then its short entry."""
    short = short_name(number)
    checksum = 0
    for c in short:
        checksum = ((checksum >> 1 | checksum << 7) + c) & 0xFF

    chars = [ord(c) for c in name]
    if len(chars) % 13:
        chars.append(0)
    chars += [0xFFFF] * (-len(chars) % 13)

    entries = []
    for i in range(len(chars) // 13):
        part = struct.pack("<13H", *chars[i * 13:i * 13 + 13])
        order = i + 1 | (0x40 if (i + 1) * 13 == len(chars) else 0)
        entries.append(struct.pack("<B10sBBB12sH4s", order, part[:10], 0x0F, 0,
                                   checksum, part[10:22], 0, part[22:]))
    return b"".join(reversed(entries)) + dir_entry(short, attr, cluster, size)


def entry_count(folder):
    return sum((len(name) + 12) // 13 + 1 for name in folder)


def make_image(tree):
    """tree maps names to bytes (a file) or to another such dict (a folder)."""
    chains = []  # the contents of each file and folder, in cluster order
    next_cluster = [2]

    def allocate(size):
        count = sectors(size)
        first = next_cluster[0] if count else 0
        next_cluster[0] += count
        if count:
            chains.append([first, count, b""])
        return first

    def add_folder(folder, own, parent):
        data = b""
        if own is not None:
            data = (dir_entry(b".          ", DIRECTORY, own, 0) +
                    dir_entry(b"..         ", DIRECTORY, parent, 0))
        for number, (name, item) in enumerate(folder.items(), 1):
            if isinstance(item, dict):
                cluster = allocate((entry_count(item) + 2) * ENTRY)
                chain = chains[-1]
                chain[2] = add_folder(item, cluster, own or 0)
                data += named_entries(name, number, DIRECTORY, cluster, 0)
            else:
                cluster = allocate(len(item))
                if cluster:
                    chains[-1][2] = item
                data += named_entries(name, number, ARCHIVE, cluster, len(item))
        return data

    root = add_folder(tree, None, 0)
    clusters = next_cluster[0] - 2
    if not 0 < clusters < 4085:
        sys.exit("make_disk.py: the files don't fit a FAT12 disk")

    fat = [0xFF8, 0xFFF]
    for first, count, _ in chains:
        fat += [first + i + 1 for i in range(count - 1)] + [0xFFF]
    fat_bytes = bytearray((len(fat) * 3 + 1) // 2)
    for i, value in enumerate(fat):
        at = i * 3 // 2
        if i & 1:
            fat_bytes[at] |= value << 4 & 0xF0
            fat_bytes[at + 1] = value >> 4
        else:
            fat_bytes[at] = value & 0xFF
            fat_bytes[at + 1] |= value >> 8

    fat_sectors = sectors(len(fat_bytes))
    root_sectors = sectors(len(root))
    total = 1 + fat_sectors + root_sectors + clusters

    boot = bytearray(SECTOR)
    struct.pack_into("<3s8sHBHBHHBHHH", boot, 0, b"\xeb\xfe\x90", b"MSDOS5.0",
                     SECTOR, 1, 1, 1, root_sectors * SECTOR // ENTRY, total,
                     0xF8, fat_sectors, 63, 255)
    struct.pack_into("<BxBI11s8s", boot, 36, 0x80, 0x29, 0x4D414E44,
                     b"MANDELBROT ", b"FAT12   ")
    boot[510:] = b"\x55\xaa"

    def pad(data, count):
        return bytes(data).ljust(count * SECTOR, b"\0")

    return (bytes(boot) + pad(fat_bytes, fat_sectors) + pad(root, root_sectors) +
            b"".join(pad(data, count) for _, count, data in chains))


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    tree = {}
    for arg in sys.argv[2:]:
        source, _, target = arg.partition("=")
        *folders, name = (target or source).strip("/").split("/")
        folder = tree
        for part in folders:
            folder = folder.setdefault(part, {})
        with open(source, "rb") as f:
            folder[name] = f.read()
    image = make_image(tree)
    with open(sys.argv[1], "wb") as f:
        f.write(image)
    print("%s: %d bytes" % (sys.argv[1], len(image)))


if __name__ == "__main__":
    main()
