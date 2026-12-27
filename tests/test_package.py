import re
import runpy
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest
from io import BytesIO, StringIO
from pathlib import Path
from unittest.mock import patch
from zipfile import ZipFile, ZipInfo


ROOT = Path(__file__).resolve().parents[1]


class PackageTests(unittest.TestCase):
    def run_package_with_changes(self, change):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory)
            (source / "scripts").mkdir()
            for name in ("PartyFinderForever.toc", "Data.lua", "Locales.lua", "Appearance.lua", "Finder.lua", "ListingForm.lua", "Window.lua", "LICENSE",
                         "CHANGELOG.md", "scripts/package.py"):
                shutil.copyfile(ROOT / name, source / name)
            args = change(source) or []
            result = subprocess.run([sys.executable, str(source / "scripts/package.py"), *args], capture_output=True, text=True)
            return result, any(source.glob("dist/*.zip"))

    def assert_rejects_package(self, change, message):
        result, packed = self.run_package_with_changes(change)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(message, result.stderr)
        self.assertFalse(packed)

    def assert_rejects_toc(self, extra, message):
        def append_toc(source):
            with (source / "PartyFinderForever.toc").open("a", encoding="utf-8") as toc:
                toc.write(extra)

        self.assert_rejects_package(append_toc, message)

    def test_rejects_unpackaged_toc_entry(self):
        self.assert_rejects_toc("\nExtra.xml\n", "TOC file inventory")

    def test_package_builds_without_bundled_font_assets(self):
        result, packed = self.run_package_with_changes(lambda _: None)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(packed)

    def test_windows_checkout_produces_the_same_archive(self):
        def compare_builds(source):
            script = source / "scripts/package.py"
            for newline, folder in ((b"\n", "lf"), (b"\r\n", "crlf")):
                for path in source.iterdir():
                    if path.is_file():
                        path.write_bytes(path.read_bytes().replace(b"\r\n", b"\n").replace(b"\n", newline))
                subprocess.run([sys.executable, str(script), "--out", folder], cwd=source, check=True, capture_output=True)
            lf, = (source / "lf").glob("*.zip")
            windows, = (source / "crlf").glob("*.zip")
            self.assertTrue(lf.read_bytes() == windows.read_bytes(), "checkout line endings changed the ZIP")
            return ["--verify-archive", str(lf)]

        result, _ = self.run_package_with_changes(compare_builds)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_rejects_conflicting_toc_metadata(self):
        for extra in ("## Version: invalid", "## Version: 9.9.9", "## Interface: 99999",
                      " ## version : 9.9.9", "##INTERFACE: 16001"):
            with self.subTest(extra=extra):
                self.assert_rejects_toc(f"\n{extra}\n", "TOC must declare")

    def test_requires_toc_headers_recognized_by_the_publisher(self):
        for original, changed in (("## Version:", "## version:"), ("## Interface:", "## Interface :")):
            with self.subTest(header=changed):
                def rewrite_header(source):
                    toc = source / "PartyFinderForever.toc"
                    contents = toc.read_text(encoding="utf-8")
                    toc.write_text(contents.replace(original, changed, 1), encoding="utf-8")

                self.assert_rejects_package(rewrite_header, "TOC must declare")

    def test_optional_project_id_must_match_curseforge(self):
        self.assert_rejects_toc("\n## X-Curse-Project-ID: 12345\n", "CurseForge project")
        project = "## X-Curse-Project-ID: 1806423\n"
        self.assert_rejects_toc("\n" + project * 2, "CurseForge project")

    def test_accepts_expected_project_id_and_tabs_in_toc_values(self):
        def add_project_id(source):
            toc = source / "PartyFinderForever.toc"
            contents = toc.read_text(encoding="utf-8-sig")
            contents = re.sub(r"^## X-Curse-Project-ID:.*\n", "", contents, flags=re.MULTILINE)
            contents = contents.replace("## Version: ", "## Version:\t").replace("## Interface: ", "## Interface:\t")
            toc.write_text("## X-Curse-Project-ID:\t1806423\n" + contents, encoding="utf-8-sig")

        result, packed = self.run_package_with_changes(add_project_id)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(packed)

    def test_changelog_title_and_first_version_must_match_the_publisher(self):
        for prefix, message in (
            ("", "changelog must start with a title"),
            ("# Changelog\n\n```\n## v99.0.0 - example\n```\n\n", "latest changelog version must match"),
        ):
            with self.subTest(prefix=prefix):
                def change_introduction(source):
                    changelog = source / "CHANGELOG.md"
                    contents = changelog.read_text(encoding="utf-8")
                    changelog.write_text(prefix + contents[contents.index("## "):], encoding="utf-8")

                self.assert_rejects_package(change_introduction, message)

    def test_rejects_zero_padded_version_even_when_changelog_agrees(self):
        def set_version(source):
            toc = source / "PartyFinderForever.toc"
            contents = toc.read_text(encoding="utf-8")
            version = re.search(r"^## Version: (\S+)$", contents, re.MULTILINE)[1]
            toc.write_text(contents.replace(f"## Version: {version}", f"## Version: 0{version}"), encoding="utf-8")
            changelog = source / "CHANGELOG.md"
            contents = changelog.read_text(encoding="utf-8")
            changelog.write_text(contents.replace(f"## {version} - ", f"## 0{version} - ", 1), encoding="utf-8")

        self.assert_rejects_package(set_version, "TOC must declare")

    def test_rejects_truncated_release_history(self):
        def truncate_history(source):
            changelog = source / "CHANGELOG.md"
            sections = re.split(r"(?m)(?=^## )", changelog.read_text(encoding="utf-8"))
            previous = source / "previous.md"
            previous.write_text(sections[0] + "".join(sections[2:]), encoding="utf-8")
            changelog.write_text("".join(sections[:-1]), encoding="utf-8")
            return ["--previous-changelog", str(previous)]

        self.assert_rejects_package(truncate_history, "must retain the previous release history")

    def test_rejects_duplicate_release_heading_even_with_full_history(self):
        for prefix in ("## ", "   ## ", "##\t"):
            with self.subTest(prefix=prefix):
                def duplicate_release(source):
                    changelog = source / "CHANGELOG.md"
                    contents = changelog.read_text(encoding="utf-8")
                    previous = source / "previous.md"
                    first_release = contents.index("## ")
                    heading_end = contents.index("\n", first_release)
                    previous_release = contents.index("\n## ", heading_end) + 1
                    previous.write_text(contents[:first_release] + contents[previous_release:], encoding="utf-8")
                    duplicate = contents[first_release:heading_end].replace("## ", prefix, 1)
                    changelog.write_text(contents[:previous_release] + duplicate + "\n\n" + contents[previous_release:],
                                         encoding="utf-8")
                    return ["--previous-changelog", str(previous)]

                self.assert_rejects_package(duplicate_release, "duplicate release version")

    def test_rejects_history_that_starts_inside_a_line(self):
        def flatten_previous_heading(source):
            changelog = source / "CHANGELOG.md"
            sections = re.split(r"(?m)(?=^## )", changelog.read_text(encoding="utf-8"))
            previous = source / "previous.md"
            previous.write_text(sections[0] + "".join(sections[2:]), encoding="utf-8")
            changelog.write_text("".join(sections[:2]) + "- Archived: " + "".join(sections[2:]), encoding="utf-8")
            return ["--previous-changelog", str(previous)]

        self.assert_rejects_package(flatten_previous_heading, "must retain the previous release history")

    def test_rejects_release_history_hidden_in_markdown_blocks(self):
        for marker in ("   ````markdown\n```", "~~~text", "<!--", '   <PRE class="archive">', "<![CDATA[",
                       "<!DOCTYPE test\n", "<div>", "<custom-element>"):
            with self.subTest(marker=marker):
                def hide_history(source):
                    changelog = source / "CHANGELOG.md"
                    sections = re.split(r"(?m)(?=^## )", changelog.read_text(encoding="utf-8"))
                    previous = source / "previous.md"
                    history = "".join(sections[2:])
                    previous.write_text(sections[0] + history, encoding="utf-8")
                    changelog.write_text("".join(sections[:2]) + marker + "\n" + history, encoding="utf-8")
                    return ["--previous-changelog", str(previous)]

                self.assert_rejects_package(hide_history, "must retain the previous release history")

    def test_closed_raw_block_does_not_hide_following_history(self):
        def add_literal_example(source):
            changelog = source / "CHANGELOG.md"
            sections = re.split(r"(?m)(?=^## )", changelog.read_text(encoding="utf-8"))
            previous = source / "previous.md"
            history = "".join(sections[2:])
            previous.write_text(sections[0] + history, encoding="utf-8")
            example = sections[1].splitlines()[0]
            changelog.write_text("".join(sections[:2]) + f"<pre>\n{example}\n</PRE>\n<div></div>\n \t\n" + history,
                                 encoding="utf-8")
            return ["--previous-changelog", str(previous)]

        result, packed = self.run_package_with_changes(add_literal_example)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(packed)

    def test_rejects_current_version_heading_inside_html_block(self):
        def hide_current_heading(source):
            changelog = source / "CHANGELOG.md"
            contents = changelog.read_text(encoding="utf-8")
            changelog.write_text(contents.replace("\n## ", "\n<div>\n## ", 1), encoding="utf-8")

        self.assert_rejects_package(hide_current_heading, "latest changelog version must match")

    def test_archive_uses_the_metadata_bytes_that_were_validated(self):
        script = ROOT / "scripts/package.py"
        original_open = Path.open
        metadata = {ROOT / name: (ROOT / name).read_bytes() for name in ("PartyFinderForever.toc", "CHANGELOG.md")}
        opened = set()

        def changing_metadata(path, mode="r", *args, **kwargs):
            if path not in metadata:
                return original_open(path, mode, *args, **kwargs)
            data = b"Changed after validation\n" if path in opened else metadata[path]
            opened.add(path)
            return BytesIO(data) if mode == "rb" else StringIO(data.decode("utf-8"))

        with tempfile.TemporaryDirectory() as directory:
            with patch.object(sys, "argv", [str(script), "--out", directory]), patch.object(Path, "open", changing_metadata):
                runpy.run_path(str(script), run_name="__main__")
            archive, = Path(directory).glob("*.zip")
            with ZipFile(archive) as zipped:
                for path, expected in metadata.items():
                    self.assertEqual(zipped.read(f"PartyFinderForever/{path.name}"), expected.replace(b"\r\n", b"\n"))

    def test_preserves_existing_versioned_archive(self):
        toc = (ROOT / "PartyFinderForever.toc").read_text(encoding="utf-8")
        version = re.search(r"^## Version: (\S+)$", toc, re.MULTILINE)[1]
        with tempfile.TemporaryDirectory() as directory:
            archive = Path(directory) / f"LFGPartyFinder-{version}.zip"
            command = [sys.executable, str(ROOT / "scripts/package.py"), "--out", directory]
            subprocess.run(command, check=True, capture_output=True)
            first_build = archive.read_bytes()

            subprocess.run(command, check=True, capture_output=True)
            self.assertEqual(archive.read_bytes(), first_build)

            existing_archive = first_build + b"retained build marker"
            archive.write_bytes(existing_archive)
            result = subprocess.run(command, capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(archive.read_bytes(), existing_archive)

    def test_verifies_existing_release_archive_against_source(self):
        script = ROOT / "scripts/package.py"
        with tempfile.TemporaryDirectory() as directory:
            subprocess.run([sys.executable, str(script), "--out", directory], check=True, capture_output=True)
            archive, = Path(directory).glob("*.zip")
            verify = [sys.executable, str(script), "--verify-archive", str(archive)]
            subprocess.run(verify, check=True, capture_output=True)

            with ZipFile(archive) as original:
                entries = {name: original.read(name) for name in original.namelist()}
            finder = "PartyFinderForever/Finder.lua"
            for change, message in (
                ({finder: entries[finder] + b"\n-- Changed after tagging\n"}, "does not match the addon source"),
                ({"PartyFinderForever/Extra.lua": b""}, "inventory does not match"),
            ):
                with self.subTest(message=message):
                    with ZipFile(archive, "w") as changed:
                        for name, data in (entries | change).items():
                            changed.writestr(name, data)
                    result = subprocess.run(verify, capture_output=True, text=True)
                    self.assertNotEqual(result.returncode, 0)
                    self.assertIn(message, result.stderr)

            for system, attrs in ((3, stat.S_IFLNK << 16), (3, stat.S_IFDIR << 16), (0, 0x10)):
                with self.subTest(system=system, attrs=attrs):
                    with ZipFile(archive, "w") as changed:
                        for name, data in entries.items():
                            entry = ZipInfo(name)
                            if name == finder:
                                entry.create_system, entry.external_attr = system, attrs
                            changed.writestr(entry, data)
                    result = subprocess.run(verify, capture_output=True, text=True)
                    self.assertNotEqual(result.returncode, 0)
                    self.assertIn("is not a regular file", result.stderr)

    def test_publishes_archive_only_after_write_finishes(self):
        script = ROOT / "scripts/package.py"
        original_open = Path.open

        with tempfile.TemporaryDirectory() as directory:
            out = Path(directory)
            observed = []

            class ObservedDestination:
                def __init__(self, stream):
                    self.stream = stream

                def __enter__(self):
                    self.stream.__enter__()
                    return self

                def __exit__(self, *args):
                    return self.stream.__exit__(*args)

                def write(self, data):
                    self.stream.write(data[:64])
                    self.stream.flush()
                    observed.append(list(out.glob("*.zip")))
                    self.stream.write(data[64:])

            def observe_write(path, mode="r", *args, **kwargs):
                stream = original_open(path, mode, *args, **kwargs)
                return ObservedDestination(stream) if mode == "xb" else stream

            with patch.object(sys, "argv", [str(script), "--out", directory]), patch.object(Path, "open", observe_write):
                runpy.run_path(str(script), run_name="__main__")

            self.assertEqual(observed, [[]], "the final path must stay absent during partial writes")
            archive, = out.iterdir()
            with ZipFile(archive) as packaged:
                self.assertIsNone(packaged.testzip())
                self.assertFalse(any(name.startswith("PartyFinderForever/fonts/") for name in packaged.namelist()))
                toc = packaged.read("PartyFinderForever/PartyFinderForever.toc").decode("utf-8").splitlines()
                self.assertIn("## OptionalDeps: AntraktFonts", toc)
                self.assertFalse(any(re.match(r"^##\s*(?:Dep\w*|RequiredDeps)\s*:", line, re.I) for line in toc))

    def test_failed_write_does_not_block_retry(self):
        script = ROOT / "scripts/package.py"
        original_open = Path.open

        class FailingDestination:
            def __init__(self, stream):
                self.stream = stream

            def __enter__(self):
                self.stream.__enter__()
                return self

            def __exit__(self, *args):
                return self.stream.__exit__(*args)

            def write(self, data):
                self.stream.write(data[:64])
                raise OSError("simulated write failure")

        def fail_archive_write(path, mode="r", *args, **kwargs):
            stream = original_open(path, mode, *args, **kwargs)
            return FailingDestination(stream) if mode == "xb" else stream

        with tempfile.TemporaryDirectory() as directory:
            with patch.object(sys, "argv", [str(script), "--out", directory]), patch.object(Path, "open", fail_archive_write):
                with self.assertRaisesRegex(OSError, "simulated write failure"):
                    runpy.run_path(str(script), run_name="__main__")
            self.assertFalse(list(Path(directory).glob("*.zip")))
            subprocess.run([sys.executable, str(script), "--out", directory], check=True, capture_output=True)
            self.assertEqual(len(list(Path(directory).glob("*.zip"))), 1)


if __name__ == "__main__":
    unittest.main()
