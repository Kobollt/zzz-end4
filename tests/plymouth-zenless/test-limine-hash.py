#!/usr/bin/env python3
import hashlib
import importlib.util
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parents[2] / 'scripts/plymouth-zenless/limine-uki-hash.py'
spec = importlib.util.spec_from_file_location('limine_hash', HERE)
mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod)


class HashUpdate(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        p = Path(self.tmp.name)
        self.old = p/'old.efi'; self.new = p/'new.efi'
        self.old.write_bytes(b'old verified PE fixture');self.new.write_bytes(b'new verified PE fixture')
        self.oldhash = hashlib.blake2b(self.old.read_bytes()).hexdigest().encode()
        self.newhash = hashlib.blake2b(self.new.read_bytes()).hexdigest().encode()
        self.line = b'    path: boot():/EFI/Linux/omarchy_linux-aurora.efi#' + self.oldhash + b'\r\n'
        self.config = b'timeout: 5\r\n/Omarchy\r\n  /linux-aurora\r\n    protocol: efi\r\n' + self.line + b'    cmdline: unchanged\r\n  /Snapshots\r\n    path: boot():/EFI/Linux/snapshot.efi#' + self.oldhash + b'\r\n'
    def tearDown(self): self.tmp.cleanup()
    def test_exact_bytes(self):
        changed, updated = mod.prepare(self.config, self.old, self.new)
        self.assertTrue(updated)
        self.assertEqual(changed, self.config.replace(self.line, self.line.replace(self.oldhash,self.newhash)))
        self.assertEqual(len(changed), len(self.config))
    def test_idempotent(self):
        changed, _ = mod.prepare(self.config, self.old, self.new)
        self.assertEqual(mod.prepare(changed,self.old,self.new),(changed,False))
    def test_pair_requires_old_pin(self):
        changed,_=mod.prepare(self.config,self.old,self.new)
        with self.assertRaises(ValueError): mod.prepare(changed,self.old,self.new,require_old=True)
    def test_wrong_old_hash_refused(self):
        with self.assertRaises(ValueError): mod.prepare(self.config.replace(self.line,self.line.replace(self.oldhash,b'0'*128)),self.old,self.new)
    def test_duplicate_pinned_path_refused(self):
        with self.assertRaises(ValueError): mod.prepare(self.config+self.line,self.old,self.new)
    def test_commented_pin_refused(self):
        with self.assertRaises(ValueError): mod.prepare(self.config.replace(self.line,b'#'+self.line),self.old,self.new)
    def test_unknown_resource_refused(self):
        with self.assertRaises(ValueError): mod.prepare(self.config.replace(self.line,self.line.replace(b'boot():',b'boot(3):')),self.old,self.new)


if __name__ == '__main__': unittest.main()
