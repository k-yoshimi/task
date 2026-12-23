"""libequapi.so asks for no executable stack: glibc 2.41 and later refuse to
load a library that does. gfortran makes such a library when an internal
procedure is passed as an argument (a trampoline on the stack)."""
from __future__ import annotations

import struct
import subprocess
import sys

import pytest

from equlib.tests.conftest import lib_path, requires_lib

pytestmark = requires_lib

PT_GNU_STACK, PF_X = 0x6474E551, 1


def _elf_stack_flags(data: bytes) -> int:
    """The flags of PT_GNU_STACK of a 64-bit little-endian ELF file; a file
    without the header gets an executable stack."""
    assert data[4:6] == b"\x02\x01", "not a 64-bit little-endian ELF file"
    phoff, = struct.unpack_from("<Q", data, 32)
    phentsize, phnum = struct.unpack_from("<HH", data, 54)
    for i in range(phnum):
        kind, flags = struct.unpack_from("<II", data, phoff + i * phentsize)
        if kind == PT_GNU_STACK:
            return flags
    return PF_X


def test_the_library_asks_for_no_executable_stack():
    data = lib_path().read_bytes()
    if data[:4] == b"\x7fELF":
        executable = bool(_elf_stack_flags(data) & PF_X)
        assert not executable, "an executable stack: is an internal procedure passed as an argument?"
    elif sys.platform == "darwin":
        # arm64 macOS keeps trampolines on the heap: libgcc's helper shows them.
        names = subprocess.run(["nm", str(lib_path())], capture_output=True, text=True, check=True).stdout
        trampoline = "gcc_nested_func_ptr" in names
        assert not trampoline, "a trampoline: is an internal procedure passed as an argument?"
    else:
        pytest.skip(f"no check for {sys.platform}")
