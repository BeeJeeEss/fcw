#!/usr/bin/env python3
# Copyright 2026 Borys Strzeboński, Konrad Sawina
"""Pobiera archiwa Open ACC 5.0.0 z repozytorium JRC."""

import argparse
from dataclasses import dataclass
import hashlib
import http.client
import json
from pathlib import Path
import sys
import tempfile
from typing import BinaryIO
from urllib.parse import quote
from urllib.request import urlopen


_RECORD_URL = "https://research-data.ec.europa.eu/api/records/6d3ph-ha394"
_VERSION = "5.0.0"
_REPO = Path(__file__).resolve().parents[2]
_DEFAULT_OUTPUT = _REPO.parent / "fcw_data" / "open_acc"
_TIMEOUT_S = 60
_BLOCK_SIZE = 1024 * 1024


@dataclass(frozen=True)
class Archive:
    """Rozmiar i suma kontrolna publikowane przez JRC."""

    name: str
    size: int
    checksum: str | None

    @property
    def url(self) -> str:
        return f"{_RECORD_URL}/files/{quote(self.name, safe='')}/content"


def _read_catalog() -> dict[str, Archive]:
    with urlopen(_RECORD_URL, timeout=_TIMEOUT_S) as response:
        record = json.load(response)
    if record["metadata"]["version"] != _VERSION:
        raise ValueError(f"Oczekiwano rekordu Open ACC {_VERSION}.")

    archives = {}
    for name, entry in sorted(record["files"]["entries"].items()):
        if Path(name).name != name or not name.endswith(".zip"):
            raise ValueError(f"Nieoczekiwana nazwa archiwum: {name!r}")
        archives[name] = Archive(name, entry["size"], entry.get("checksum"))

    listed_bytes = sum(archive.size for archive in archives.values())
    if not archives or listed_bytes != record["files"]["total_bytes"]:
        raise ValueError("Niespójna lista plików w katalogu JRC.")
    return archives


def _verify(
    stream: BinaryIO, archive: Archive, output: BinaryIO | None = None,
) -> None:
    """Sprawdza rozmiar i sumę kontrolną, opcjonalnie zapisując dane."""
    digest = None
    expected_hash = ""
    if archive.checksum:
        algorithm, expected_hash = archive.checksum.split(":", 1)
        digest = hashlib.new(algorithm, usedforsecurity=False)

    size = 0
    while block := stream.read(_BLOCK_SIZE):
        size += len(block)
        if size > archive.size:
            raise ValueError(f"{archive.name}: za dużo danych względem katalogu JRC")
        if digest is not None:
            digest.update(block)
        if output is not None:
            output.write(block)
    if size != archive.size:
        raise ValueError(f"{archive.name}: rozmiar inny niż {archive.size} B")
    if digest is not None and digest.hexdigest() != expected_hash.lower():
        raise ValueError(f"{archive.name}: suma kontrolna inna niż w JRC")


def _download(archive: Archive, directory: Path) -> None:
    """Zapisuje tylko pobranie zweryfikowane przed zmianą nazwy pliku."""
    target = directory / archive.name
    verification = archive.checksum or "zgodny rozmiar"
    if target.is_file() and not target.is_symlink():
        try:
            with target.open("rb") as stream:
                _verify(stream, archive)
        except ValueError as error:
            print(f"{error}. Pobieram ponownie.", file=sys.stderr, flush=True)
        else:
            print(f"Już jest {archive.name} ({archive.size} B, {verification})")
            return

    print(f"Pobieram {archive.name} ({archive.size} B) …", flush=True)
    with tempfile.TemporaryDirectory(dir=directory) as staging:
        completed = Path(staging) / archive.name
        with urlopen(archive.url, timeout=_TIMEOUT_S) as response:
            with completed.open("wb") as stream:
                _verify(response, archive, stream)
        completed.replace(target)
    print(f"Pobrano {archive.name} ({archive.size} B, {verification})", flush=True)


def main() -> int:
    """Obsługuje podgląd rozmiarów i pobieranie wybranych archiwów."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--output-dir", type=Path, default=_DEFAULT_OUTPUT,
        help="katalog docelowy poza repozytorium (domyślnie: %(default)s)",
    )
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--list", action="store_true", help="pokaż pliki i rozmiary")
    mode.add_argument("--all", action="store_true", help="pobierz wszystkie pliki")
    mode.add_argument(
        "--file", action="append", metavar="NAZWA.zip",
        help="pobierz archiwum z listy (opcję można powtórzyć)",
    )
    args = parser.parse_args()

    try:
        archives = _read_catalog()
        if args.list:
            for archive in archives.values():
                print(f"{archive.name}\t{archive.size} B\t"
                      f"{archive.checksum or 'brak sumy kontrolnej'}")
            total = sum(archive.size for archive in archives.values())
            print(f"Open ACC {_VERSION}, razem: {total} B")
            return 0

        selected = archives if args.all else dict.fromkeys(args.file)
        unknown = selected.keys() - archives.keys()
        if unknown:
            parser.error(f"nieznane archiwa: {', '.join(sorted(unknown))}. Użyj --list.")

        directory = args.output_dir.expanduser().resolve()
        if directory.is_relative_to(_REPO):
            parser.error("katalog docelowy musi być poza repozytorium FCW")
        directory.mkdir(parents=True, exist_ok=True)
        for name in selected:
            _download(archives[name], directory)
    except (OSError, ValueError, KeyError, http.client.HTTPException) as error:
        print(f"Błąd Open ACC: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
