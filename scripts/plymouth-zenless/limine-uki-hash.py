#!/usr/bin/env python3
"""Prepare a digest-only Limine configuration change; never write the ESP.
Limine v12 paths use '#' followed by the BLAKE2b-512 digest of on-disk bytes.
https://github.com/Limine-Bootloader/Limine/blob/v12.x/CONFIG.md#paths
"""
import argparse
import hashlib
import re
import sys
from pathlib import Path


# Match only a complete generated file path, not comments, snapshots or fallback.
ENTRY = re.compile(rb"(?im)^([ \t]*(?:path|image_path|kernel_path)[ \t]*:[ \t]*boot\(\):/EFI/Linux/omarchy_linux-aurora\.efi#)([0-9a-f]{128})(?=[ \t]*\r?$)")


def digest(path):
    value = hashlib.blake2b()
    with path.open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            value.update(chunk)
    return value.hexdigest().encode('ascii')


def prepare(config, old, new, require_old=False):
    matches = list(ENTRY.finditer(config))
    if len(matches) != 1:
        raise ValueError('Expected exactly one pinned boot(): path for omarchy_linux-aurora.efi')
    match = matches[0]
    pinned = match.group(2).lower()
    old_hash, new_hash = digest(old), digest(new)
    if pinned == new_hash:
        if require_old and old_hash != new_hash:
            raise ValueError('Pin already points to a different image; refusing pair replacement')
        return config, False
    if pinned != old_hash:
        raise ValueError('Current pinned digest does not match the verified original UKI; refusing')
    # No reserialization: every other byte, including entry, cmdline, snapshots,
    # formatting, final newline and CRLF, remains exactly as it was.
    start, end = match.span(2)
    changed = config[:start] + new_hash + config[end:]
    if len(changed) != len(config) or changed[:start] != config[:start] or changed[end:] != config[end:]:
        raise ValueError('Unexpected config modification')
    if ENTRY.search(changed).group(2).lower() != new_hash:
        raise ValueError('Result does not pin the new UKI')
    return changed, True


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('config', type=Path)
    parser.add_argument('old', type=Path)
    parser.add_argument('new', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--require-old', action='store_true')
    args = parser.parse_args()
    original = args.config.read_bytes()
    changed, updated = prepare(original, args.old, args.new, args.require_old)
    args.output.write_bytes(changed)
    print('Prepared single verified UKI digest update' if updated else 'UKI digest already matches')


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError) as error:
        print(f'Limine hash validation failed: {error}', file=sys.stderr)
        sys.exit(1)
