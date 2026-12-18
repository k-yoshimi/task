#!/bin/sh
# Linux/gfortran + MPI; first build the normal TASK PIC library.
set -eu
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=$(CDPATH= cd -- "$here/../../.." && pwd)
fc=${MPIFORT:-mpifort}
launcher=${MPIEXEC:-mpiexec}
source=${FPBROADCAST_SOURCE:-"$root/fp/fpbroadcast.f90"}
command -v "$fc" >/dev/null || { echo "Missing MPI compiler: $fc" >&2; exit 2; }
command -v "$launcher" >/dev/null || { echo "Missing MPI launcher: $launcher" >&2; exit 2; }
[ -f "$root/fp/libfpapi.so" ] || { echo 'First build: make -C fp libfpapi.so' >&2; exit 2; }
for moddir in lib pl eq mtxp; do
    [ -d "$root/$moddir/mod_pic" ] || { echo "Missing $moddir/mod_pic" >&2; exit 2; }
done
# Resolve override before moving into the temporary directory.
source=$(CDPATH= cd -- "$(dirname -- "$source")" && pwd)/$(basename -- "$source")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
# Compile real MPI wrapper and routine directly: libfpapi.so itself uses
# the non-MPI wrapper. This follows the reproducer in issue #617.
"$fc" -O0 -g -fcheck=all -ffree-line-length-none -I. \
    -I"$root/lib/mod_pic" -I"$root/pl/mod_pic" \
    -I"$root/eq/mod_pic" -I"$root/mtxp/mod_pic" \
    "$root/mtxp/libmtxmpi.f90" "$source" \
    "$here/test_fp_eq_broadcast.f90" "$root/fp/libfpapi.so" \
    -Wl,-rpath,"$root/fp" -o test_fp_eq_broadcast
# Override rank counts with MPI_RANKS, e.g. MPI_RANKS=2.
# MPIEXEC_FLAGS is intentionally word-split for launcher-specific flags.
for n in ${MPI_RANKS:-2 4}; do
    echo "Running fp_eq_broadcast: $n ranks"
    "$launcher" ${MPIEXEC_FLAGS:-} -n "$n" ./test_fp_eq_broadcast
done
