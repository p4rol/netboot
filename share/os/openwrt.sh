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
# share/os/openwrt.sh - what netboot knows of OpenWrt (3.8.0). netboot
# reads this file; it is not a command. openbsd.sh says what each function
# is. OpenWrt has no installer, only disk images. Its hosts boot Alpine's
# netboot files (the newest Alpine that netboot serves: the carrier), whose
# apkovl erases the disk, writes OpenWrt's image to it, and puts the host's
# settings on the image's first partition, as sysupgrade.tgz: OpenWrt's
# first boot restores them before any service starts (Phase 22).

openwrt_title() { print OpenWrt; }
openwrt_long_title() { print OpenWrt; }
openwrt_prefix() { print OPENWRT; }
openwrt_number() { print 7; }
openwrt_names() { :; }
# The release of a version: its series (25.12)
openwrt_release() { release_xy "$1"; }
# BIOS hosts get the combined image, UEFI hosts the combined-efi image
openwrt_vars() {
	print VERSION BIOS BIOS_URL BIOS_SHA256 UEFI UEFI_URL UEFI_SHA256 SUMS_URL
}
openwrt_derive() { :; }
# The OS whose installer carries this one: the server must serve it too
openwrt_carrier() { print alpine; }

openwrt_shared() { :; }
# The images, and IMAGE.raw: the size and SHA256 of the image unpacked,
# which fetch writes, for the check after the write (openwrt_host_values)
openwrt_required() {
	print www/openwrt/$1/$NB_OPENWRT_BIOS www/openwrt/$1/$NB_OPENWRT_BIOS.raw \
	    www/openwrt/$1/$NB_OPENWRT_UEFI www/openwrt/$1/$NB_OPENWRT_UEFI.raw
}
openwrt_tops() { print "www/openwrt/$1"; }
openwrt_place() { print "openwrt/$1 www/openwrt/$1 ."; }
openwrt_placed() { :; }
openwrt_dl_path() { print -r -- "${2#www/}"; }
openwrt_dirs() { print www/openwrt/hosts; }
openwrt_host_dirs() { print www/openwrt/hosts; }
openwrt_version_dirs() { www_version_dirs "$1" openwrt; }
openwrt_own() { :; }

# ---------------------------------------------------------------------
# Hosts: add, install, check, watch

openwrt_switch_ref() { print -r -- "/openwrt/$1/"; }
openwrt_bootfile() { print -r -- "$1/auto_install"; }
openwrt_addr_why() { :; }
openwrt_by_hand() { :; }
openwrt_disks() { print "sda, nvme0n1, vda"; }
# add (22.6, D44, D45): root only, with a password (LuCI, OpenWrt's web
# page, has no key login) and the key (SSH); no updates in place
openwrt_add_ask() {
	add_need_pw=1 add_user=root
	add_root="root only: the password for the web page, the key for SSH"
	add_no_update="OpenWrt updates by a new image: install the host again"
}
# The carrier's values: the newest Alpine that the folder serves, whose
# netboot files the host script loads (openwrt.ipxe.in). The image: the
# one of the host's firmware (NB_FW).
openwrt_arm() {
	typeset a
	a=$(versions_of alpine | sed -n 1p)
	[ -n "$a" ] || die "$NB_NAME: OpenWrt installs from Alpine's netboot" \
	    "files, and netboot does not serve Alpine: doas netboot os add alpine"
	load_version "$(version_file alpine $a)"
	NB_OS_ARGS="apkovl=\${base}/openwrt/hosts/$1.apkovl.tar.gz"
	if [ "$NB_FW" = uefi ]; then
		NB_OPENWRT_IMAGE=$NB_OPENWRT_UEFI
	else
		NB_OPENWRT_IMAGE=$NB_OPENWRT_BIOS
	fi
	export NB_OPENWRT_IMAGE
}
openwrt_switch() { ipxe_switch "$4"; }
openwrt_answers() { print "www/openwrt/hosts/$1.apkovl.tar.gz"; }
openwrt_erase_file() { print "www/hosts/$1.erase.sh"; }
openwrt_what() { erase_what "$1"; }
# openwrt_render REL FILE: the apkovl holds the start script and the
# host's settings (sysupgrade.tgz, from templates/openwrt-config)
openwrt_render() {
	typeset t f
	case $1 in
	*.apkovl.tar.gz)
		t=$(mktemp -d /tmp/netboot-openwrt.XXXXXXXX) || die "mktemp"
		mkdir -p "$t/cfg" "$t/ovl/etc/local.d" "$t/ovl/etc/netboot" \
		    "$t/ovl/etc/runlevels/default"
		# The settings: each template, rendered, at its own path
		(cd "$SHARE/templates/openwrt-config" && find . -type f) | sort |
		    while read -r f; do
			f=${f#./}
			mkdir -p "$t/cfg/$(dirname "$f")"
			( render "$SHARE/templates/openwrt-config/$f" "$t/cfg/$f" ) ||
			    exit 1
		done || { rm -r "$t"; die "cannot render OpenWrt's settings"; }
		mkdir -p "$t/cfg/etc/dropbear"
		print -r -- "$NB_KEY" > "$t/cfg/etc/dropbear/authorized_keys"
		# Packages through the server's Squid, if the host has it: apk takes
		# http_proxy and https_proxy from the shell (G62)
		if [ -n "$NB_PROXY" ]; then
			mkdir -p "$t/cfg/etc/profile.d"
			{
				print "# netboot: the server's Squid for apk"
				print "export http_proxy=$NB_PROXY https_proxy=$NB_PROXY"
			} > "$t/cfg/etc/profile.d/netboot-proxy.sh"
			chmod 644 "$t/cfg/etc/profile.d/netboot-proxy.sh"
		fi
		chmod 700 "$t/cfg/etc/dropbear"
		chmod 600 "$t/cfg/etc/dropbear/authorized_keys"
		chmod 755 "$t/cfg/etc/uci-defaults/99-netboot" \
		    "$t/cfg/etc/netboot-done.sh"
		(cd "$t/cfg" && tar -czf "$t/ovl/etc/netboot/sysupgrade.tgz" etc) ||
		    { rm -r "$t"; die "cannot make OpenWrt's settings"; }
		render "$SHARE/templates/openwrt-install.start.in" \
		    "$t/ovl/etc/local.d/netboot-install.start"
		chmod 755 "$t/ovl/etc/local.d/netboot-install.start"
		ln -s /etc/init.d/local "$t/ovl/etc/runlevels/default/local"
		# An apkovl is the whole /etc (alpine_render)
		: > "$t/ovl/etc/.default_boot_services"
		(cd "$t/ovl" && tar -czf "$2" etc) || { rm -r "$t"; die "cannot make $2"; }
		chmod 644 "$2"
		rm -r "$t" ;;
	*.erase.sh) render "$SHARE/templates/erase.sh.in" "$2" ;;
	esac
}
openwrt_answer_urls() { print "/openwrt/hosts/$1.apkovl.tar.gz"; }
openwrt_sent_url() { print -r -- "${1#www/}"; }
# Alpine's kernel: alpine_kernel_re has it
openwrt_kernel_re() { :; }
openwrt_host_values() {
	typeset raw z bad=0
	[ "$NB_OS" = openwrt ] || return 0
	# OpenWrt has root only (a rehearsal host's user is netboot.conf's)
	H_USER=root
	# By hand (install -i): Alpine's live system, with no apkovl
	[ -n "$NB_OS_ARGS" ] || return 0
	[ "$H_UPDATE" != yes ] || die "$NB_NAME: OpenWrt updates by a new image," \
	    "not in the install: no -U yes, and no \"yes\" in the inventory"
	# The size and SHA256 of the image unpacked (fetch wrote them)
	raw=$TREE/www/openwrt/$NB_OPENWRT_VERSION/$NB_OPENWRT_IMAGE.raw
	NB_OPENWRT_RAW_SIZE="" NB_OPENWRT_RAW_SHA256=""
	read -r NB_OPENWRT_RAW_SIZE NB_OPENWRT_RAW_SHA256 2>/dev/null < "$raw"
	case $NB_OPENWRT_RAW_SIZE in
	"" | *[!0-9]*) bad=1 ;;
	esac
	case $NB_OPENWRT_RAW_SHA256 in
	*[!0-9a-f]*) bad=1 ;;
	esac
	[ ${#NB_OPENWRT_RAW_SHA256} = 64 ] || bad=1
	[ $bad = 0 ] || die "$raw: not \"SIZE SHA256\":" \
	    "download OpenWrt $NB_OPENWRT_VERSION again (doas netboot fetch)"
	# OpenWrt's time zone: the name, and the POSIX rule that its libc
	# takes, which is the last line of the zone file (TZif, RFC 8536)
	z=${NB_ZONEINFO:-/usr/share/zoneinfo}/$NB_TIMEZONE
	NB_OPENWRT_TZ=$(tail -1 "$z" 2>/dev/null)
	case $NB_OPENWRT_TZ in
	"" | *[!A-Za-z0-9+,./:\<\>-]*)
		die "$z: no time zone rule at its end (NB_TIMEZONE in netboot.conf)" ;;
	esac
	# No password (a rehearsal host of the inventory; add asks for one):
	# no password login, but not locked: dropbear refuses the key of a
	# locked root ("!")
	NB_OPENWRT_ROOT_HASH=${H_PASSWORD:-*}
	export NB_OPENWRT_RAW_SIZE NB_OPENWRT_RAW_SHA256 NB_OPENWRT_TZ
	export NB_OPENWRT_ROOT_HASH
}

# ---------------------------------------------------------------------
# Downloads: fetch, verify, update, import

# openwrt_fetch: the two images, into dl/iso (import puts one there too),
# linked into dl/openwrt/VERSION, each with IMAGE.raw: "SIZE SHA256" of
# the image unpacked
openwrt_fetch() {
	typeset d=$DL/openwrt/$NB_OPENWRT_VERSION i name url sum t
	heading "OpenWrt $NB_OPENWRT_VERSION"
	if fetched "$d" "$NB_OPENWRT_BIOS_SHA256 $NB_OPENWRT_UEFI_SHA256"; then
		say "  have:       the BIOS and UEFI images"
		return 0
	fi
	for i in BIOS UEFI; do
		eval "name=\$NB_OPENWRT_$i url=\$NB_OPENWRT_${i}_URL sum=\$NB_OPENWRT_${i}_SHA256"
		get "$url" "$DL/iso/$name" "$sum"
	done
	rm -rf "$d"
	t=$(mktemp -d "$DL/tmp.XXXXXXXX") || die "mktemp"
	# A stop (Ctrl-C) removes it (fetch_tmp_gone)
	FETCH_TMP=$t
	stage "copy|$(date +%s)"
	for name in "$NB_OPENWRT_BIOS" "$NB_OPENWRT_UEFI"; do
		ln "$DL/iso/$name" "$t/$name" 2>/dev/null ||
		    cp "$DL/iso/$name" "$t/$name" || { rm -rf "$t"; die "cannot copy $name"; }
		print "$(gzip -dc "$t/$name" | wc -c | tr -d ' ')" \
		    "$(gzip -dc "$t/$name" | sha256)" > "$t/$name.raw" &&
		    gzip -t "$t/$name" 2>/dev/null ||
		    { rm -rf "$t"; die "$name: gzip cannot unpack it"; }
	done
	chmod -R u+w,a+rX "$t"
	mkdir -p "$(dirname "$d")"
	mv "$t" "$d" || { rm -rf "$t"; die "cannot make $d"; }
	FETCH_TMP=""
	mark "$d" "$NB_OPENWRT_BIOS_SHA256 $NB_OPENWRT_UEFI_SHA256"
	say "  checked:    the BIOS and UEFI images unpack"
}
openwrt_fetch_say() { say "  $NB_OPENWRT_BIOS_URL"; say "  $NB_OPENWRT_UEFI_URL"; }

# OpenWrt's sha256sums, signed in sha256sums.asc by the release key (its
# usign signature is by a key for snapshot builds: not used, 22.11)
openwrt_verify() {
	typeset i name sum s
	say "OpenWrt $NB_OPENWRT_VERSION"
	stage signature
	vkey openwrt "$NB_OPENWRT_SIGNER" || { vbad "OpenWrt images: $VERR"; return; }
	vget "$NB_OPENWRT_SUMS_URL" || { vbad "OpenWrt images: $VERR"; return; }
	vget "$NB_OPENWRT_SUMS_URL.asc" || { vbad "OpenWrt images: $VERR"; return; }
	s=$VT/${NB_OPENWRT_SUMS_URL##*/}
	sqv "$VKEY" --signature-file "$s.asc" "$s" || {
		vbad "OpenWrt images: ${s##*/} has no good signature by $NB_OPENWRT_SIGNER"
		return
	}
	for i in BIOS UEFI; do
		eval "name=\$NB_OPENWRT_$i sum=\$NB_OPENWRT_${i}_SHA256"
		pinned "$s" "$sum" "$name" || {
			vbad "$name: its SHA256 in versions.conf is not in ${s##*/}"
			continue
		}
		vok "$name (${s##*/}, signed by $NB_OPENWRT_SIGNER)"
	done
}
openwrt_verify_say() {
	say "  OpenWrt $1: download $NB_OPENWRT_SUMS_URL and its .asc"
}
openwrt_verify_when() { print before; }
openwrt_needs_sq() { return 0; }

# openwrt_find [VERSION]: VERSION (25.12.6), the newest of a series (25.12),
# or the newest release (no release candidates), from the releases
# listing; the images' SHA256 from the signed sha256sums
openwrt_find() {
	typeset want=${1:-} v base sums i name sha size=0 n bios uefi bsha usha
	case $want in
	"" | [1-9]*.[0-9]* ) ;;
	*) die "OpenWrt $want: a version is like 25.12.6, a series like 25.12" ;;
	esac
	vkey openwrt "$NB_OPENWRT_SIGNER" || die "OpenWrt: $VERR"
	vget "$NB_OPENWRT_RELEASES/" releases.html || die "OpenWrt: $VERR"
	v=$(grep -oE 'href="[0-9]+\.[0-9]+\.[0-9]+/"' "$VT/releases.html" |
	    sed 's/^href="//; s/\/"$//' | awk -v w="$want" '
	    w == "" || $0 == w || index($0, w ".") == 1' |
	    sort -t. -k1,1n -k2,2n -k3,3n | tail -1)
	[ -n "$v" ] || die "OpenWrt${want:+ $want}: not in $NB_OPENWRT_RELEASES/"
	base=$NB_OPENWRT_RELEASES/$v/targets/x86/64
	vget "$base/sha256sums" || die "OpenWrt $v: $VERR"
	vget "$base/sha256sums.asc" || die "OpenWrt $v: $VERR"
	sqv "$VKEY" --signature-file "$VT/sha256sums.asc" "$VT/sha256sums" ||
	    die "OpenWrt $v: sha256sums has no good signature by $NB_OPENWRT_SIGNER"
	bios=openwrt-$v-x86-64-generic-squashfs-combined.img.gz
	uefi=openwrt-$v-x86-64-generic-squashfs-combined-efi.img.gz
	bsha=$(awk -v n="$bios" '$2 == n || $2 == "*" n { print $1 }' "$VT/sha256sums")
	usha=$(awk -v n="$uefi" '$2 == n || $2 == "*" n { print $1 }' "$VT/sha256sums")
	[ -n "$bsha" ] && [ -n "$usha" ] ||
	    die "OpenWrt $v: the signed sha256sums has no $bios or $uefi"
	for name in $bios $uefi; do
		n=$(remote_size "$base/$name")
		size=$((size + n))
	done
	C_VERSION=$v
	# The images, and their links in dl/openwrt (no room)
	C_DOWNLOAD=$size
	C_NEED=$size
	C_SIGNED="good: sha256sums, signed by $NB_OPENWRT_SIGNER"
	C_LINES="NB_OPENWRT_VERSION=$v
NB_OPENWRT_BIOS=$bios
NB_OPENWRT_BIOS_URL=$base/$bios
NB_OPENWRT_BIOS_SHA256=$bsha
NB_OPENWRT_UEFI=$uefi
NB_OPENWRT_UEFI_URL=$base/$uefi
NB_OPENWRT_UEFI_SHA256=$usha
NB_OPENWRT_SUMS_URL=$base/sha256sums"
}
openwrt_points() { :; }
openwrt_point_want() { release openwrt "$1"; }
# The newest release at OpenWrt: a new series (26.x) is named, not taken
# (D46: os add openwrt VERSION takes it)
openwrt_next_release() {
	openwrt_find > /dev/null
	print "found=$C_VERSION"
}
openwrt_iso_vars() {
	print "BIOS BIOS_SHA256 BIOS_URL UEFI UEFI_SHA256 UEFI_URL"
}
# Each image stays in dl/iso, linked into dl/openwrt/VERSION: no more
# room than the image (os_need)
openwrt_iso_use() { print link; }
openwrt_need() { :; }
openwrt_have() {
	fetched "$ROOT/dl/openwrt/$NB_OPENWRT_VERSION" \
	    "$NB_OPENWRT_BIOS_SHA256 $NB_OPENWRT_UEFI_SHA256"
}
openwrt_downloads() {
	print "openwrt/$NB_OPENWRT_VERSION"; print "iso/$NB_OPENWRT_BIOS"
	print "iso/$NB_OPENWRT_UEFI"
}
openwrt_import_name() {
	typeset v
	case $1 in
	openwrt-*-x86-64-generic-squashfs-combined.img.gz | \
	    openwrt-*-x86-64-generic-squashfs-combined-efi.img.gz) v=${1#openwrt-} ;;
	*) return 1 ;;
	esac
	print -r -- "${v%%-x86-64-*}"
}
openwrt_import_hint() { print openwrt-V-x86-64-generic-squashfs-combined.img.gz; }
