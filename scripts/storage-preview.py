#!/usr/bin/env python3
"""Storage: bounded directory metadata and one explicitly selected raster thumbnail."""
import base64
import io
import json
import os
import re
import stat
import subprocess
import sys
import unicodedata
import warnings
import zipfile
import xml.etree.ElementTree as ET
from pathlib import Path

MAX_SCAN = 256
MAX_PREVIEW = 40
MAX_IMAGE_BYTES = 12 * 1024 * 1024
MAX_IMAGE_PIXELS = 16_000_000
MAX_DOCUMENT_BYTES = 16 * 1024 * 1024
MAX_DOCX_XML_BYTES = 1024 * 1024
DOC_EXTENSIONS = {'.docx', '.pdf'}
SCRIPT_EXTENSIONS = {'.bash','.zsh','.fish','.pyw','.lua','.pl','.php','.ps1','.bat','.cmd','.vbs','.tcl','.r','.mjs','.cjs','.ksh','.awk'}
MAX_TEXT_BYTES = 16 * 1024
MAX_TEXT_LINES = 80
MAX_TEXT_LINE_LENGTH = 512
TEXT_EXTENSIONS = {'.txt', '.md', '.markdown', '.log', '.csv', '.tsv', '.py', '.js', '.ts', '.jsx', '.tsx', '.qml', '.dart', '.java', '.kt', '.c', '.cpp', '.h', '.hpp', '.rs', '.go', '.rb', '.sh', '.css', '.scss'}
SENSITIVE_NAME = re.compile(r'(?:password|passwd|secret|token|credential|private[-_ .]?key|api[-_ .]?key|id[-_ .]?(?:rsa|ed25519)|oauth|auth|keyring|login|vault|cookie|netrc|[.]pem|certificate)', re.IGNORECASE)
IMAGE_EXTENSIONS = {'.png', '.jpg', '.jpeg', '.gif', '.webp'}


def open_dir(path):
    """Refuse symlink components, relative paths and traversal."""
    if not os.path.isabs(path) or '..' in Path(path).parts:
        raise ValueError('invalid directory')
    flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
    fd = os.open('/', flags)
    try:
        for part in Path(path).parts[1:]:
            next_fd = os.open(part, flags, dir_fd=fd)
            os.close(fd)
            fd = next_fd
        return fd
    except BaseException:
        os.close(fd)
        raise


def content_eligible(path, name, extensions):
    """Text previews are opt-in-by-selection, only non-hidden ordinary names and code/text types."""
    if not name or name.startswith('.') or '/' in name or '\x00' in name:
        return False
    if Path(name).suffix.lower() not in extensions:
        return False
    if SENSITIVE_NAME.search(name):
        return False
    return not any(part.startswith('.') or SENSITIVE_NAME.search(part) for part in Path(path).parts[1:])


def text_eligible(path, name):
    return content_eligible(path, name, TEXT_EXTENSIONS)


def document_eligible(path, name):
    return content_eligible(path, name, DOC_EXTENSIONS)


def preview(path):
    entries = []
    truncated = False
    try:
        fd = open_dir(path)
        try:
            with os.scandir(fd) as iterator:
                for i, entry in enumerate(iterator):
                    if i >= MAX_SCAN:
                        truncated = True
                        break
                    if entry.name.startswith('.'):
                        continue
                    try:
                        info = entry.stat(follow_symlinks=False)
                    except OSError:
                        continue
                    kind = 'folder' if stat.S_ISDIR(info.st_mode) else 'link' if stat.S_ISLNK(info.st_mode) else 'file'
                    name = ''.join('\ufffd' if unicodedata.category(c) in ('Cc','Cf','Cs') else c for c in entry.name)
                    ext = Path(name).suffix.lower()
                    regular = stat.S_ISREG(info.st_mode)
                    if kind == 'file' and regular:
                        if ext in IMAGE_EXTENSIONS | {'.svg', '.avif'}: kind = 'image'
                        elif ext in ('.mp3','.flac','.wav','.ogg','.m4a','.opus'): kind = 'music'
                        elif ext in ('.mp4','.mkv','.webm','.mov','.avi'): kind = 'video'
                        elif ext in ('.zip','.gz','.xz','.zst','.7z','.rar','.tar'): kind = 'archive'
                        elif text_eligible(path, entry.name): kind = 'text'
                        elif document_eligible(path, entry.name): kind = 'pdf' if ext == '.pdf' else 'document' 
                    item = {"name": name, "kind": kind}
                    if regular or stat.S_ISDIR(info.st_mode):
                        # Display names are sanitized; preserve the real raw basename for an explicit open.
                        item["openKey"] = base64.urlsafe_b64encode(os.fsencode(entry.name)).decode('ascii')
                    if regular:
                        item["size"] = info.st_size
                        if ext in IMAGE_EXTENSIONS and info.st_size <= MAX_IMAGE_BYTES:
                            item["thumbnailKey"] = base64.urlsafe_b64encode(os.fsencode(entry.name)).decode('ascii')
                        elif document_eligible(path, entry.name) and info.st_size <= MAX_DOCUMENT_BYTES:
                            key_name = "thumbnailKey" if ext == '.pdf' else "textKey"
                            item[key_name] = base64.urlsafe_b64encode(os.fsencode(entry.name)).decode('ascii')
                        elif text_eligible(path, entry.name):
                            item["textKey"] = base64.urlsafe_b64encode(os.fsencode(entry.name)).decode('ascii')
                    entries.append(item)
        finally:
            os.close(fd)
    except (OSError, ValueError):
        return {"entries": [], "truncated": False, "error": True}
    entries.sort(key=lambda e: (e['kind'] != 'folder', e['name'].casefold()))
    return {"entries": entries[:MAX_PREVIEW], "truncated": truncated or len(entries) > MAX_PREVIEW, "error": False}


def thumbnail(path, key):
    """No executable, archive, SVG, audio, link, recursive scan or external fetch."""
    try:
        name = base64.b64decode(key, altchars=b'-_', validate=True)
        if not name or name.startswith(b'.') or b'/' in name or b'\x00' in name:
            return {}
        ext = Path(os.fsdecode(name)).suffix.lower()
        if ext == '.pdf':
            return pdf_preview(path, name)
        if ext not in IMAGE_EXTENSIONS:
            return {}
        fd = open_dir(path)
        try:
            file_fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=fd)
            with os.fdopen(file_fd, 'rb') as stream:
                info = os.fstat(stream.fileno())
                if not stat.S_ISREG(info.st_mode) or info.st_size > MAX_IMAGE_BYTES:
                    return {}
                # Read only this bounded regular file; no extension-based external handlers.
                payload = stream.read(MAX_IMAGE_BYTES + 1)
                if len(payload) > MAX_IMAGE_BYTES:
                    return {}
                from PIL import Image, ImageOps
                Image.MAX_IMAGE_PIXELS = MAX_IMAGE_PIXELS
                with warnings.catch_warnings():
                    warnings.simplefilter('error', Image.DecompressionBombWarning)
                    with Image.open(io.BytesIO(payload), formats=['PNG', 'JPEG', 'GIF', 'WEBP']) as image:
                        width, height = image.size
                        if width * height > MAX_IMAGE_PIXELS:
                            return {}
                        image.thumbnail((320, 320))
                        image = ImageOps.exif_transpose(image).convert('RGBA')
                        out = io.BytesIO()
                        image.save(out, format='PNG')
                        return {"source": "data:image/png;base64," + base64.b64encode(out.getvalue()).decode('ascii'),
                                "width": width, "height": height}
        finally:
            os.close(fd)
    except Exception:
        return {}




def bounded_document(path, name):
    """Read only one regular document using a no-symlink directory fd and hard byte cap."""
    fd = open_dir(path)
    try:
        file_fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=fd)
        with os.fdopen(file_fd, 'rb') as stream:
            info = os.fstat(stream.fileno())
            if not stat.S_ISREG(info.st_mode) or info.st_size > MAX_DOCUMENT_BYTES:
                return None
            payload = stream.read(MAX_DOCUMENT_BYTES + 1)
            return payload if len(payload) <= MAX_DOCUMENT_BYTES else None
    finally:
        os.close(fd)


def pdf_preview(path, name):
    """Render only page one in a fail-closed, network-less sandbox with no user paths."""
    if not document_eligible(path, os.fsdecode(name)):
        return {}
    payload = bounded_document(path, name)
    if not payload or not payload.startswith(b'%PDF-'):
        return {}
    # Only the PDF bytes (stdin), installed read-only runtime/fonts and empty
    # temporary dirs are available. No home, mount paths, daemon sockets or network.
    command = [
        '/usr/bin/bwrap', '--unshare-all', '--die-with-parent', '--new-session',
        '--ro-bind', '/usr', '/usr', '--ro-bind', '/etc/fonts', '/etc/fonts',
        '--ro-bind', '/etc/ld.so.cache', '/etc/ld.so.cache',
        '--symlink', 'usr/lib', '/lib', '--symlink', 'usr/lib', '/lib64',
        '--dev', '/dev', '--proc', '/proc', '--tmpfs', '/tmp', '--clearenv',
        '--setenv', 'HOME', '/tmp', '--setenv', 'XDG_CACHE_HOME', '/tmp',
        '--setenv', 'PATH', '/usr/bin', '--chdir', '/tmp', '--',
        '/usr/bin/prlimit', '--as=536870912', '--cpu=2', '--',
        '/usr/bin/pdftoppm', '-f', '1', '-l', '1', '-singlefile',
        '-scale-to', '640', '-hide-annotations', '-png', '-'
    ]
    try:
        result = subprocess.run(command, input=payload, stdout=subprocess.PIPE,
                                stderr=subprocess.DEVNULL, timeout=1.6, check=False)
        if result.returncode or not result.stdout.startswith(b'\x89PNG\r\n\x1a\n') or len(result.stdout) > 2*1024*1024:
            return {}
        return {"source": "data:image/png;base64," + base64.b64encode(result.stdout).decode('ascii'),
                "page": 1}
    except (OSError, subprocess.SubprocessError):
        return {}


def bounded_excerpt(value, truncated=False):
    value = value.replace('\r\n', '\n').replace('\r', '\n')
    value = ''.join(c if c in '\n\t' or unicodedata.category(c) not in ('Cc','Cf','Cs') else '\ufffd' for c in value)
    lines = value.split('\n')
    truncated = truncated or len(lines) > MAX_TEXT_LINES or any(len(line) > MAX_TEXT_LINE_LENGTH for line in lines[:MAX_TEXT_LINES])
    excerpt = '\n'.join(line[:MAX_TEXT_LINE_LENGTH] for line in lines[:MAX_TEXT_LINES])
    if len(excerpt) > MAX_TEXT_BYTES:
        excerpt = excerpt[:MAX_TEXT_BYTES]
        truncated = True
    return {"text": excerpt, "truncated": truncated}


def docx_preview(path, name):
    """Read only word/document.xml; never extract the zip or resolve relationships."""
    if not document_eligible(path, os.fsdecode(name)):
        return {}
    payload = bounded_document(path, name)
    if not payload:
        return {}
    try:
        with zipfile.ZipFile(io.BytesIO(payload)) as archive:
            members = archive.infolist()
            if len(members) > 2048:
                return {}
            # Never open macros, embeddings, images, relationship targets or other members.
            if sum(item.filename == 'word/document.xml' for item in members) != 1:
                return {}
            info = archive.getinfo('word/document.xml')
            if info.file_size > MAX_DOCX_XML_BYTES:
                return {}
            with archive.open(info) as member:
                raw = member.read(MAX_DOCX_XML_BYTES + 1)
            if len(raw) > MAX_DOCX_XML_BYTES:
                return {}
        xml = raw.decode('utf-8-sig')
        # Reject DTDs/entities altogether rather than relying on parser settings.
        if '<!DOCTYPE' in xml.upper() or '<!ENTITY' in xml.upper():
            return {}
        root = ET.fromstring(xml)
        w = '{http://schemas.openxmlformats.org/wordprocessingml/2006/main}'
        body = root.find(w+'body')
        if body is None:
            return {}
        paragraphs = []
        truncated = False
        for para in body.iter(w+'p'):
            if len(paragraphs) >= MAX_TEXT_LINES:
                truncated = True
                break
            runs = []
            remaining = MAX_TEXT_LINE_LENGTH + 1
            for node in para.iter():
                snippet = (node.text or '') if node.tag == w+'t' else '\t' if node.tag == w+'tab' else '\n' if node.tag == w+'br' else ''
                if snippet:
                    runs.append(snippet[:remaining])
                    remaining -= len(snippet[:remaining])
                    if remaining <= 0:
                        truncated = True
                        break
            paragraphs.append(''.join(runs))
        return bounded_excerpt('\n'.join(paragraphs), truncated)
    except (OSError, RuntimeError, ValueError, UnicodeError, ET.ParseError, zipfile.BadZipFile, KeyError):
        return {}


def text_preview(path, key):
    """Return only a bounded UTF-8 excerpt; no HTML/Markdown interpretation or execution."""
    try:
        name = base64.b64decode(key, altchars=b'-_', validate=True)
        if Path(os.fsdecode(name)).suffix.lower() == '.docx':
            return docx_preview(path, name)
        if not text_eligible(path, os.fsdecode(name)):
            return {}
        fd = open_dir(path)
        try:
            file_fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=fd)
            with os.fdopen(file_fd, 'rb') as stream:
                info = os.fstat(stream.fileno())
                if not stat.S_ISREG(info.st_mode):
                    return {}
                payload = stream.read(MAX_TEXT_BYTES + 1)
                truncated = len(payload) > MAX_TEXT_BYTES or info.st_size > MAX_TEXT_BYTES
                payload = payload[:MAX_TEXT_BYTES]
                if b'\0' in payload:
                    return {}
                # A cut UTF-8 multibyte sequence at the artificial byte cap
                # is harmless; invalid bytes elsewhere identify a non-text file.
                try:
                    value = payload.decode('utf-8-sig')
                except UnicodeDecodeError as err:
                    if not truncated or err.reason != 'unexpected end of data' or err.end != len(payload):
                        return {}
                    value = payload[:err.start].decode('utf-8-sig')
                return bounded_excerpt(value, truncated)
        finally:
            os.close(fd)
    except (OSError, ValueError, UnicodeError):
        return {}



def manager_command(path, reveal=False):
    """Use a native file manager, otherwise open only the parent directory for a reveal."""
    for manager in ('/usr/bin/nautilus', '/usr/bin/dolphin'):
        if os.access(manager, os.X_OK):
            return [manager, '--select', path] if reveal else [manager, path]
    return ['/usr/bin/xdg-open', os.path.dirname(path) if reveal else path]


def text_editor_command(path):
    # Explicit known viewer/editor, never an interpreter or user-provided shell.
    for editor in ('/usr/bin/mousepad', '/usr/bin/gnome-text-editor', '/usr/bin/kate',
                   '/usr/bin/gedit', '/usr/bin/xed', '/usr/bin/kwrite', '/usr/bin/pluma'):
        if os.access(editor, os.X_OK):
            return [editor, path]
    return manager_command(path, reveal=True)


def open_command(path, key=None):
    """Build an argv vector, never a shell command. No hidden, link or special targets."""
    try:
        fd = open_dir(path)
        try:
            if key is None:
                return manager_command(os.path.normpath(path))
            name = base64.b64decode(key, altchars=b'-_', validate=True)
            if not name or name.startswith(b'.') or b'/' in name or b'\0' in name:
                return None
            info = os.stat(name, dir_fd=fd, follow_symlinks=False)
            absolute = os.path.join(path, os.fsdecode(name))
            if stat.S_ISDIR(info.st_mode):
                return manager_command(absolute)
            if not stat.S_ISREG(info.st_mode):
                return None
            # Explicit activation opens normal files via the default MIME handler.
            # Executables/desktop launchers are revealed, not run by Storage.
            extension = Path(absolute).suffix.lower()
            if extension in TEXT_EXTENSIONS | SCRIPT_EXTENSIONS:
                return text_editor_command(absolute)
            if info.st_mode & 0o111 or extension in {'.desktop', '.appimage', '.exe', '.com'}:
                return manager_command(absolute, reveal=True)
            return ['/usr/bin/xdg-open', absolute]
        finally:
            os.close(fd)
    except (OSError, ValueError, UnicodeError):
        return None


def activate(path, key=None):
    command = open_command(path, key)
    if not command:
        return 2
    try:
        os.execv(command[0], command)
    except OSError:
        return 2


if __name__ == '__main__':
    if len(sys.argv) == 3 and sys.argv[1] == '--open-place':
        raise SystemExit(activate(sys.argv[2]))
    elif len(sys.argv) == 4 and sys.argv[1] == '--open-entry':
        raise SystemExit(activate(sys.argv[2], sys.argv[3]))
    elif len(sys.argv) == 3:
        result = preview(sys.argv[1])
        result['token'] = int(sys.argv[2])
    elif len(sys.argv) == 5 and sys.argv[1] == '--thumbnail':
        result = thumbnail(sys.argv[2], sys.argv[3])
        result['token'] = int(sys.argv[4])
    elif len(sys.argv) == 5 and sys.argv[1] == '--text':
        result = text_preview(sys.argv[2], sys.argv[3])
        result['token'] = int(sys.argv[4])
    else:
        raise SystemExit(2)
    print(json.dumps(result, ensure_ascii=True))
