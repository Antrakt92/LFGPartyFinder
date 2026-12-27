"""Build and verify the installable LFG Party Finder ZIP."""

import argparse
from io import BytesIO
import os
import re
import stat
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import BadZipFile, ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
ADDON = "PartyFinderForever"
CURSEFORGE_PROJECT = "1806423"
TOC = f"{ADDON}.toc"
RUNTIME = ("Data.lua", "Locales.lua", "Appearance.lua", "Finder.lua", "ListingForm.lua", "Window.lua")
FILES = (TOC, *RUNTIME, "CHANGELOG.md", "LICENSE")
TOC_HEADER = re.compile(r"\s*##\s*(?:Version|Interface)\s*:", re.IGNORECASE | re.ASCII)
VERSION = r"(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}"
HEADING = r" {0,3}##[ \t]+"
RELEASE_VERSION = re.compile(rf"{HEADING}({VERSION})[ \t]+-[ \t]+")
FENCE = re.compile(r" {0,3}(`{3,}|~{3,})(.*)")
RAW_HTML = re.compile(r" {0,3}<(pre|script|style|textarea)(?=[ \t>]|$)", re.IGNORECASE | re.ASCII)
HTML_BLOCK_START = re.compile(r" {0,3}(<!--|<\?|<!\[CDATA\[)")
HTML_BLOCK_ENDS = {"<!--": "-->", "<?": "?>", "<![CDATA[": "]]>"}
HTML_DECLARATION = re.compile(r" {0,3}<![A-Za-z]")


def release_headings(markdown):
    """Find changelog headings outside top-level fences and raw text blocks."""
    fence = None
    html_end = None
    for line in re.finditer(r"^.*$", markdown, re.MULTILINE):
        body = line[0]
        marker = FENCE.fullmatch(body)
        if fence:
            if (
                marker and marker[1][0] == fence[0]
                and len(marker[1]) >= len(fence) and not marker[2].strip(" \t")
            ):
                fence = None
            continue
        if html_end is None:
            raw = RAW_HTML.match(body)
            block = HTML_BLOCK_START.match(body)
            if raw:
                html_end = f"</{raw[1].lower()}>"
            elif block:
                html_end = HTML_BLOCK_ENDS[block[1]]
            elif HTML_DECLARATION.match(body):
                html_end = ">"
        if html_end is not None:
            if html_end in body.lower():
                html_end = None
        elif marker and (marker[1][0] == "~" or "`" not in marker[2]):
            fence = marker[1]
        elif re.match(HEADING, body):
            yield line


def starts_release_section(markdown, heading):
    # A blank separator ends HTML blocks that otherwise consume the heading.
    start = heading.start()
    return start == 0 or re.search(r"(?:^|\n)[ \t]*\n\Z", markdown[:start]) is not None


def verify_archive(archive, payload):
    with ZipFile(archive) as zipped:
        expected = {f"{ADDON}/{name}": data for name, data in payload.items()}
        entries = zipped.infolist()
        names = [entry.orig_filename for entry in entries]
        if len(names) != len(expected) or set(names) != expected.keys():
            raise ValueError("archive inventory does not match the addon source")
        for entry in entries:
            unix_type = stat.S_IFMT(entry.external_attr >> 16) if entry.create_system == 3 else 0
            if entry.external_attr & 0x10 or unix_type not in (0, stat.S_IFREG):
                raise ValueError(f"{entry.orig_filename} is not a regular file")
        for name, data in expected.items():
            if zipped.read(name) != data:
                raise ValueError(f"{name} does not match the addon source")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=ROOT / "dist")
    parser.add_argument("--verify-archive", type=Path, help="verify an existing ZIP against this checkout")
    parser.add_argument("--previous-changelog", type=Path, help="changelog from the previous release tag")
    args = parser.parse_args()

    # All packaged files are text. Match Git's LF checkout before validation
    # so a Windows working copy produces the same bytes as a tagged tree.
    payload = {name: (ROOT / name).read_bytes().replace(b"\r\n", b"\n") for name in FILES}
    toc = payload[TOC].decode("utf-8-sig").replace("\r", "\n")
    toc_lines = toc.splitlines()
    # Count loose spellings to catch conflicting declarations. The publisher
    # recognizes only the exact header names, capitalization and colon placement.
    headers = sum(1 for line in toc_lines if TOC_HEADER.match(line))
    version_header = re.search(rf"^## Version:[ \t]*({VERSION})[ \t]*$", toc, re.MULTILINE)
    interface_header = re.search(r"^## Interface:[ \t]*16001[ \t]*$", toc, re.MULTILINE)
    if headers != 2 or not version_header or not interface_header:
        parser.error("TOC must declare exactly one release version and Forever interface")
    version = version_header[1]
    project_ids = re.findall(r"^## X-Curse-Project-ID:[ \t]*(\S+)[ \t]*$", toc, re.MULTILINE)
    if project_ids and project_ids != [CURSEFORGE_PROJECT]:
        parser.error("TOC CurseForge project must match LFG Party Finder")
    entries = (line.strip() for line in toc_lines)
    if tuple(entry for entry in entries if entry and not entry.startswith("#")) != RUNTIME:
        parser.error("TOC file inventory or load order does not match the package")
    changelog = payload["CHANGELOG.md"].decode("utf-8-sig").replace("\r", "\n")
    if not changelog.lstrip().startswith("# "):
        parser.error("changelog must start with a title")
    # The publisher scans raw lines, including any examples before the first release.
    published = re.search(rf"^##[ \t]+v?({VERSION})(?=[ \t]|$)", changelog, re.MULTILINE)
    headings = list(release_headings(changelog))
    if (
        not published or published[1] != version
        or not headings or not headings[0][0].startswith(f"## {version} - ")
        or not starts_release_section(changelog, headings[0])
    ):
        parser.error("latest changelog version must match the TOC")
    history_versions = [match[1] for line in headings if (match := RELEASE_VERSION.match(line[0]))]
    if len(history_versions) != len(set(history_versions)):
        parser.error("changelog contains a duplicate release version")
    if args.previous_changelog:
        previous = args.previous_changelog.read_text(encoding="utf-8")
        first_release = next(release_headings(previous), None)
        if first_release is None:
            parser.error("previous changelog has no release heading")
        history = previous[first_release.start():].rstrip()
        current = changelog.rstrip()
        history_start = len(current) - len(history)
        if not current.endswith(history) or not any(
            line.start() == history_start and starts_release_section(changelog, line) for line in headings
        ):
            parser.error("changelog must retain the previous release history")

    if args.verify_archive:
        try:
            verify_archive(args.verify_archive, payload)
        except (BadZipFile, OSError, ValueError, RuntimeError) as error:
            parser.error(str(error))
        print(f"Verified {args.verify_archive} against addon source")
        return

    args.out.mkdir(parents=True, exist_ok=True)
    archive = args.out / f"LFGPartyFinder-{version}.zip"
    output = BytesIO()
    with ZipFile(output, "w") as zipped:
        for name, data in payload.items():
            zipped.writestr(ZipInfo(f"{ADDON}/{name}"), data, compress_type=ZIP_DEFLATED, compresslevel=9)
    verify_archive(output, payload)
    contents = output.getvalue()
    with TemporaryDirectory(prefix=".package-", dir=args.out) as temporary:
        staged = Path(temporary) / archive.name
        with staged.open("xb") as destination:
            destination.write(contents)
        try:
            # Publish a complete file without replacing an existing version.
            if os.name == "nt":
                staged.rename(archive)
            else:
                os.link(staged, archive)
        except FileExistsError:
            if archive.read_bytes() != contents:
                parser.error(f"{archive} already exists with different contents. Use a separate --out directory.")
    print(archive)


if __name__ == "__main__":
    main()
