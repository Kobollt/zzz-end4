#!/usr/bin/env python3
"""Private UKI validation: inspect PE sections and explicitly named Plymouth files.
Never print kernel command-line contents or extract the full initramfs.
"""
import argparse
import io
import stat
import mmap
import struct
import subprocess
import sys
from pathlib import Path


def require(condition, message):
    if not condition:
        raise ValueError(message)


def pe_sections(path):
    with open(path, "rb") as f, mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ) as data:
        require(data[:2] == b"MZ", "Not a PE/COFF executable")
        start = struct.unpack_from("<I", data, 60)[0]
        require(data[start:start+4] == b"PE\0\0", "Invalid PE signature")
        machine, count, _, _, _, opt_len, _ = struct.unpack_from("<HHIIIHH", data, start+4)
        opt = start + 24
        require(machine == 0xAA64 and struct.unpack_from("<H", data, opt)[0] == 0x20B,
                "Not an AArch64 PE32+ UKI")
        require(opt_len >= 152, "Truncated optional header")
        # PE security directory is a file offset to Authenticode certificates.
        cert_offset, cert_size = struct.unpack_from("<II", data, opt+112+4*8)
        require(cert_offset == 0 and cert_size == 0, "Signed UKI: refuse to replace without signing plan")
        sections = {}
        for i in range(count):
            at = opt+opt_len+i*40
            name = bytes(data[at:at+8]).rstrip(b"\0").decode("ascii")
            virtual_size, _, raw_size, file_offset = struct.unpack_from("<IIII", data, at+8)
            if name in (".linux", ".uname", ".cmdline", ".osrel", ".splash", ".initrd"):
                require(name not in sections and file_offset+raw_size <= len(data), "Invalid or repeated UKI section")
                size = min(raw_size, virtual_size) if virtual_size else raw_size
                require(size > 0, f"Empty UKI section: {name}")
                sections[name] = bytes(data[file_offset:file_offset+size])
        for name in (".linux", ".uname", ".initrd"):
            require(name in sections, f"Missing section: {name}")
        return sections


def main_cpio_offset(image):
    # mkinitcpio may prefix an uncompressed early CPIO archive. Walk headers
    # (without extracting payloads) and skip only padding after TRAILER!!!.
    if image[:6] not in (b"070701", b"070702"):
        return 0
    offset = 0
    while image[offset:offset+6] in (b"070701", b"070702"):
        header = image[offset:offset+110]
        require(len(header) == 110, "Invalid early CPIO header")
        size = int(header[54:62], 16)
        namesize = int(header[94:102], 16)
        require(namesize > 0, "Invalid early CPIO name size")
        name = image[offset+110:offset+110+namesize].rstrip(b"\0")
        offset = (offset+110+namesize+3)&~3
        offset = (offset+size+3)&~3
        require(offset <= len(image), "Invalid early CPIO payload")
        if name == b"TRAILER!!!":
            while offset < len(image) and image[offset] == 0:
                offset += 1
            return offset if offset < len(image) else 0
    raise ValueError("Invalid early CPIO archive")


THEME_FILES = (
    'zenless-unlock.plymouth', 'zenless-unlock.script', 'setup.png',
    'brand.png', 'caption.png', 'panel.png', 'bullet.png',
)
CONFIG_PATH = b'etc/plymouth/plymouthd.conf'
ASSET_PREFIX = b'usr/share/plymouth/themes/zenless-unlock/'


def read_exact(stream, size):
    value = stream.read(size)
    require(len(value) == size, 'Truncated CPIO member')
    return value


def discard(stream, size):
    while size:
        part = min(size, 65536)
        read_exact(stream, part)
        size -= part


def read_cpio_members(stream, wanted):
    """Keep only requested regular files in memory; no full archive extraction."""
    found = {}
    while True:
        header = read_exact(stream, 110)
        require(header[:6] in (b'070701', b'070702'), 'Invalid main CPIO header')
        mode = int(header[14:22], 16)
        size = int(header[54:62], 16)
        namesize = int(header[94:102], 16)
        require(0 < namesize <= 16384, 'Invalid CPIO name size')
        name = read_exact(stream, namesize).rstrip(b'\0')
        discard(stream, -(110 + namesize) % 4)
        if name == b'TRAILER!!!':
            discard(stream, size)
            break
        name = name.removeprefix(b'./').lstrip(b'/')
        if name in wanted:
            require(name not in found, 'Repeated selected CPIO entry')
            require(stat.S_ISREG(mode), 'Selected CPIO entry is not a regular file')
            require(size <= 4 * 1024 * 1024, 'Selected CPIO file exceeds safe size')
            found[name] = read_exact(stream, size)
        else:
            discard(stream, size)
        discard(stream, -size % 4)
    # Drain padding so zstd can exit cleanly rather than receive SIGPIPE.
    while stream.read(65536):
        pass
    return found


def selected_from_image(image, work, wanted):
    offset = main_cpio_offset(image)
    if image[offset:offset+4] == b'\x28\xb5\x2f\xfd':
        raw = work / 'initrd-stream.img'
        raw.write_bytes(image[offset:])
        try:
            with subprocess.Popen(['zstd', '-dc', str(raw)], stdout=subprocess.PIPE,
                                  stderr=subprocess.DEVNULL) as decompressed:
                try:
                    result = read_cpio_members(decompressed.stdout, wanted)
                except Exception:
                    decompressed.kill()
                    raise
                finally:
                    decompressed.stdout.close()
                require(decompressed.wait() == 0, 'Unable to read initrd stream')
                return result
        finally:
            raw.unlink(missing_ok=True)
    if image[offset:offset+6] in (b'070701', b'070702'):
        return read_cpio_members(io.BytesIO(image[offset:]), wanted)
    raise ValueError('Unsupported initramfs compression')


def theme_from_members(members):
    require(CONFIG_PATH in members, 'Missing embedded Plymouth configuration')
    for line in members[CONFIG_PATH].decode('utf-8').splitlines():
        if line.startswith('Theme='):
            return line.partition('=')[2].strip()
    raise ValueError('No Theme entry in embedded Plymouth configuration')


def embedded_theme(image, work):
    return theme_from_members(selected_from_image(image, work, {CONFIG_PATH}))


def verify_theme_assets(image, work, directory, label):
    require(directory.is_dir() and not directory.is_symlink(), 'Invalid approved asset directory')
    require({p.name for p in directory.iterdir()} == set(THEME_FILES),
            'Approved theme directory contains missing or unexpected files')
    paths = {ASSET_PREFIX + name.encode(): directory / name for name in THEME_FILES}
    for path in paths.values():
        require(path.is_file() and not path.is_symlink(), f'Invalid approved asset: {path.name}')
    members = selected_from_image(image, work, {CONFIG_PATH, *paths})
    require(theme_from_members(members) == 'zenless-unlock', f'{label} does not select Zenless')
    for member, path in paths.items():
        require(member in members, f'{label} missing embedded asset: {path.name}')
        require(members[member] == path.read_bytes(), f'{label} embedded asset bytes differ: {path.name}')
    print(f'{label}: all seven embedded assets byte-identical to approved installed source')


def normalized(value):
    return value.rstrip(b"\0\r\n \t")


def main():
    p = argparse.ArgumentParser()
    p.add_argument("old", type=Path)
    p.add_argument("work", type=Path)
    p.add_argument("--new", type=Path)
    p.add_argument("--assets-dir", type=Path)
    p.add_argument("--loose", type=Path)
    p.add_argument("--old-assets-dir", type=Path)
    p.add_argument("--old-loose", type=Path)
    args = p.parse_args()
    old = pe_sections(args.old)
    old_theme = embedded_theme(old[".initrd"], args.work)
    print(f"Original embedded Plymouth theme: {old_theme}")
    if args.old_assets_dir is not None:
        verify_theme_assets(old['.initrd'], args.work, args.old_assets_dir, 'Original UKI initramfs')
        if args.old_loose is not None:
            verify_theme_assets(args.old_loose.read_bytes(), args.work, args.old_assets_dir, 'Original loose initramfs')
    if args.new is None:
        require(old_theme in ("omarchy", "zenless-unlock"), "Unexpected original Plymouth theme; no automatic replacement")
        if ".cmdline" in old:
            cmdline = normalized(old[".cmdline"])
            require(b"\0" not in cmdline and cmdline, "Invalid embedded kernel command line")
            (args.work / "cmdline").write_bytes(cmdline+b"\n")
        if ".splash" in old:
            (args.work / "splash.bmp").write_bytes(old[".splash"])
        if ".osrel" in old:
            (args.work / "os-release").write_bytes(normalized(old[".osrel"])+b"\n")
        return
    new = pe_sections(args.new)
    require(old[".linux"] == new[".linux"], "Embedded kernel changed")
    for name in (".uname", ".cmdline", ".osrel"):
        require((name in old)==(name in new), f"Section presence changed: {name}")
        if name in old:
            require(normalized(old[name]) == normalized(new[name]), f"Section changed: {name}")
    require(old.get(".splash") == new.get(".splash"), "UEFI splash section changed")
    new_theme = embedded_theme(new[".initrd"], args.work)
    require(new_theme == "zenless-unlock", "New UKI does not select Zenless")
    print("Verified identical kernel, command line, OS/release and splash; new embedded theme: zenless-unlock")
    if args.assets_dir is not None:
        verify_theme_assets(new['.initrd'], args.work, args.assets_dir, 'UKI initramfs')
        if args.loose is not None:
            verify_theme_assets(args.loose.read_bytes(), args.work, args.assets_dir, 'Loose initramfs')


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, subprocess.SubprocessError, struct.error) as error:
        print(f"UKI validation failed: {error}", file=sys.stderr)
        sys.exit(1)
