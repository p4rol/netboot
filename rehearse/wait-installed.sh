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
# wait-installed.sh - wait until a rehearsal VM runs its installed system
#
# Usage: sh wait-installed.sh NODE PORT USER [MINUTES]   (from a laptop)
#
# NODE is the Proxmox VE node, as ssh takes it (root@ADDRESS). PORT is the
# VM's ssh port on the node's 127.0.0.1 (22NN, see rehearse.sh).
# A login alone proves nothing: Alpine's live system, for one, has the
# user, the key and sshd before it has touched the disk. So the VM counts
# as installed only when USER (OpenWrt: root) logs in
# with the key AND / is on a disk (/dev/vd*, /dev/sd*, /dev/wd*,
# /dev/nvme*, /dev/mapper/*, FreeBSD's ZFS pool zroot, Proxmox VE's rpool,
# or OpenWrt's overlay on its disk), not on a RAM disk or the installer's
# image. Then it prints what the system is, and exits 0; after MINUTES
# (default 45) it exits 1.
set -u
[ $# -ge 3 ] || { echo "usage: sh wait-installed.sh NODE PORT USER [MINUTES]" >&2; exit 2; }
node=$1
port=$2
user=$3
minutes=${4:-45}
end=$(( $(date +%s) + minutes * 60 ))
probe='
root=$(awk "\$2 == \"/\" { print \$1 }" /proc/mounts 2>/dev/null | tail -1)
[ -n "$root" ] || root=$(mount | awk "\$3 == \"/\" { print \$1 }")
echo "root=$root"
case $root in
/dev/vd*|/dev/sd*|/dev/wd*|/dev/nvme*|/dev/mapper/*|zroot/*|rpool/*|overlayfs:/overlay) echo INSTALLED ;;
esac
echo "host=$(hostname) user=$(id -un) groups=$(id -Gn | tr " " ,)"
(cat /etc/os-release 2>/dev/null | sed -n "s/^PRETTY_NAME=//p") || uname -sr
uname -sr
if command -v doas >/dev/null && doas -n true 2>/dev/null; then echo "doas: no password"; fi
if command -v sudo >/dev/null && sudo -n true 2>/dev/null; then echo "sudo: no password"; fi
'
while :; do
	out=$(ssh -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=no \
	    -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
	    -J "$node" -p "$port" "$user@127.0.0.1" "$probe" 2>/dev/null)
	case $out in
	*INSTALLED*) echo "$out"; exit 0 ;;
	esac
	if [ "$(date +%s)" -ge "$end" ]; then
		echo "not installed after $minutes minutes; last answer: ${out:-none}"
		exit 1
	fi
	sleep 20
done
