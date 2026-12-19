"""Verify that Windows executables embed every frame of the configured ICO file."""

from __future__ import annotations

import argparse
import ctypes
import json
import struct
import sys
from pathlib import Path


def ico_frames(path: Path) -> list[tuple[int, int, bytes]]:
    data = path.read_bytes()
    reserved, kind, count = struct.unpack_from("<HHH", data)
    if reserved != 0 or kind != 1 or count == 0:
        raise ValueError(f"Invalid ICO file: {path}")
    frames = []
    for index in range(count):
        width, height, _, _, _, _, size, offset = struct.unpack_from(
            "<BBBBHHII", data, 6 + index * 16
        )
        image = data[offset : offset + size]
        if len(image) != size:
            raise ValueError(f"Truncated ICO frame: {path}")
        frames.append((width or 256, height or 256, image))
    return sorted(frames)


def executable_icon_groups(path: Path) -> list[list[tuple[int, int, bytes]]]:
    from ctypes import wintypes

    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    callback_type = ctypes.WINFUNCTYPE(
        wintypes.BOOL, wintypes.HMODULE, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_ssize_t
    )
    kernel.LoadLibraryExW.argtypes = [wintypes.LPCWSTR, wintypes.HANDLE, wintypes.DWORD]
    kernel.LoadLibraryExW.restype = wintypes.HMODULE
    kernel.EnumResourceNamesW.argtypes = [
        wintypes.HMODULE,
        ctypes.c_void_p,
        callback_type,
        ctypes.c_ssize_t,
    ]
    kernel.EnumResourceNamesW.restype = wintypes.BOOL
    kernel.FindResourceW.argtypes = [wintypes.HMODULE, ctypes.c_void_p, ctypes.c_void_p]
    kernel.FindResourceW.restype = ctypes.c_void_p
    kernel.SizeofResource.argtypes = [wintypes.HMODULE, ctypes.c_void_p]
    kernel.SizeofResource.restype = wintypes.DWORD
    kernel.LoadResource.argtypes = [wintypes.HMODULE, ctypes.c_void_p]
    kernel.LoadResource.restype = ctypes.c_void_p
    kernel.LockResource.argtypes = [ctypes.c_void_p]
    kernel.LockResource.restype = ctypes.c_void_p
    kernel.FreeLibrary.argtypes = [wintypes.HMODULE]
    kernel.FreeLibrary.restype = wintypes.BOOL

    module = kernel.LoadLibraryExW(str(path.resolve()), None, 0x02 | 0x20)
    if not module:
        raise ctypes.WinError(ctypes.get_last_error())
    try:
        names = []

        @callback_type
        def collect_name(_module, _kind, name, _context):
            names.append(name if name <= 0xFFFF else ctypes.wstring_at(name))
            return True

        if not kernel.EnumResourceNamesW(module, 14, collect_name, 0):
            raise ctypes.WinError(ctypes.get_last_error())

        def read_resource(name, kind):
            pointer = (
                name
                if isinstance(name, int)
                else ctypes.cast(ctypes.c_wchar_p(name), ctypes.c_void_p)
            )
            resource = kernel.FindResourceW(module, pointer, kind)
            if not resource:
                raise ctypes.WinError(ctypes.get_last_error())
            size = kernel.SizeofResource(module, resource)
            loaded = kernel.LoadResource(module, resource)
            address = kernel.LockResource(loaded) if loaded else None
            if not address or not size:
                raise ctypes.WinError(ctypes.get_last_error())
            return ctypes.string_at(address, size)

        groups = []
        for name in names:
            directory = read_resource(name, 14)
            reserved, kind, count = struct.unpack_from("<HHH", directory)
            if reserved != 0 or kind != 1 or count == 0:
                raise ValueError(f"Invalid icon group in {path}")
            frames = []
            for index in range(count):
                width, height, _, _, _, _, size, image_id = struct.unpack_from(
                    "<BBBBHHIH", directory, 6 + index * 14
                )
                image = read_resource(image_id, 3)
                if len(image) != size:
                    raise ValueError(f"Icon resource size mismatch in {path}")
                frames.append((width or 256, height or 256, image))
            groups.append(sorted(frames))
        return groups
    finally:
        kernel.FreeLibrary(module)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--icon", type=Path, required=True)
    parser.add_argument("executables", type=Path, nargs="+")
    args = parser.parse_args()
    if sys.platform != "win32":
        parser.error("Icon resource verification must run on Windows")
    try:
        expected = ico_frames(args.icon)
        failed = False
        for path in args.executables:
            groups = executable_icon_groups(path)
            matches = len(groups) == 1 and groups[0] == expected
            print(
                json.dumps(
                    {
                        "executable": str(path),
                        "iconMatches": matches,
                        "iconGroups": len(groups),
                        "expectedSizes": [width for width, _height, _image in expected],
                    }
                )
            )
            failed = failed or not matches
        return int(failed)
    except (OSError, ValueError, struct.error) as error:
        print(f"Icon verification failed: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
