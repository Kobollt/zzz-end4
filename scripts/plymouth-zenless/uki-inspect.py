#!/usr/bin/env python3
"""Private UKI validation: inspect PE sections, and only the Plymouth config.
Never print kernel command-line contents or extract the full initramfs.
"""
import argparse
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


def embedded_theme(image, work):
    offset = main_cpio_offset(image)
    # This inspected Asahi uses zstd; refuse unknown compression and avoid
    # extracting the initramfs onto disk. bsdtar emits one named config only.
    raw = work / "initrd-stream.img"
    raw.write_bytes(image[offset:])
    try:
        if image[offset:offset+4] == b"\x28\xb5\x2f\xfd":
            with subprocess.Popen(["zstd", "-dc", str(raw)], stdout=subprocess.PIPE,
                                  stderr=subprocess.DEVNULL) as decompressed:
                result = subprocess.run(["bsdtar", "-xOf", "-", "etc/plymouth/plymouthd.conf"],
                                        stdin=decompressed.stdout, stdout=subprocess.PIPE,
                                        stderr=subprocess.DEVNULL, check=True)
                decompressed.stdout.close()
                require(decompressed.wait() == 0, "Unable to read initrd stream")
        elif image[offset:offset+6] in (b"070701", b"070702"):
            result = subprocess.run(["bsdtar", "-xOf", str(raw), "etc/plymouth/plymouthd.conf"],
                                    stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, check=True)
        else:
            raise ValueError("Unsupported initramfs compression")
        for line in result.stdout.decode("utf-8").splitlines():
            if line.startswith("Theme="):
                return line.partition("=")[2].strip()
        raise ValueError("No Theme entry in embedded Plymouth configuration")
    finally:
        raw.unlink(missing_ok=True)


def normalized(value):
    return value.rstrip(b"\0\r\n \t")


def main():
    p = argparse.ArgumentParser()
    p.add_argument("old", type=Path)
    p.add_argument("work", type=Path)
    p.add_argument("--new", type=Path)
    args = p.parse_args()
    old = pe_sections(args.old)
    old_theme = embedded_theme(old[".initrd"], args.work)
    print(f"Original embedded Plymouth theme: {old_theme}")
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


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, subprocess.SubprocessError, struct.error) as error:
        print(f"UKI validation failed: {error}", file=sys.stderr)
        sys.exit(1)
