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
# container.sh - a throwaway Ubuntu 26.04 container on a Proxmox VE node for
# ipxe-build/build.sh and rehearse/validate.sh (read with ".")
#
# Set before ct_make:
#   ct    the container ID
#   keep  1 keeps the container at the end (-k), to look at a failure
# and give say and die. ct_make makes the container and starts it, and
# waits until it can find archive.ubuntu.com. When the script ends, for
# any reason, the container is stopped and destroyed (unless keep is 1).
# Needs: pct and pveam (Proxmox), and the internet.

ct_template=ubuntu-26.04-standard_26.04-1_amd64.tar.zst
# pct exec passes the locale on, and the container has only C.UTF-8:
# without this, apt and perl warn about en_US.UTF-8 (2026-12-01)
LANG=C.UTF-8 LC_ALL=C.UTF-8
export LANG LC_ALL
ct_storage=${NB_BUILD_STORAGE:-local}

# ct_make HOSTNAME
ct_make() {
	command -v pct >/dev/null || die "no pct: run this on a Proxmox VE node, as root"
	! pct status "$ct" >/dev/null 2>&1 || die "container $ct is there already"
	pveam list local | grep -q "$ct_template" || {
		say "downloading the template $ct_template"
		pveam download local "$ct_template" >/dev/null
	}
	say "making container $ct ($ct_template)"
	# nesting: Ubuntu 26.04's systemd (259) starts no network in an
	# unprivileged container without it (2026-12-01: "the container
	# has no network")
	pct create "$ct" "local:vztmpl/$ct_template" --hostname "$1" \
	    --memory 2048 --cores 2 --rootfs "$ct_storage:8" --unprivileged 1 \
	    --features nesting=1 --net0 name=eth0,bridge=vmbr0,ip=dhcp >/dev/null
	trap ct_cleanup EXIT
	pct start "$ct"
	pct exec "$ct" -- sh -c 'for i in $(seq 60); do getent hosts archive.ubuntu.com >/dev/null && exit 0; sleep 2; done; exit 1' ||
	    die "the container has no network"
}

ct_cleanup() {
	if [ "$keep" = 1 ]; then
		say "kept container $ct (-k): pct destroy $ct --purge removes it"
	else
		pct stop "$ct" >/dev/null 2>&1 || true
		pct destroy "$ct" --purge >/dev/null 2>&1 || true
		say "removed container $ct"
	fi
}
