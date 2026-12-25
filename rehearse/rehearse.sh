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
# rehearse.sh - run rehearsal VMs on a Proxmox VE node
#
# Usage: rehearse.sh start CASE | stop CASE | clean CASE | status
#        NB_REHEARSE_SERVER: the netboot server's address (start)
#
# CASE is a host of rehearse/inventory: nb-OS-FW, FW bios or uefi. Each
# case is a Proxmox VM, VMID 9000 + its number (9001 to 9014), named after
# it, so its console can be watched in the Proxmox web UI. It has no
# Proxmox network device: its only NIC is QEMU's user network, added with
# "args", whose own DHCP and TFTP server hand out FW/auto_install, so no
# DHCP server on the LAN takes part. The guest reaches its boot server as
# 10.0.2.2, which QEMU sends to this machine's 127.0.0.1; socat forwards
# port 80 there to the netboot server's serve-stage httpd (port 8080).
#
#   start  fetch the TFTP files from the netboot server's serve-stage (port 6969) into
#          /var/tmp/nb-rehearse/CASE, start the forwarder if it is not
#          running, and (re)create and start the VM: 2 cores, 6 GB, a new
#          40 GB disk on "local", the NIC first in the boot order, ssh to
#          the guest on 127.0.0.1:22NN, the serial port logged to
#          /var/tmp/nb-rehearse/CASE/serial.log. An old VM of the case is
#          destroyed first, disk and all.
#   stop   stop the VM
#   clean  stop and destroy the VM, and remove its folder
#   status list the rehearsal VMs
#
# Run as root. The VMs have a low CPU weight (cpuunits 50), so the other
# VMs on this machine come first.
set -u
BASE=/var/tmp/nb-rehearse
# The netboot server, where serve-stage runs
SERVER=${NB_REHEARSE_SERVER:-}
STORE=local
TFTP_FILES="undionly.kpxe snponly.efi bios/auto_install uefi/auto_install"
# OpenBSD hosts boot OpenBSD's own loader: only their cases fetch these, so
# a stage without OpenBSD serves the other cases (3.6.0)
TFTP_OPENBSD="openbsd/pxeboot openbsd/BOOTX64.EFI obsd-bios/auto_install
	obsd-uefi/auto_install bsd.rd etc/boot.conf"

die() { echo "rehearse.sh: $*" >&2; exit 1; }

# The case's number (its MAC is 52:54:00:4e:42:NN), as rehearse/dhcpd.conf.
case_number() {
	case $1 in
	nb-openbsd-bios) echo 1 ;; nb-openbsd-uefi) echo 2 ;;
	nb-ubuntu-bios) echo 3 ;; nb-ubuntu-uefi) echo 4 ;;
	nb-oel9-bios) echo 5 ;; nb-oel9-uefi) echo 6 ;;
	nb-alpine-bios) echo 7 ;; nb-alpine-uefi) echo 8 ;;
	nb-freebsd-bios) echo 9 ;; nb-freebsd-uefi) echo 10 ;;
	nb-proxmox-bios) echo 11 ;; nb-proxmox-uefi) echo 12 ;;
	nb-openwrt-bios) echo 13 ;; nb-openwrt-uefi) echo 14 ;;
	*) die "no case $1: nb-OS-FW, OS openbsd ubuntu oel9 alpine freebsd proxmox openwrt, FW bios uefi" ;;
	esac
}

forwarder() {
	if [ -f "$BASE/socat.pid" ] && kill -0 "$(cat "$BASE/socat.pid")" 2>/dev/null
	then
		return 0
	fi
	# nodelay: FreeBSD's image comes in 16 KB ranges, and each took 40 ms
	# through socat without it, 10 ms with it (3.3.0)
	socat TCP-LISTEN:80,bind=127.0.0.1,reuseaddr,fork,nodelay \
	    TCP:$SERVER:8080,nodelay >/dev/null 2>&1 &
	echo $! > "$BASE/socat.pid"
	sleep 1
	kill -0 "$(cat "$BASE/socat.pid")" 2>/dev/null ||
	    die "socat could not listen on 127.0.0.1:80"
}

# the server's tftpd -i sends an armed OpenBSD host its own tftp/IP/etc/boot.conf.
# QEMU's TFTP server has no -i, so while an OpenBSD VM runs, this keeps its
# etc/boot.conf the one the server would send it: the host's own while it is
# armed (IP 10.0.2.(100 + N), as rehearse/dhcpd.conf), else the default.
bootconf_loop() {
	c=$1 n=$2 d=$BASE/$1/tftp
	while qm status $((9000 + n)) 2>/dev/null | grep -q running; do
		if curl -fsS --connect-timeout 5 --max-time 30 -o "$d/etc/boot.conf.new" \
		    "tftp://$SERVER:6969/10.0.2.$((100 + n))/etc/boot.conf" 2>/dev/null ||
		    curl -fsS --connect-timeout 5 --max-time 30 -o "$d/etc/boot.conf.new" \
		    "tftp://$SERVER:6969/etc/boot.conf" 2>/dev/null; then
			mv "$d/etc/boot.conf.new" "$d/etc/boot.conf"
		fi
		sleep 15
	done
}

# A rehearsal VM is one that this script made: its name and description.
ours() {
	qm config "$1" 2>/dev/null | grep -q '^description: netboot rehearsal'
}

destroy() {
	id=$1
	qm status "$id" >/dev/null 2>&1 || return 0
	ours "$id" || die "VM $id exists and is not a rehearsal VM: not touched"
	qm stop "$id" >/dev/null 2>&1
	qm destroy "$id" --purge >/dev/null || die "cannot destroy VM $id"
}

start() {
	c=$1
	# die in $( ) ends only the subshell: stop here too.
	n=$(case_number "$c") || exit 1
	id=$((9000 + n))
	fw=${c##*-}
	d=$BASE/$c
	mac=$(printf '52:54:00:4e:42:%02x' "$n")
	mkdir -p "$d/tftp"
	files=$TFTP_FILES
	case $c in nb-openbsd-*) files="$files $TFTP_OPENBSD" ;; esac
	for f in $files; do
		mkdir -p "$d/tftp/$(dirname "$f")"
		curl -fsS --connect-timeout 5 --max-time 60 \
		    -o "$d/tftp/$f" "tftp://$SERVER:6969/$f" ||
		    die "cannot fetch $f from tftp://$SERVER:6969: is serve-stage running?"
	done
	# An armed OpenBSD host of another version than the default boots its
	# own bsd.rd, tftp/openbsd/VERSION/bsd.rd (Phase 12): fetch the image
	# that its boot.conf names, as QEMU's TFTP server has only these files
	case $c in
	nb-openbsd-*)
		img=$(curl -fsS --connect-timeout 5 --max-time 30 \
		    "tftp://$SERVER:6969/10.0.2.$((100 + n))/etc/boot.conf" 2>/dev/null |
		    sed -n 's/^set image //p')
		case $img in
		"" | bsd.rd) ;;
		*)	mkdir -p "$d/tftp/$(dirname "$img")"
			curl -fsS --connect-timeout 5 --max-time 60 \
			    -o "$d/tftp/$img" "tftp://$SERVER:6969/$img" ||
			    die "cannot fetch $img from tftp://$SERVER:6969"
			echo "$c: boots $img" ;;
		esac ;;
	esac
	forwarder
	destroy "$id"
	rm -f "$d/serial.log"
	# OpenBSD hosts boot OpenBSD's own loader, not iPXE.
	boot=$fw/auto_install
	case $c in nb-openbsd-*) boot=obsd-$fw/auto_install ;; esac
	# Ubuntu's installer loads its ISO into a RAM disk of half the memory.
	# 26.04.1 (2.9 GB): with 6 GB it ran out at 2140 MB, with 8 GB
	# cloud-init was killed for memory, 12 GB worked (2026-11-30). 24.04.5
	# (4.1 GB): with 12 GB cloud-init was killed, 16 GB worked (2026-12-02).
	mem=6144
	case $c in nb-ubuntu-*) mem=${NB_UBUNTU_MEM:-16384} ;; esac
	# Proxmox VE loads its ISO as an initrd: BIOS 6 GB, UEFI 8 GB (5 GB,
	# and 7 GB with UEFI, failed: spike P0, 2026-12-08)
	case $c in nb-proxmox-uefi) mem=8192 ;; esac
	# OpenWrt's carrier, Alpine's live system, writes a 120 MB image
	# through a pipe: 768 MB worked, 512 MB did not (spike W0); the docs
	# say 1 GB, so the rehearsal uses that
	case $c in nb-openwrt-*) mem=1024 ;; esac
	# NB_MEM=MIB: another size, to find the least that an install needs
	mem=${NB_MEM:-$mem}
	set -- --bios seabios
	[ "$fw" = uefi ] && set -- --bios ovmf \
	    --efidisk0 "$STORE:1,efitype=4m,pre-enrolled-keys=0"
	qm create "$id" --name "$c" --memory "$mem" --cores 2 --cpu host \
	    --machine q35 --ostype l26 --vga std --cpuunits 50 \
	    --virtio0 "$STORE:40,format=qcow2" --boot order=virtio0 "$@" \
	    --description "netboot rehearsal $c (rehearse.sh); safe to delete" \
	    --args "-netdev user,id=nbnet,tftp=$d/tftp,bootfile=$boot,hostfwd=tcp:127.0.0.1:$((2200 + n))-:22 -device virtio-net-pci,netdev=nbnet,mac=$mac,bootindex=1 -chardev file,id=nbser,path=$d/serial.log -serial chardev:nbser" \
	    >/dev/null || die "qm create $id failed"
	qm start "$id" || die "qm start $id failed"
	case $c in
	nb-openbsd-*)
		# Detached, so that it outlives the ssh session that started it.
		setsid "$0" bootconf "$c" </dev/null >/dev/null 2>&1 &
		echo "$c: etc/boot.conf follows the server's tftpd -i" ;;
	esac
	echo "$c started: VM $id on the Proxmox VE node (watch its console in Proxmox), MAC $mac," \
	    "ssh 127.0.0.1:$((2200 + n)), serial log $d/serial.log"
}

# stop_case, not stop: OpenBSD's ksh has an alias stop (kill -STOP), and
# could not read the function "stop()", so sh -n failed there (2026-12-02)
stop_case() {
	n=$(case_number "$1") || exit 1
	id=$((9000 + n))
	ours "$id" || die "no rehearsal VM $id"
	qm stop "$id" && echo "$1 (VM $id) stopped"
}

status() {
	qm list | awk 'NR == 1 || ($1 >= 9001 && $1 <= 9014)'
}

[ "$(id -u)" = 0 ] || die "run it as root"
mkdir -p "$BASE"
[ $# -ge 1 ] || die "usage: rehearse.sh start|stop|clean CASE, or status"
cmd=$1
shift
case $cmd in
start) [ $# -eq 1 ] || die "start CASE"
	[ -n "$SERVER" ] || die "set NB_REHEARSE_SERVER to the netboot server's address"
	start "$1" ;;
stop) [ $# -eq 1 ] || die "stop CASE"; stop_case "$1" ;;
clean) [ $# -eq 1 ] || die "clean CASE"; n=$(case_number "$1") || exit 1
	destroy $((9000 + n)); rm -rf "${BASE:?}/$1"; echo "$1 removed" ;;
status) status ;;
bootconf) [ $# -eq 1 ] || die "bootconf CASE"; n=$(case_number "$1") || exit 1
	bootconf_loop "$1" "$n" ;;
*) die "no command $cmd" ;;
esac
