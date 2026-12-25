#!/bin/sh
#
# Copyright (c) 2026 p4rol
#
# Permission to use, copy, modify, and distribute this software for any
# purpose with or without fee is hereby granted, provided that the above
# copyright notice and this permission notice appear in all copies.
#
# THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES
# WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF
# MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR
# ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES
# WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN
# ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF
# OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.
#
# build.sh - build netboot's iPXE in a throwaway container on the Proxmox VE node
#
# Usage (on the Proxmox VE node, as root, in a copy of the source):
#   sh ipxe-build/build.sh [-k] [OUTDIR]
#
# Builds bin/undionly.kpxe (BIOS) and bin-x86_64-efi/snponly.efi (UEFI)
# from github.com/ipxe/ipxe at NB_IPXE_COMMIT (versions.conf), with
# embed.ipxe built in and console.h (the serial console) as the one change
# to iPXE's own settings:
#   make bin/undionly.kpxe bin-x86_64-efi/snponly.efi EMBED=embed.ipxe
# The files are the same to the byte as the ones in share/ipxe/bin when three
# things are the same (2026-12-01): the compiler (Ubuntu 26.04: gcc 15.2,
# binutils 2.46), the build folder (NB_IPXE_BUILD_DIR: the objects hold
# their source paths, and snponly.efi a checksum of them), and the build
# time (NB_IPXE_SOURCE_DATE_EPOCH, in snponly.efi). The container is made
# for the build and destroyed after it; -k keeps it, to look at a failure.
# The two files go to OUTDIR (default share/ipxe/bin/COMMIT.new), and their
# SHA256 is compared with versions.conf.
#
# A new iPXE: set NB_IPXE_COMMIT and NB_IPXE_SOURCE_DATE_EPOCH (date +%s)
# in versions.conf, run this, put the files in share/ipxe/bin/COMMIT and their
# SHA256 in versions.conf.
# Needs: pct and pveam (Proxmox), rehearse/container.sh, and the internet
# for apt and git.
set -eu

keep=0
if [ "${1:-}" = -k ]; then
	keep=1
	shift
fi
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../share/versions.conf"
# The container steps, shared with rehearse/validate.sh. So build.sh runs
# from a copy of the source with rehearse/, not from the netboot server's share folder.
. "$here/../rehearse/container.sh"
ct=${NB_BUILD_CT:-9190}
out=${1:-$here/../share/ipxe/bin/$NB_IPXE_COMMIT.new}

say() { echo "build.sh: $*"; }
die() { say "$*"; exit 1; }

[ -f "$here/../share/ipxe/embed.ipxe" ] && [ -f "$here/../share/ipxe/console.h" ] ||
    die "no share/ipxe/embed.ipxe or share/ipxe/console.h"
ct_make ipxe-build

# build-essential, not only gcc: the template's gcc comes without the C
# library's headers, which iPXE's host tool elf2efi64 needs (2026-12-01)
say "installing the compiler"
pct exec "$ct" -- sh -c 'apt-get -q update >/dev/null &&
    DEBIAN_FRONTEND=noninteractive apt-get -yq install git build-essential perl liblzma-dev >/dev/null'
pct exec "$ct" -- sh -c 'gcc --version | sed -n 1p; ld --version | sed -n 1p'
src=$NB_IPXE_BUILD_DIR/src
say "building iPXE $NB_IPXE_COMMIT in $NB_IPXE_BUILD_DIR"
pct exec "$ct" -- mkdir -p "$(dirname "$NB_IPXE_BUILD_DIR")"
pct exec "$ct" -- git clone -q https://github.com/ipxe/ipxe.git "$NB_IPXE_BUILD_DIR"
pct exec "$ct" -- git -C "$NB_IPXE_BUILD_DIR" checkout -q "$NB_IPXE_COMMIT"
pct push "$ct" "$here/../share/ipxe/console.h" "$src/config/local/console.h"
pct push "$ct" "$here/../share/ipxe/embed.ipxe" "$src/embed.ipxe"
pct exec "$ct" -- make -s -C "$src" -j2 \
    bin/undionly.kpxe bin-x86_64-efi/snponly.efi EMBED=embed.ipxe \
    SOURCE_DATE_EPOCH="$NB_IPXE_SOURCE_DATE_EPOCH"
mkdir -p "$out"
pct pull "$ct" "$src/bin/undionly.kpxe" "$out/undionly.kpxe"
pct pull "$ct" "$src/bin-x86_64-efi/snponly.efi" "$out/snponly.efi"

b=$(sha256sum "$out/undionly.kpxe" | cut -d' ' -f1)
u=$(sha256sum "$out/snponly.efi" | cut -d' ' -f1)
say "undionly.kpxe $b"
say "snponly.efi   $u"
if [ "$b" = "$NB_IPXE_BIOS_SHA256" ] && [ "$u" = "$NB_IPXE_UEFI_SHA256" ]; then
	say "the same as versions.conf"
else
	say "not the same as versions.conf: a new build. If it is meant, put the"
	say "files in share/ipxe/bin/COMMIT and these SHA256 in versions.conf"
fi
say "files in $out"
