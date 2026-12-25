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
# share/os/oel9.sh - what netboot knows of Oracle Linux 9 (3.2.0).
# netboot reads this file; it is not a command. openbsd.sh says what each
# function is. Oracle Linux hosts boot iPXE, which loads the kernel and
# initrd from the DVD's tree; Anaconda reads the host's kickstart.

oel9_title() { print "Oracle Linux"; }
oel9_long_title() { print "Oracle Linux"; }
oel9_prefix() { print OEL; }
oel9_number() { print 2; }
oel9_names() { print oracle; }
# The release of a version: 9
oel9_release() { print -r -- "${1%%.*}"; }
oel9_vars() { print VERSION ISO URL SHA256 CHECKSUM_URL; }
oel9_derive() { :; }
# The OS whose installer carries this one: none (openwrt.sh has one)
oel9_carrier() { :; }

oel9_shared() { :; }
oel9_required() {
	print www/oel9/$1/.treeinfo www/oel9/$1/images/pxeboot/vmlinuz \
	    www/oel9/$1/images/pxeboot/initrd.img
}
oel9_tops() { print "www/oel9/$1"; }
oel9_place() { print "oel9/$1 www/oel9/$1 ."; }
oel9_placed() { :; }
oel9_dl_path() { print -r -- "${2#www/}"; }
oel9_dirs() { print www/oel9/hosts; }
oel9_host_dirs() { print www/oel9/hosts; }
oel9_version_dirs() { www_version_dirs "$1" oel9; }
oel9_own() { :; }

oel9_switch_ref() { print -r -- "/oel9/$1"; }
oel9_bootfile() { print -r -- "$1/auto_install"; }
oel9_addr_why() { :; }
oel9_by_hand() { :; }
oel9_disks() { print "sda, nvme0n1, vda"; }
oel9_add_ask() { :; }
oel9_arm() { NB_OS_ARGS="inst.ks=\${base}/oel9/hosts/$1.ks"; }
oel9_switch() { ipxe_switch "$4"; }
oel9_answers() { print "www/oel9/hosts/$1.ks"; }
oel9_erase_file() { print "www/hosts/$1.erase.sh"; }
oel9_what() { erase_what "$1"; }
oel9_render() {
	case $1 in
	*.ks) render "$SHARE/templates/oel9.ks.in" "$2" ;;
	*.erase.sh) render "$SHARE/templates/erase.sh.in" "$2" ;;
	esac
}
oel9_answer_urls() { print "/oel9/hosts/$1.ks"; }
oel9_sent_url() { print -r -- "${1#www/}"; }
oel9_kernel_re() { print '/vmlinuz$'; }
oel9_host_values() {
	if [ -n "$H_PASSWORD" ]; then
		NB_KS_USER_PASSWORD="--iscrypted --password=$H_PASSWORD"
	else
		NB_KS_USER_PASSWORD="--lock"
	fi
	export NB_KS_USER_PASSWORD
}

oel9_fetch() {
	typeset d=$DL/oel9/$NB_OEL_VERSION iso=$DL/iso/$NB_OEL_ISO
	heading "Oracle Linux $NB_OEL_VERSION"
	if fetched "$d" "$NB_OEL_SHA256"; then
		say "  have:       the DVD tree"
		oel_drop_dvd "$iso"
		return 0
	fi
	get "$NB_OEL_URL" "$iso" "$NB_OEL_SHA256"
	rm -rf "$d"
	mkdir -p "$d"
	iso_copy "$iso" "$d" .
	chmod -R u+w,a+rX "$d"
	mark "$d" "$NB_OEL_SHA256"
	say "  extracted:  the DVD tree, $(du -sh "$d" | cut -f1)"
	oel_drop_dvd "$iso"
}
# oel_drop_dvd ISO: the DVD goes once its files are copied out (Phase 14):
# nothing reads it again, and it is 17 GB (9.9). The tree is the DVD's
# files; verify checks Oracle's signed checksum file, not the DVD.
oel_drop_dvd() {
	[ -f "$1" ] || return 0
	rm -f "$1" || die "cannot remove $1"
	say "  removed:    ${1##*/} (its files are copied out)"
}
oel9_fetch_say() { say "  $NB_OEL_URL"; }

oel9_verify() {
	typeset iso=$NB_OEL_ISO ck u=$NB_OEL_CHECKSUM_URL e
	say "Oracle Linux $NB_OEL_VERSION"
	stage signature
	vkey oel9 "$NB_OEL_SIGNER" || { vbad "$iso: $VERR"; return; }
	# Oracle renames the file: U9's was .checksums, and is .checksum since
	# (the server's init, 2026-12-03). So the other name is tried too; the
	# signature and the pin decide, as before.
	if ! vget "$u"; then
		e=$VERR
		case $u in
		*.checksums) u=${u%s} ;;
		*.checksum) u=${u}s ;;
		*) vbad "$iso: $e"; return ;;
		esac
		vget "$u" || { vbad "$iso: $e, nor ${u##*/}"; return; }
		say "  (Oracle's file is now ${u##*/}: versions.conf names ${NB_OEL_CHECKSUM_URL##*/})"
	fi
	ck=$VT/${u##*/}
	# A clearsigned file. Only the text that sq writes out is signed: sq
	# passes a file with more lines before or after the signed part
	# (2026-12-02), so a SHA256 there must not count (39C3, 2025).
	sqv "$VKEY" --cleartext --output "$ck.signed" "$ck" || {
		vbad "$iso: ${ck##*/} has no good signature by $NB_OEL_SIGNER"
		return
	}
	pinned "$ck.signed" "$NB_OEL_SHA256" "$iso" || {
		vbad "$iso: its SHA256 in versions.conf is not in the signed text of ${ck##*/}"
		return
	}
	vok "$iso (${ck##*/}, signed by $NB_OEL_SIGNER)"
}
oel9_verify_say() { say "  Oracle Linux $1: download $NB_OEL_CHECKSUM_URL"; }
oel9_verify_when() { print before; }
oel9_needs_sq() { return 0; }

oel9_find() {
	typeset want=${1:-} n file iso sha size
	case $want in
	"") ;;
	9.[0-9]*) n=${want#9.} ;;
	*) die "Oracle Linux $want: update knows Oracle Linux 9 (oel9) only." \
	    "Oracle Linux 10 is another family, with another kickstart" ;;
	esac
	vkey oel9 "$NB_OEL_SIGNER" || die "Oracle Linux: $VERR"
	vget "$NB_OEL_CHECKSUMS" checksums.index || die "Oracle Linux: $VERR"
	# The name of the file changed at 9.9: .checksums, not .checksum
	if [ -z "${n:-}" ]; then
		n=$(grep -oE 'OracleLinux-R9-U[0-9]+-Server-x86_64\.checksums?' \
		    "$VT/checksums.index" | sed 's/^OracleLinux-R9-U\([0-9]*\)-.*/\1/' |
		    sort -n | tail -1)
		[ -n "$n" ] || die "Oracle Linux: no checksum file in $NB_OEL_CHECKSUMS"
	fi
	file=$(grep -oE "OracleLinux-R9-U$n-Server-x86_64\\.checksums?" \
	    "$VT/checksums.index" | sort -u | tail -1)
	[ -n "$file" ] || die "Oracle Linux 9.$n: no checksum file in $NB_OEL_CHECKSUMS"
	vget "$NB_OEL_CHECKSUMS$file" || die "Oracle Linux 9.$n: $VERR"
	# Only the signed text counts (oel9_verify)
	sqv "$VKEY" --cleartext --output "$VT/$file.signed" "$VT/$file" ||
	    die "Oracle Linux 9.$n: $file has no good signature by $NB_OEL_SIGNER"
	iso=OracleLinux-R9-U$n-x86_64-dvd.iso
	sha=$(awk -v n="$iso" '$2 == n { print $1 }' "$VT/$file.signed")
	[ -n "$sha" ] || die "Oracle Linux 9.$n: the signed $file has no $iso"
	size=$(remote_size "$NB_OEL_ISOS/OL9/u$n/x86_64/$iso")
	C_VERSION=9.$n
	C_NEED=$((size * 2))
	C_DOWNLOAD=$size
	C_SIGNED="good: $file, signed by $NB_OEL_SIGNER"
	C_LINES="NB_OEL_VERSION=9.$n
NB_OEL_ISO=$iso
NB_OEL_URL=$NB_OEL_ISOS/OL9/u$n/x86_64/$iso
NB_OEL_SHA256=$sha
NB_OEL_CHECKSUM_URL=$NB_OEL_CHECKSUMS$file"
}
oel9_points() { :; }
# The newest 9.x, whatever the version
oel9_point_want() { :; }
# Oracle Linux 10 is another family: no newer release
oel9_next_release() { :; }
oel9_iso_vars() { print "ISO SHA256 URL"; }
# The DVD goes once fetch copies all its files out
oel9_iso_use() { print dvd; }
oel9_need() { :; }
oel9_have() { fetched "$ROOT/dl/oel9/$NB_OEL_VERSION" "$NB_OEL_SHA256"; }
# Not the DVD (Phase 14)
oel9_downloads() { print "oel9/$NB_OEL_VERSION"; }
oel9_import_name() {
	typeset v
	case $1 in
	OracleLinux-R9-U*-x86_64-dvd.iso) v=${1#OracleLinux-R9-U} ;;
	*) return 1 ;;
	esac
	print -r -- "9.${v%-x86_64-dvd.iso}"
}
oel9_import_hint() { print OracleLinux-R9-UN-x86_64-dvd.iso; }
