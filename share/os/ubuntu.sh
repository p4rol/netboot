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
# share/os/ubuntu.sh - what netboot knows of Ubuntu (3.2.0). netboot
# reads this file; it is not a command. openbsd.sh says what each function
# is. Ubuntu hosts boot iPXE, which loads the kernel and initrd from the
# live server ISO; cloud-init reads the host's user-data.

ubuntu_title() { print Ubuntu; }
ubuntu_long_title() { print Ubuntu; }
ubuntu_prefix() { print UBUNTU; }
ubuntu_number() { print 1; }
ubuntu_names() { :; }
# The release of a version: its series (26.04)
ubuntu_release() { release_xy "$1"; }
ubuntu_vars() { print VERSION ISO URL SHA256 SUMS_URL SUMS_SIG_URL; }
ubuntu_derive() { :; }
# The OS whose installer carries this one: none (openwrt.sh has one)
ubuntu_carrier() { :; }

ubuntu_shared() { :; }
ubuntu_required() {
	print www/ubuntu/$1/$NB_UBUNTU_ISO www/ubuntu/$1/casper/vmlinuz \
	    www/ubuntu/$1/casper/initrd
}
ubuntu_tops() { print "www/ubuntu/$1"; }
ubuntu_place() { print "ubuntu/$1 www/ubuntu/$1 ."; }
ubuntu_placed() { :; }
ubuntu_dl_path() { print -r -- "${2#www/}"; }
ubuntu_dirs() { print www/ubuntu/hosts; }
ubuntu_host_dirs() { print www/ubuntu/hosts; }
ubuntu_version_dirs() { www_version_dirs "$1" ubuntu; }
ubuntu_own() { :; }

ubuntu_switch_ref() { print -r -- "/ubuntu/$1"; }
ubuntu_bootfile() { print -r -- "$1/auto_install"; }
ubuntu_addr_why() { :; }
ubuntu_by_hand() { :; }
ubuntu_disks() { print "sda, nvme0n1, vda"; }
# add asks which install: minimized or standard
ubuntu_add_ask() {
	choose source ok_source "Ubuntu install" 1 "1 minimized" "2 standard"
	note=" ($source)"
}
ubuntu_arm() {
	NB_OS_ARGS="autoinstall ds=nocloud;s=\${base}/ubuntu/hosts/$1/"
	NB_UBUNTU_RAM=$(ubuntu_ram "$(stat -f %z \
	    "$TREE/www/ubuntu/$NB_UBUNTU_VERSION/$NB_UBUNTU_ISO" 2>/dev/null)")
	export NB_UBUNTU_RAM
}
# ubuntu_ram BYTES: the RAM in GB that a host needs for an ISO of BYTES
# (3.6.4). The installer holds the whole ISO in memory. With too little,
# the kernel stops cloud-init, so the installer gets no answers and asks
# for the language. Rehearsals and a test host: the 2.9 GB ISO of 26.04.1
# worked with 10 and 12 GB, not 8; the 4.1 GB ISO of 24.04.5 worked with
# 16 GB, not 10 or 12. So 12 GB up to an ISO of 3.5 GB, then 4 GB more
# for each GB of ISO, started (no ISO size: 12).
ubuntu_ram() {
	awk -v b="${1:-0}" 'BEGIN {
		over = (b - 3500000000) / 1000000000
		n = int(over)
		if (n < over)
			n++
		if (n < 0)
			n = 0
		print 12 + 4 * n
	}'
}
ubuntu_switch() { ipxe_switch "$4"; }
ubuntu_answers() {
	print "www/ubuntu/hosts/$1/user-data" "www/ubuntu/hosts/$1/meta-data"
}
ubuntu_erase_file() { print "www/hosts/$1.erase.sh"; }
ubuntu_what() { erase_what "$1"; }
ubuntu_render() {
	case $1 in
	*/user-data) render "$SHARE/templates/user-data.in" "$2" ;;
	*/meta-data) render "$SHARE/templates/meta-data.in" "$2" ;;
	*.erase.sh) render "$SHARE/templates/erase.sh.in" "$2" ;;
	esac
}
ubuntu_answer_urls() { print "/ubuntu/hosts/$1/user-data"; }
ubuntu_sent_url() { print -r -- "${1#www/}"; }
ubuntu_kernel_re() { print '/vmlinuz$'; }
ubuntu_host_values() {
	NB_UBUNTU_SOURCE=${H_SOURCE:-ubuntu-server-minimal}
	# -U (3.5.0): the installer takes security (its default) or all (D19)
	NB_UBUNTU_UPDATES=security
	[ "$NB_UPDATE" != yes ] || NB_UBUNTU_UPDATES=all
	if [ -n "$H_PROXY" ]; then
		NB_UBUNTU_PROXY_LINE="  proxy: $H_PROXY"
	else
		NB_UBUNTU_PROXY_LINE="  # no package proxy"
	fi
	if [ -n "$H_PASSWORD" ]; then
		NB_UBUNTU_PASSWORD_LINES="        lock_passwd: false
        passwd: \"$H_PASSWORD\""
	else
		NB_UBUNTU_PASSWORD_LINES="        lock_passwd: true"
	fi
	export NB_UBUNTU_SOURCE NB_UBUNTU_PROXY_LINE NB_UBUNTU_PASSWORD_LINES
	export NB_UBUNTU_UPDATES
}

ubuntu_fetch() {
	typeset d=$DL/ubuntu/$NB_UBUNTU_VERSION iso=$DL/iso/$NB_UBUNTU_ISO
	heading "Ubuntu $NB_UBUNTU_VERSION"
	if fetched "$d" "$NB_UBUNTU_SHA256"; then
		say "  have:       ISO, kernel and initrd"
		return 0
	fi
	get "$NB_UBUNTU_URL" "$iso" "$NB_UBUNTU_SHA256"
	rm -rf "$d"
	mkdir -p "$d"
	ln "$iso" "$d/$NB_UBUNTU_ISO"
	iso_copy "$iso" "$d" casper/vmlinuz casper/initrd
	chmod -R a+rX "$d"
	mark "$d" "$NB_UBUNTU_SHA256"
	say "  extracted:  casper/vmlinuz, casper/initrd"
}
ubuntu_fetch_say() { say "  $NB_UBUNTU_URL"; }

ubuntu_verify() {
	typeset iso=$NB_UBUNTU_ISO sums sig
	say "Ubuntu $NB_UBUNTU_VERSION"
	stage signature
	vkey ubuntu "$NB_UBUNTU_SIGNER" || { vbad "$iso: $VERR"; return; }
	{ vget "$NB_UBUNTU_SUMS_URL" && vget "$NB_UBUNTU_SUMS_SIG_URL"; } ||
	    { vbad "$iso: $VERR"; return; }
	sums=$VT/${NB_UBUNTU_SUMS_URL##*/}
	sig=$VT/${NB_UBUNTU_SUMS_SIG_URL##*/}
	sqv "$VKEY" --signature-file "$sig" "$sums" || {
		vbad "$iso: ${sums##*/} has no good signature by $NB_UBUNTU_SIGNER"
		return
	}
	pinned "$sums" "$NB_UBUNTU_SHA256" "$iso" || {
		vbad "$iso: its SHA256 in versions.conf is not in the signed ${sums##*/}"
		return
	}
	vok "$iso (${sums##*/}, signed by $NB_UBUNTU_SIGNER)"
}
ubuntu_verify_say() {
	say "  Ubuntu $1: download $NB_UBUNTU_SUMS_URL and ${NB_UBUNTU_SUMS_SIG_URL##*/}"
}
# obtain checks the signed list before the download
ubuntu_verify_when() { print before; }
ubuntu_needs_sq() { return 0; }

ubuntu_find() {
	typeset want=${1:-} series base iso v list sha
	series=$(release ubuntu "${want:-$NB_UBUNTU_VERSION}")
	base=$NB_UBUNTU_RELEASES/$series
	vkey ubuntu "$NB_UBUNTU_SIGNER" || die "Ubuntu: $VERR"
	{ vget "$base/SHA256SUMS" && vget "$base/SHA256SUMS.gpg"; } ||
	    die "Ubuntu $series: $VERR"
	sqv "$VKEY" --signature-file "$VT/SHA256SUMS.gpg" "$VT/SHA256SUMS" ||
	    die "Ubuntu $series: SHA256SUMS has no good signature by $NB_UBUNTU_SIGNER"
	list=$(sed -n 's/^[0-9a-f]* \*ubuntu-\([0-9.]*\)-live-server-amd64\.iso$/\1/p' \
	    "$VT/SHA256SUMS")
	[ -n "$list" ] || die "Ubuntu $series: SHA256SUMS names no live server ISO"
	case $want in
	*.*.*)	print -r -- "$list" | grep -qx "$(print -r -- "$want" | sed 's/[.]/[.]/g')" ||
		    die "Ubuntu $want: not in $base/SHA256SUMS (it has: $(print $list))"
		v=$want ;;
	*)	v=$(newest $list) ;;
	esac
	iso=ubuntu-$v-live-server-amd64.iso
	sha=$(awk -v n="*$iso" '$2 == n { print $1 }' "$VT/SHA256SUMS")
	C_VERSION=$v
	C_DOWNLOAD=$(remote_size "$base/$iso")
	C_NEED=$((C_DOWNLOAD + 200000000))
	C_SIGNED="good: SHA256SUMS, signed by $NB_UBUNTU_SIGNER"
	C_LINES="NB_UBUNTU_VERSION=$v
NB_UBUNTU_ISO=$iso
NB_UBUNTU_URL=$base/$iso
NB_UBUNTU_SHA256=$sha
NB_UBUNTU_SUMS_URL=$base/SHA256SUMS
NB_UBUNTU_SUMS_SIG_URL=$base/SHA256SUMS.gpg"
}
# Point releases: the newest of each series
ubuntu_points() { :; }
ubuntu_point_want() { release ubuntu "$1"; }
# The next LTS (YY.04), if it is out
ubuntu_next_release() {
	typeset r n
	r=$(release ubuntu "$(point_of ubuntu)")
	n=${r%%.*}
	n=$((n + 2 - n % 2)).04
	curl -fsSI "$NB_UBUNTU_RELEASES/$n/SHA256SUMS" > /dev/null 2>&1 || return 0
	ubuntu_find $n > /dev/null
	print "found=$C_VERSION"
}
ubuntu_iso_vars() { print "ISO SHA256 URL"; }
# ubuntu_iso_use ISO: the ISO stays (the installer loads it); fetch takes
# the kernel and initrd out of it
ubuntu_iso_use() { print boot; }
ubuntu_need() { :; }
ubuntu_have() { fetched "$ROOT/dl/ubuntu/$NB_UBUNTU_VERSION" "$NB_UBUNTU_SHA256"; }
ubuntu_downloads() { print "ubuntu/$NB_UBUNTU_VERSION"; print "iso/$NB_UBUNTU_ISO"; }
ubuntu_import_name() {
	typeset v
	case $1 in
	ubuntu-*-live-server-amd64.iso) v=${1#ubuntu-} ;;
	*) return 1 ;;
	esac
	print -r -- "${v%-live-server-amd64.iso}"
}
ubuntu_import_hint() { print ubuntu-V-live-server-amd64.iso; }
