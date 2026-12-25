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
# share/os/proxmox.sh - what netboot knows of Proxmox VE (3.6.0). netboot
# reads this file; it is not a command. openbsd.sh says what each function
# is. Proxmox VE hosts boot iPXE, which loads the installer's kernel and
# initrd, and then the whole ISO as a second initrd (/proxmox.iso), which
# the initrd's init mounts (Phase 19). The ISO is
# the vendor's without boot/, with auto-installer-mode.toml added: that
# file names the server's answer script, so each folder has its own ISO (its
# server), made by own_files from the tree that fetch keeps in dl. The
# installer POSTs the host's MACs to the script (cgi/proxmox-answer),
# which sends cgi/proxmox/hosts/MAC.toml.

proxmox_title() { print "Proxmox VE"; }
proxmox_long_title() { print "Proxmox VE"; }
proxmox_prefix() { print PROXMOX; }
proxmox_number() { print 6; }
proxmox_names() { print pve; }
# The release of a version: the version itself (3.6.3; before, its major
# number). Each 9.x is served on its own, beside the others: os add adds
# one, and update has nothing to do (proxmox_points). A record of 3.6.0 to
# 3.6.2 names only the major (9): point_of takes the newest 9.x for it.
proxmox_release() {
	case $1 in
	*.*) release_xy "$1" ;;
	*) print -r -- "$1" ;;
	esac
}
proxmox_vars() { print VERSION ISO URL SHA256 SUMS_URL; }
proxmox_derive() { :; }
# The OS whose installer carries this one: none (openwrt.sh has one)
proxmox_carrier() { :; }

proxmox_shared() { :; }
proxmox_required() {
	print www/proxmox/$1/vmlinuz www/proxmox/$1/initrd.img
}
proxmox_tops() { print "www/proxmox/$1"; }
# Only the kernel and initrd are placed: the tree stays in dl, and each
# folder's ISO is netboot's own file (proxmox_own)
proxmox_place() { print "proxmox/$1/boot www/proxmox/$1 ."; }
proxmox_placed() { :; }
proxmox_dl_path() {
	case $2 in
	www/proxmox/$1/*) print -r -- "proxmox/$1/boot/${2#www/proxmox/$1/}" ;;
	*) print -r -- "${2#www/}" ;;
	esac
}
proxmox_dirs() { print www/proxmox/hosts www/proxmox/iso cgi/proxmox/hosts; }
proxmox_host_dirs() { print www/proxmox/hosts cgi/proxmox/hosts; }
# Not hosts/ nor iso/: those are no versions
proxmox_version_dirs() {
	typeset f
	for f in "$1/www/proxmox"/*; do
		[ -d "$f" ] || continue
		case ${f##*/} in
		hosts | iso) ;;
		*) print -r -- "proxmox ${f##*/} www/proxmox/${f##*/}" ;;
		esac
	done
}

# proxmox_own DIR: Proxmox's part of own_files
#  - the answer script's folder, cgi/: slowcgi chroots into it, and runs
#    the script as www (slowcgi runs, served or not). It holds
#    the script, the three programs that it runs (static in OpenBSD), and
#    the answer files of the hosts that wait to install.
#  - for each version: www/proxmox/iso/VERSION.iso, the ISO with this
#    folder's answer URL, and VERSION.mode, its mode file. A mode file
#    that differs (another server) or a missing ISO: the ISO is made
#    again (makefs, about 30 s). The ISOs of versions not served go.
proxmox_own() {
	typeset d=$1 v f p
	for p in sh dd cat; do
		own_copy cgi/bin/$p "${NB_CGI_BIN:-/bin}/$p" 555
	done
	own_copy cgi/proxmox-answer "$SHARE/cgi/proxmox-answer" 555
	# with_version runs it in a ( ): its die ends only that (3.6.0 tests)
	for v in $(versions_of proxmox); do
		with_version proxmox $v proxmox_own_iso "$d" || exit 1
	done
	for f in "$d"/www/proxmox/iso/*; do
		[ -e "$f" ] || continue
		v=${f##*/}
		v=${v%.*}
		# versions_of gives one version a line, and has matches words
		# between spaces: with two versions or more, no ISO matched,
		# so each refresh made them and then removed them (3.6.5;
		# a server, since os add proxmox 9.1 on 2026-12-11)
		has "$(print $(versions_of proxmox))" "$v" && continue
		print -r -- "${f#$d/}"
		[ $OWN_MODE = list ] || rm -f "$f"
	done
}
# proxmox_own_iso DIR: the ISO of one version (in its with_version)
proxmox_own_iso() {
	typeset d=$1 v=$NB_PROXMOX_VERSION iso mode tree new=0 m
	iso=www/proxmox/iso/$v.iso mode=www/proxmox/iso/$v.mode
	tree=$ROOT/dl/proxmox/$v/tree
	m=$(own_new $mode)
	proxmox_mode > "$m"
	[ -f "$d/$mode" ] && cmp -s "$m" "$d/$mode" || new=1
	[ -f "$d/$iso" ] || new=1
	if [ $new = 1 ]; then
		print -r -- "$iso"
		# A stop here leaves no new mode file in the folder (3.6.0 tests)
		if [ $OWN_MODE = apply ]; then
			[ -d "$tree" ] || { rm -f "$m"
			    die "no $tree: download Proxmox VE $v first (doas netboot fetch)"; }
			proxmox_iso "$tree" "$m" "$(tmp_name "$d/$iso")" ||
			    { rm -f "$m"; die "cannot make $d/$iso"; }
			mv -f "$(tmp_name "$d/$iso")" "$d/$iso" ||
			    { rm -f "$m"; die "cannot write $d/$iso"; }
		fi
	fi
	own_put $mode
}
# The mode file: the installer fetches its answer by POST from this URL
proxmox_mode() {
	print 'mode = "http"'
	print 'partition_label = "proxmox-ais"'
	print ''
	print '[http]'
	print "url = \"http://$NB_SERVER/proxmox/answer\""
}
# proxmox_iso TREE MODE OUT: the ISO that the initrd mounts: TREE (the
# vendor's ISO without boot/) and the mode file, as a cd9660 file system
# with Rock Ridge (names, modes, links) and the vendor's label. No boot
# record: iPXE loads it as a file, not as a disk.
proxmox_iso() {
	typeset tree=$1 mode=$2 out=$3 t
	t=$(mktemp -d "$(dirname "$out")/.iso.XXXXXXXX") || return 1
	# The tree by hard links (no copy), and the mode file
	if ! { (cd "$tree" && pax -rwl . "$t") &&
	    cp "$mode" "$t/auto-installer-mode.toml" &&
	    chmod 444 "$t/auto-installer-mode.toml" &&
	    makefs -t cd9660 -o rockridge -o label=PVE "$out" "$t" > /dev/null; }; then
		rm -rf "$t"
		rm -f "$out"
		return 1
	fi
	rm -rf "$t"
	chmod 644 "$out"
}

# ---------------------------------------------------------------------
# Hosts: add, install, check, watch

proxmox_switch_ref() { print -r -- "/proxmox/$1"; }
proxmox_bootfile() { print -r -- "$1/auto_install"; }
proxmox_addr_why() { :; }
# install -i: the installer without proxmox-start-auto-installer, which
# asks its usual questions
proxmox_by_hand() { :; }
proxmox_disks() { print "sda, nvme0n1, vda"; }
# add (19.6, 19.7, D28): the answer file names its disk (there is no
# "first disk"), the installer erases that disk itself (quick), and the
# web page needs a password. add's own values, which it reads after this.
proxmox_add_ask() {
	add_need_disk=1 add_need_pw=1 add_erase_only=quick
	add_root="root: the same password and key"
}
proxmox_arm() { NB_OS_ARGS="proxmox-start-auto-installer"; }
proxmox_switch() { ipxe_switch "$4"; }
# The answer file comes by POST, which httpd's log does not show with the
# MAC; the installer GETs the first-boot script at once after it
# (proxmox_sent_url)
proxmox_answers() {
	print "cgi/proxmox/hosts/$1.toml www/proxmox/hosts/$1.firstboot.sh"
}
# No erase script: Proxmox's installer has no step before it partitions,
# and erases the disk it is given itself (wipe_disk, 19.7)
proxmox_erase_file() { :; }
proxmox_what() { print "the installer wipes it: a quick erase"; }
proxmox_render() {
	case $1 in
	*.toml) render "$SHARE/templates/proxmox-answer.toml.in" "$2" ;;
	*.firstboot.sh) render "$SHARE/templates/proxmox-firstboot.sh.in" "$2" ;;
	esac
}
proxmox_answer_urls() { print "/proxmox/hosts/$1.firstboot.sh"; }
# proxmox_sent_url REL: the request in httpd's log that shows REL was
# fetched. The answer file: the first-boot script that it names, which the
# installer GETs right after its POST (spike P0, G40).
proxmox_sent_url() {
	case $1 in
	cgi/proxmox/hosts/*.toml)
		typeset m=${1##*/}
		print -r -- "proxmox/hosts/${m%.toml}.firstboot.sh" ;;
	*) print -r -- "${1#www/}" ;;
	esac
}
proxmox_kernel_re() { print '/proxmox/[^/]*/vmlinuz$'; }
proxmox_host_values() {
	typeset k r
	# Its answer file names the disk: a host with disk=auto (the
	# inventory's) installs only by hand (install -i: no NB_OS_ARGS)
	[ "$NB_OS" != proxmox ] || [ -z "$NB_OS_ARGS" ] ||
	    [ "$NB_DISK" != auto ] || die "$NB_NAME: Proxmox VE needs the" \
	    "disk's name, not auto (its record or the inventory: disk=vda)"
	# Proxmox's names of the keyboards: en-us, en-gb, de, fr, ...
	case $NB_KEYMAP in
	us) k=en-us ;;
	uk | gb) k=en-gb ;;
	*) k=$NB_KEYMAP ;;
	esac
	# The country: the region of the locale (en_GB.UTF-8: gb)
	r=${NB_LOCALE%%.*}
	r=${r#*_}
	NB_PROXMOX_KEYBOARD=$k
	NB_PROXMOX_COUNTRY=$(print -r -- "$r" | tr A-Z a-z)
	# No password (a rehearsal host of the inventory; add asks for one):
	# root's is locked, and the key logs in
	NB_PROXMOX_ROOT_HASH=${H_PASSWORD:-!}
	NB_PROXMOX_DISK=$NB_DISK
	export NB_PROXMOX_KEYBOARD NB_PROXMOX_COUNTRY NB_PROXMOX_ROOT_HASH
	export NB_PROXMOX_DISK
}

# ---------------------------------------------------------------------
# Downloads: fetch, verify, update, import

# proxmox_fetch: the ISO, checked against versions.conf; its kernel and
# initrd as they are (boot/linux26, boot/initrd.img), and the rest of it,
# the tree that each folder's ISO is made from. The ISO goes once its
# files are copied out.
proxmox_fetch() {
	typeset d=$DL/proxmox/$NB_PROXMOX_VERSION iso=$DL/iso/$NB_PROXMOX_ISO t
	heading "Proxmox VE $NB_PROXMOX_VERSION"
	if fetched "$d" "$NB_PROXMOX_SHA256"; then
		say "  have:       the kernel, the initrd and the ISO's tree"
		oel_drop_dvd "$iso"
		return 0
	fi
	get "$NB_PROXMOX_URL" "$iso" "$NB_PROXMOX_SHA256"
	rm -rf "$d"
	t=$(mktemp -d "$DL/tmp.XXXXXXXX") || die "mktemp"
	# A stop (Ctrl-C) removes it (fetch_tmp_gone)
	FETCH_TMP=$t
	mkdir "$t/tree" "$t/boot"
	# With modes and links: it becomes the installer's ISO again
	ISO_PAX=-pe
	iso_copy "$iso" "$t/tree" .
	ISO_PAX=""
	mv "$t/tree/boot/linux26" "$t/boot/vmlinuz" &&
	    mv "$t/tree/boot/initrd.img" "$t/boot/initrd.img" ||
	    { rm -rf "$t"; die "$NB_PROXMOX_ISO has no boot/linux26 and boot/initrd.img"; }
	[ -f "$t/tree/.cd-info" ] && [ -f "$t/tree/pve-installer.squashfs" ] ||
	    { rm -rf "$t"; die "$NB_PROXMOX_ISO is not a Proxmox VE installer ISO"; }
	rm -rf "$t/tree/boot"
	chmod -R u+w,a+rX "$t"
	mkdir -p "$(dirname "$d")"
	mv "$t" "$d" || { rm -rf "$t"; die "cannot make $d"; }
	FETCH_TMP=""
	mark "$d" "$NB_PROXMOX_SHA256"
	say "  extracted:  the kernel, the initrd and the ISO's tree, $(du -sh "$d" | cut -f1)"
	oel_drop_dvd "$iso"
}
proxmox_fetch_say() { say "  $NB_PROXMOX_URL"; }

# The ISO's SHA256 is in SHA256SUMS, which Proxmox's release key signs
# (SHA256SUMS.asc; the key of the release before signs it too)
proxmox_verify() {
	typeset iso=$NB_PROXMOX_ISO s
	say "Proxmox VE $NB_PROXMOX_VERSION"
	stage signature
	vkey proxmox "$NB_PROXMOX_SIGNER" || { vbad "$iso: $VERR"; return; }
	vget "$NB_PROXMOX_SUMS_URL" || { vbad "$iso: $VERR"; return; }
	vget "$NB_PROXMOX_SUMS_URL.asc" || { vbad "$iso: $VERR"; return; }
	s=$VT/${NB_PROXMOX_SUMS_URL##*/}
	sqv "$VKEY" --signature-file "$s.asc" "$s" || {
		vbad "$iso: ${s##*/} has no good signature by $NB_PROXMOX_SIGNER"
		return
	}
	pinned "$s" "$NB_PROXMOX_SHA256" "$iso" || {
		vbad "$iso: its SHA256 in versions.conf is not in ${s##*/}"
		return
	}
	vok "$iso (${s##*/}, signed by $NB_PROXMOX_SIGNER)"
}
proxmox_verify_say() {
	say "  Proxmox VE $1: download $NB_PROXMOX_SUMS_URL and its .asc"
}
proxmox_verify_when() { print before; }
proxmox_needs_sq() { return 0; }

# proxmox_find [VERSION]: VERSION (9.4), or the newest version, from the
# mirror's listing; its SHA256 from the signed SHA256SUMS. A respin
# (9.3-2) of a version is not a new version: the newest respin counts.
proxmox_find() {
	typeset want=${1:-} iso sha size v s
	case $want in
	"" | [1-9]*.[0-9]*) ;;
	*) die "Proxmox VE $want: a version is MAJOR.MINOR (9.3)" ;;
	esac
	vkey proxmox "$NB_PROXMOX_SIGNER" || die "Proxmox VE: $VERR"
	vget "$NB_PROXMOX_MIRROR/" listing.html || die "Proxmox VE: $VERR"
	iso=$(proxmox_isos "$VT/listing.html" | awk -v w="$want" 'w == "" || $2 == w' |
	    tail -1 | cut -d' ' -f1)
	[ -n "$iso" ] || die "Proxmox VE${want:+ $want}: no ISO in $NB_PROXMOX_MIRROR/"
	vget "$NB_PROXMOX_MIRROR/SHA256SUMS" || die "Proxmox VE: $VERR"
	vget "$NB_PROXMOX_MIRROR/SHA256SUMS.asc" || die "Proxmox VE: $VERR"
	sqv "$VKEY" --signature-file "$VT/SHA256SUMS.asc" "$VT/SHA256SUMS" ||
	    die "Proxmox VE: SHA256SUMS has no good signature by $NB_PROXMOX_SIGNER"
	s=$VT/SHA256SUMS
	sha=$(awk -v n="$iso" '$2 == n || $2 == "*" n { print $1 }' "$s")
	[ -n "$sha" ] || die "Proxmox VE: the signed SHA256SUMS has no $iso"
	v=${iso#proxmox-ve_}
	v=${v%-*.iso}
	size=$(remote_size "$NB_PROXMOX_MIRROR/$iso")
	C_VERSION=$v
	# The ISO, its tree, and the ISO that the server's folder is made of it
	C_DOWNLOAD=$size
	C_NEED=$((size * 3))
	C_SIGNED="good: SHA256SUMS, signed by $NB_PROXMOX_SIGNER"
	C_LINES="NB_PROXMOX_VERSION=$v
NB_PROXMOX_ISO=$iso
NB_PROXMOX_URL=$NB_PROXMOX_MIRROR/$iso
NB_PROXMOX_SHA256=$sha
NB_PROXMOX_SUMS_URL=$NB_PROXMOX_MIRROR/SHA256SUMS"
}
# proxmox_isos LISTING: "ISO VERSION RESPIN" for each amd64 installer ISO
# in the listing, oldest first
proxmox_isos() {
	grep -oE 'proxmox-ve_[0-9]+\.[0-9]+-[0-9]+\.iso' "$1" | sort -u |
	    awk '{ v = $0; sub(/^proxmox-ve_/, "", v); sub(/\.iso$/, "", v)
		r = v; sub(/^.*-/, "", r); sub(/-.*$/, "", v)
		split(v, a, "."); print $0, v, r, a[1], a[2] }' |
	    sort -n -k4,4 -k5,5 -k3,3 | cut -d' ' -f1-3
}
# No point releases (3.6.3): each version is a release of its own, as
# OpenBSD's are; apt updates an installed host
proxmox_points() {
	print "Proxmox VE has no point releases here: each version (9.3, 9.4)" \
	    "comes beside the others: doas netboot os add proxmox VERSION." \
	    "apt updates an installed host."
	return 1
}
# proxmox_point_want VERSION: not used (no point releases)
proxmox_point_want() { print -r -- "$1"; }
# The newest version at the mirror: "found=V" (update says whether it is
# newer than the newest that netboot serves)
proxmox_next_release() {
	proxmox_find > /dev/null
	[ -z "$C_LINES" ] || print "found=$C_VERSION"
}
proxmox_iso_vars() { print "ISO SHA256 URL"; }
# The ISO goes once its files are copied out
proxmox_iso_use() { print dvd; }
# What stays: the tree (os_need's C_KEEP, about the ISO's size) and the
# ISO of this server's folder, made from it (as much again)
proxmox_need() {
	C_NEED=$((C_NEED + C_KEEP))
	C_KEEP=$((C_KEEP * 2))
}
proxmox_have() { fetched "$ROOT/dl/proxmox/$NB_PROXMOX_VERSION" "$NB_PROXMOX_SHA256"; }
proxmox_downloads() { print "proxmox/$NB_PROXMOX_VERSION"; }
proxmox_import_name() {
	typeset v
	case $1 in
	proxmox-ve_[0-9]*.[0-9]*-[0-9]*.iso) v=${1#proxmox-ve_} ;;
	*) return 1 ;;
	esac
	case $v in *-arm64.iso) return 1 ;; esac
	print -r -- "${v%-*.iso}"
}
proxmox_import_hint() { print proxmox-ve_V-R.iso; }
