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
# share/os/freebsd.sh - what netboot knows of FreeBSD (3.3.0). netboot
# reads this file; it is not a command. openbsd.sh says what each function
# is. FreeBSD hosts boot iPXE, which boots netboot's install image over
# HTTP as a disk (sanboot). FreeBSD's loader loads the kernel and the
# image's root into RAM; the image's /etc/installerconfig fetches the
# host's answer file and runs bsdinstall with it (Phase 17).

freebsd_title() { print FreeBSD; }
freebsd_long_title() { print FreeBSD; }
freebsd_prefix() { print FREEBSD; }
freebsd_number() { print 5; }
freebsd_names() { :; }
# The release of a version: its major number (15). update goes from 15.1
# to 15.2; 16 comes beside it with os add (D9).
freebsd_release() { print -r -- "${1%%.*}"; }
freebsd_vars() { print VERSION ISO URL SHA256 ANNOUNCE_URL DISTS_URL; }
freebsd_derive() { :; }
# The OS whose installer carries this one: none (openwrt.sh has one)
freebsd_carrier() { :; }

freebsd_shared() { :; }
freebsd_required() {
	print www/freebsd/$1/install.iso www/freebsd/$1/dists/MANIFEST \
	    www/freebsd/$1/dists/base.txz www/freebsd/$1/dists/kernel.txz
}
freebsd_tops() { print "www/freebsd/$1"; }
freebsd_place() { print "freebsd/$1 www/freebsd/$1 ."; }
freebsd_placed() { :; }
freebsd_dl_path() { print -r -- "${2#www/}"; }
freebsd_dirs() { print www/freebsd/hosts; }
freebsd_host_dirs() { print www/freebsd/hosts; }
freebsd_version_dirs() { www_version_dirs "$1" freebsd; }
freebsd_own() { :; }

freebsd_switch_ref() { print -r -- "/freebsd/$1"; }
freebsd_bootfile() { print -r -- "$1/auto_install"; }
freebsd_addr_why() { :; }
freebsd_by_hand() { :; }
freebsd_disks() { print "ada0, nda0, vtbd0, da0"; }
freebsd_add_ask() { :; }
# The image takes no arguments: it fetches the host's answer file itself
freebsd_arm() { NB_OS_ARGS=""; }
freebsd_switch() { ipxe_switch "$4"; }
freebsd_answers() { print "www/freebsd/hosts/$1.installerconfig"; }
freebsd_erase_file() { print "www/hosts/$1.erase.sh"; }
freebsd_what() { erase_what "$1"; }
freebsd_render() {
	case $1 in
	*.installerconfig)
		render "$SHARE/templates/freebsd-host.installerconfig.in" "$2" ;;
	*.erase.sh) render "$SHARE/templates/erase-freebsd.sh.in" "$2" ;;
	esac
}
freebsd_answer_urls() { print "/freebsd/hosts/$1.installerconfig"; }
freebsd_sent_url() { print -r -- "${1#www/}"; }
# iPXE reads the image in ranges: the first request counts
freebsd_kernel_re() { print '/freebsd/[^/]*/install[.]iso$'; }
freebsd_host_values() {
	# The disk: none for "auto": erase-freebsd.sh finds the first one
	NB_FREEBSD_DISK=$NB_DISK
	[ "$NB_DISK" != auto ] || NB_FREEBSD_DISK=""
	export NB_FREEBSD_DISK
}

# ---------------------------------------------------------------------
# Downloads

# freebsd_fetch: the bootonly ISO, checked against versions.conf; its
# MANIFEST, and the dist sets that it names (base.txz, kernel.txz),
# checked against it; then netboot's install image, made from the ISO.
# The ISO goes once the image is made: nothing reads it again.
freebsd_fetch() {
	typeset d=$DL/freebsd/$NB_FREEBSD_VERSION iso=$DL/iso/$NB_FREEBSD_ISO t f sum
	heading "FreeBSD $NB_FREEBSD_VERSION"
	if fetched "$d" "$NB_FREEBSD_SHA256"; then
		say "  have:       the install image and the dist sets"
		oel_drop_dvd "$iso"
		return 0
	fi
	get "$NB_FREEBSD_URL" "$iso" "$NB_FREEBSD_SHA256"
	rm -rf "$d"
	mkdir -p "$d/dists"
	t=$(mktemp -d "$DL/tmp.XXXXXXXX") || die "mktemp"
	# A stop (Ctrl-C) removes it (fetch_tmp_gone)
	FETCH_TMP=$t
	# All of the ISO, with its modes, owners and links: it becomes the
	# installer's root
	mkdir "$t/root"
	ISO_PAX=-pe
	iso_copy "$iso" "$t/root" .
	ISO_PAX=""
	cp "$t/root/usr/freebsd-dist/MANIFEST" "$d/dists/MANIFEST" ||
	    { rm -rf "$t"; die "$NB_FREEBSD_ISO has no usr/freebsd-dist/MANIFEST"; }
	for f in base.txz kernel.txz; do
		sum=$(awk -v f="$f" '$1 == f { print $2 }' "$d/dists/MANIFEST")
		[ -n "$sum" ] || { rm -rf "$t"; die "the MANIFEST of $NB_FREEBSD_ISO has no $f"; }
		get "$NB_FREEBSD_DISTS_URL/$f" "$d/dists/$f" "$sum"
	done
	freebsd_image "$t/root" "$d/install.iso"
	rm -rf "$t"
	FETCH_TMP=""
	chmod -R u+w,a+rX "$d"
	mark "$d" "$NB_FREEBSD_SHA256"
	say "  made:       install.iso; dists: MANIFEST, base.txz, kernel.txz"
	oel_drop_dvd "$iso"
}

# freebsd_image TREE OUT: netboot's install image (17.3.3), from TREE, the
# vendor's bootonly ISO copied out
#   inner: TREE with etc/installerconfig, as a cd9660 image with the ISO's
#          own label, which its etc/fstab names; the loader loads it whole
#          into RAM and the kernel mounts it as the root
#   outer: a bootable cd9660 (BIOS cdboot, UEFI loader.efi) with boot/
#          and the inner image; iPXE sanboots it over HTTP
freebsd_image() {
	typeset tree=$1 out=$2 o label
	o=$(dirname "$tree")/outer
	label=$(awk '$2 == "/" { sub("^/dev/iso9660/", "", $1); print $1 }' "$tree/etc/fstab")
	[ -n "$label" ] || die "no root label in the ISO's etc/fstab"
	stage "copy|$(date +%s)"
	render "$SHARE/templates/freebsd-installerconfig.in" "$tree/etc/installerconfig"
	mkdir -p "$o/esp/EFI/BOOT" || die "cannot make $o"
	makefs -t cd9660 -o rockridge -o "label=$label" "$o/install.img" "$tree" \
	    > /dev/null || die "makefs of the install image failed"
	(cd "$tree" && pax -rw -pe boot "$o") || die "cannot copy boot/"
	cat >> "$o/boot/loader.conf" <<-EOF
	# netboot: the install image whole in RAM, as the root
	mfsroot_load="YES"
	mfsroot_type="md_image"
	mfsroot_name="/install.img"
	vfs.root.mountfrom="cd9660:/dev/iso9660/$label"
	EOF
	cp "$o/boot/loader.efi" "$o/esp/EFI/BOOT/BOOTX64.EFI" || die "no boot/loader.efi"
	makefs -t msdos -o fat_type=12 -s 4m "$o/efiboot.img" "$o/esp" > /dev/null ||
	    die "makefs of the EFI image failed"
	rm -rf "$o/esp"
	makefs -t cd9660 -o rockridge -o "label=NETBOOT_$label" \
	    -o "bootimage=i386;$o/boot/cdboot" -o no-emul-boot \
	    -o "bootimage=efi;$o/efiboot.img" -o no-emul-boot \
	    "$out.part" "$o" > /dev/null || die "makefs of $out failed"
	mv "$out.part" "$out"
	rm -rf "$o"
}
freebsd_fetch_say() {
	say "  $NB_FREEBSD_URL"
	say "  base.txz, kernel.txz from $NB_FREEBSD_DISTS_URL"
}

# The ISO's SHA256 is in FreeBSD's signed release announcement
freebsd_verify() {
	typeset iso=$NB_FREEBSD_ISO a
	say "FreeBSD $NB_FREEBSD_VERSION"
	stage signature
	vkey freebsd "$NB_FREEBSD_SIGNER" || { vbad "$iso: $VERR"; return; }
	vget "$NB_FREEBSD_ANNOUNCE_URL" || { vbad "$iso: $VERR"; return; }
	a=$VT/${NB_FREEBSD_ANNOUNCE_URL##*/}
	# Only the text that sq writes out is signed (oel9_verify)
	sqv "$VKEY" --cleartext --output "$a.signed" "$a" || {
		vbad "$iso: ${a##*/} has no good signature by $NB_FREEBSD_SIGNER"
		return
	}
	freebsd_pinned "$a.signed" "$NB_FREEBSD_SHA256" "$iso" || {
		vbad "$iso: its SHA256 in versions.conf is not in the signed text of ${a##*/}"
		return
	}
	vok "$iso (${a##*/}, signed by $NB_FREEBSD_SIGNER)"
}
# freebsd_pinned FILE SHA256 NAME: FILE has "SHA256 (NAME) = SHA256"
freebsd_pinned() {
	awk -v s="$2" -v n="($3)" '$1 == "SHA256" && $2 == n && $3 == "=" && $4 == s { f = 1 }
	    END { exit !f }' "$1"
}
freebsd_verify_say() { say "  FreeBSD $1: download $NB_FREEBSD_ANNOUNCE_URL"; }
freebsd_verify_when() { print before; }
freebsd_needs_sq() { return 0; }

# freebsd_find [VERSION]: VERSION (15.2), or the newest of the release of
# the version in use (15.x), from FreeBSD's signed announcements
freebsd_find() {
	typeset want=${1:-} major n v a iso sha size
	if [ -z "$want" ]; then
		v=${NB_FREEBSD_VERSION:-15.0}
		major=${v%%.*} n=${v#*.}
		while curl -fsSI "$NB_FREEBSD_RELEASES/$major.$((n + 1))R/announce.asc" \
		    > /dev/null 2>&1; do
			n=$((n + 1))
		done
		want=$major.$n
	fi
	case $want in
	[1-9]*.[0-9]*) ;;
	*) die "FreeBSD $want: a version is MAJOR.MINOR (15.1)" ;;
	esac
	a=$NB_FREEBSD_RELEASES/${want}R/announce.asc
	vkey freebsd "$NB_FREEBSD_SIGNER" || die "FreeBSD: $VERR"
	vget "$a" || die "FreeBSD $want: $VERR (is it out?)"
	sqv "$VKEY" --cleartext --output "$VT/announce.asc.signed" "$VT/announce.asc" ||
	    die "FreeBSD $want: announce.asc has no good signature by $NB_FREEBSD_SIGNER"
	iso=FreeBSD-$want-RELEASE-amd64-bootonly.iso
	sha=$(awk -v n="($iso)" '$1 == "SHA256" && $2 == n && $3 == "=" { print $4 }' \
	    "$VT/announce.asc.signed")
	[ -n "$sha" ] || die "FreeBSD $want: the signed announce.asc has no $iso"
	size=$(remote_size "$NB_FREEBSD_MIRROR/ISO-IMAGES/$want/$iso")
	C_VERSION=$want
	# The ISO, the dist sets (about 210 MB), the tree and the image
	C_DOWNLOAD=$((size + 210000000))
	C_NEED=$((size * 3 + 210000000))
	C_SIGNED="good: announce.asc, signed by $NB_FREEBSD_SIGNER"
	C_LINES="NB_FREEBSD_VERSION=$want
NB_FREEBSD_ISO=$iso
NB_FREEBSD_URL=$NB_FREEBSD_MIRROR/ISO-IMAGES/$want/$iso
NB_FREEBSD_SHA256=$sha
NB_FREEBSD_ANNOUNCE_URL=$a
NB_FREEBSD_DISTS_URL=$NB_FREEBSD_MIRROR/amd64/$want-RELEASE"
}
freebsd_points() { :; }
# The newest 15.x, whatever the version
freebsd_point_want() { :; }
# The next major release (16.0), if it is out
freebsd_next_release() {
	typeset m
	m=$(release freebsd "$(point_of freebsd)")
	curl -fsSI "$NB_FREEBSD_RELEASES/$((m + 1)).0R/announce.asc" > /dev/null 2>&1 ||
	    return 0
	freebsd_find $((m + 1)).0 > /dev/null
	print "found=$C_VERSION"
}
freebsd_iso_vars() { print "ISO SHA256 URL"; }
# The ISO goes once the image is made from it
freebsd_iso_use() { print dvd; }
# The dist sets (base.txz, kernel.txz, about 210 MB) are not in the ISO.
# What stays: the dist sets and the install image, which is the ISO's
# tree (os_need's C_KEEP) and its boot/ again (about 350 MB; 15.1: an ISO
# of 547 MB, an image of 892 MB). The image is made while the tree is there.
freebsd_need() {
	C_DOWNLOAD=$((C_DOWNLOAD + 210000000))
	C_NEED=$((C_NEED + C_KEEP + 350000000 + 210000000))
	C_KEEP=$((C_KEEP + 350000000 + 210000000))
}
freebsd_have() { fetched "$ROOT/dl/freebsd/$NB_FREEBSD_VERSION" "$NB_FREEBSD_SHA256"; }
freebsd_downloads() { print "freebsd/$NB_FREEBSD_VERSION"; }
freebsd_import_name() {
	typeset v
	case $1 in
	FreeBSD-*-RELEASE-amd64-bootonly.iso) v=${1#FreeBSD-} ;;
	*) return 1 ;;
	esac
	print -r -- "${v%-RELEASE-amd64-bootonly.iso}"
}
freebsd_import_hint() { print FreeBSD-V-RELEASE-amd64-bootonly.iso; }
