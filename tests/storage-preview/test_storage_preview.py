"""Synthetic coverage for shallow Storage metadata and bounded raster thumbnails."""
import base64
import io
import importlib.util
import tempfile
import unittest
import zipfile
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[2] / "scripts" / "storage-preview.py"
SPEC = importlib.util.spec_from_file_location("storage_preview", SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class PreviewTests(unittest.TestCase):
    def test_metadata_only_and_sorted(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)
            (path / "Folder").mkdir()
            (path / "Folder" / "secret.txt").touch()
            (path / "z-song.mp3").touch()
            (path / "a-image.png").touch()
            (path / ".hidden").touch()
            (path / "link").symlink_to(path / "Folder", target_is_directory=True)
            result = MODULE.preview(str(path))
            self.assertFalse(result["error"])
            self.assertFalse(result["truncated"])
            self.assertEqual(result["entries"], [
                {"name": "Folder", "kind": "folder", "openKey": "Rm9sZGVy"},
                {"name": "a-image.png", "kind": "image", "size": 0, "thumbnailKey": "YS1pbWFnZS5wbmc=", "openKey": "YS1pbWFnZS5wbmc="},
                {"name": "link", "kind": "link"},
                {"name": "z-song.mp3", "kind": "music", "size": 0, "openKey": "ei1zb25nLm1wMw=="},
            ])

    def test_bounded_scan(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)
            for i in range(300):
                (path / f"{i:04}.txt").touch()
            result = MODULE.preview(str(path))
            self.assertEqual(len(result["entries"]), 40)
            self.assertTrue(result["truncated"])

    def test_invalid_path(self):
        self.assertTrue(MODULE.preview("relative/path")["error"])
        with tempfile.TemporaryDirectory() as temp:
            self.assertTrue(MODULE.preview(str(Path(temp)/"missing"))["error"])

    def test_thumbnail_only_regular_bounded_rasters(self):
        from PIL import Image
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)
            Image.new("RGB", (640, 480), "#8fda52").save(path / "pixel.png")
            (path / "outside.png").symlink_to(path / "pixel.png")
            (path / "not.png").write_text("not a raster")
            (path / "unsafe.svg").write_text("<svg/>")
            result = MODULE.preview(str(path))
            entries = {item["name"]: item for item in result["entries"]}
            self.assertNotIn("thumbnailKey", entries["outside.png"])
            self.assertNotIn("thumbnailKey", entries["unsafe.svg"])
            data = MODULE.thumbnail(str(path), entries["pixel.png"]["thumbnailKey"])
            self.assertEqual((data["width"],data["height"]), (640,480))
            decoded = Image.open(io.BytesIO(base64.b64decode(data["source"].split(",",1)[1])))
            self.assertEqual(decoded.size,(320,240))
            for bad in ["outside.png", "not.png", "../pixel.png", "unsafe.svg", ".hidden.png"]:
                key = base64.urlsafe_b64encode(bad.encode()).decode()
                self.assertEqual(MODULE.thumbnail(str(path),key), {})
            (path/"alias").symlink_to(path, target_is_directory=True)
            self.assertTrue(MODULE.preview(str(path/"alias"))["error"])

    def test_text_preview_plain_bounded_and_refuses_sensitive_names(self):
        def key(name):
            return base64.urlsafe_b64encode(name.encode()).decode()
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)
            (path / "notes.md").write_text("<b>plain</b>\r\nПривет\u202e\x01\ttext", encoding="utf-8")
            (path / "empty.txt").touch()
            (path / "large.log").write_text(("x"*600+"\n")*100)
            (path / "binary.txt").write_bytes(b"hello\0world")
            (path / "invalid.txt").write_bytes(b"hello\xffworld")
            (path / "passwords.txt").write_text("not to preview")
            (path / "credentials.py").write_text("not to preview")
            (path / "settings.json").write_text("not to preview")
            (path / ".hidden.txt").write_text("not to preview")
            (path / "link.txt").symlink_to(path/"notes.md")
            (path / ".hidden").mkdir()
            (path / ".hidden"/"notes.md").write_text("not to preview")
            entries = {item["name"]: item for item in MODULE.preview(temp)["entries"]}
            self.assertEqual(entries["notes.md"]["kind"], "text")
            self.assertEqual(MODULE.text_preview(temp, entries["notes.md"]["textKey"]), {"text":"<b>plain</b>\nПривет\ufffd\ufffd\ttext","truncated":False})
            self.assertEqual(MODULE.text_preview(temp,key("empty.txt")),{"text":"","truncated":False})
            long = MODULE.text_preview(temp, key("large.log"))
            self.assertTrue(long["truncated"])
            self.assertLessEqual(len(long["text"].splitlines()),MODULE.MAX_TEXT_LINES)
            self.assertTrue(all(len(line)<=MODULE.MAX_TEXT_LINE_LENGTH for line in long["text"].splitlines()))
            for name in ["passwords.txt","credentials.py","settings.json","link.txt",".hidden.txt","binary.txt","invalid.txt","../notes.md"]:
                self.assertEqual(MODULE.text_preview(temp,key(name)),{})
            for name in ["passwords.txt","credentials.py","settings.json","link.txt"]:
                self.assertNotIn("textKey", entries[name])
            self.assertEqual(MODULE.text_preview(str(path/".hidden"),key("notes.md")),{})
            (path / "aliased").symlink_to(path, target_is_directory=True)
            self.assertEqual(MODULE.text_preview(str(path/"aliased"),key("notes.md")),{})
    
    def test_docx_python_preview_and_safe_archive_handling(self):
        def key(name):
            return base64.urlsafe_b64encode(name.encode()).decode()
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)
            xml = ('<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
                   '<w:body><w:p><w:r><w:t>Document &amp; text</w:t></w:r></w:p>'
                   '<w:p><w:r><w:t>Next line</w:t><w:tab/><w:t>&lt;plain&gt;</w:t></w:r></w:p>'
                   '</w:body></w:document>')
            with zipfile.ZipFile(path/"example.docx", "w", zipfile.ZIP_DEFLATED) as z:
                z.writestr("word/document.xml", xml)
                z.writestr("word/_rels/document.xml.rels", '<Relationship Target="https://invalid.example/" TargetMode="External"/>')
                z.writestr("word/vbaProject.bin", b"never read")
                z.writestr("../escape.txt", b"never extract")
            with zipfile.ZipFile(path/"bad.docx", "w") as z:
                z.writestr("word/document.xml", '<!DOCTYPE x [<!ENTITY x SYSTEM "file:///etc/passwd">]>'+xml)
            with zipfile.ZipFile(path/"huge.docx", "w", zipfile.ZIP_DEFLATED) as z:
                z.writestr("word/document.xml", "x"*(MODULE.MAX_DOCX_XML_BYTES+1))
            (path/"alias.docx").symlink_to(path/"example.docx")
            (path/"sample.py").write_text('raise RuntimeError("never execute")', encoding='utf-8')
            (path/"token.py").write_text("never preview")
            entries={entry["name"]:entry for entry in MODULE.preview(temp)["entries"]}
            self.assertEqual(entries["example.docx"]["kind"], "document")
            out=MODULE.text_preview(temp, entries["example.docx"]["textKey"])
            self.assertEqual(out,{"text":"Document & text\nNext line\t<plain>","truncated":False})
            self.assertNotIn("textKey", entries["alias.docx"])
            self.assertEqual(MODULE.text_preview(temp,key("alias.docx")),{})
            self.assertEqual(MODULE.text_preview(temp,key("bad.docx")),{})
            self.assertEqual(MODULE.text_preview(temp,key("huge.docx")),{})
            self.assertEqual(entries["sample.py"]["kind"],"text")
            self.assertEqual(MODULE.text_preview(temp,entries["sample.py"]["textKey"])["text"],'raise RuntimeError("never execute")')
            self.assertNotIn("textKey",entries["token.py"])

    def test_pdf_first_page_local_sandbox(self):
        from reportlab.pdfgen import canvas
        from PIL import Image
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)
            c = canvas.Canvas(str(path/"fixture.pdf"), pagesize=(300,500))
            c.drawString(30,400,"Synthetic first page")
            c.showPage()
            c.setPageSize((500,300))
            c.drawString(30,200,"Synthetic second page")
            c.save()
            (path/"alias.pdf").symlink_to(path/"fixture.pdf")
            (path/"broken.pdf").write_bytes(b"not PDF")
            entries={entry["name"]:entry for entry in MODULE.preview(temp)["entries"]}
            self.assertEqual(entries["fixture.pdf"]["kind"],"pdf")
            self.assertNotIn("thumbnailKey",entries["alias.pdf"])
            out=MODULE.thumbnail(temp,entries["fixture.pdf"]["thumbnailKey"])
            self.assertEqual(out.get("page"),1)
            img=Image.open(io.BytesIO(base64.b64decode(out["source"].split(",",1)[1])))
            self.assertGreater(img.height,img.width) # only first, portrait page
            self.assertLessEqual(max(img.size),640)
            self.assertEqual(MODULE.thumbnail(temp,entries["broken.pdf"]["thumbnailKey"]),{})
            self.assertEqual(MODULE.thumbnail(temp,base64.urlsafe_b64encode(b"alias.pdf").decode()),{})

    def test_open_command_argv_and_no_execution(self):
        def key(name):
            return base64.urlsafe_b64encode(name.encode()).decode()
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)
            weird = 'file $HOME; echo "no".pdf'
            (path/weird).touch()
            (path/"Folder").mkdir()
            (path/"sample.py").write_text("raise RuntimeError('must never execute')")
            (path/"sample.py").chmod(0o755)
            (path/"launcher.desktop").write_text("[Desktop Entry]\nExec=false")
            (path/"binary").write_bytes(b"synthetic")
            (path/"binary").chmod(0o755)
            (path/"alias").symlink_to(path/weird)
            (path/".hidden").touch()
            entries = {item["name"]:item for item in MODULE.preview(temp)["entries"]}
            self.assertEqual(MODULE.open_command(temp,entries[weird]["openKey"]), ['/usr/bin/xdg-open',str(path/weird)])
            self.assertEqual(MODULE.open_command(temp,entries["Folder"]["openKey"]), MODULE.manager_command(str(path/"Folder")))
            self.assertEqual(MODULE.open_command(temp), MODULE.manager_command(temp))
            self.assertEqual(MODULE.open_command(temp,key("sample.py")), MODULE.text_editor_command(str(path/"sample.py")))
            self.assertEqual(MODULE.open_command(temp,key("launcher.desktop")), MODULE.manager_command(str(path/"launcher.desktop"),reveal=True))
            self.assertEqual(MODULE.open_command(temp,key("binary")), MODULE.manager_command(str(path/"binary"),reveal=True))
            self.assertNotIn("openKey",entries["alias"])
            for name in ["alias", ".hidden", "../outside", "missing"]:
                self.assertIsNone(MODULE.open_command(temp,key(name)))

    def test_control_characters_are_replaced(self):
        with tempfile.TemporaryDirectory() as temp:
            (Path(temp) / "unsafe\nname").touch()
            result = MODULE.preview(temp)
            self.assertEqual(result["entries"][0]["name"], "unsafe\ufffdname")


if __name__ == "__main__":
    unittest.main()
