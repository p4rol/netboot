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
# share/os/openbsd.sh - what netboot knows of OpenBSD (3.2.0). netboot
# reads this file; it is not a command. Each OS file has the same set of
# functions, OS_NAME (HOOKS in netboot names them), which netboot calls by
# name. OpenBSD hosts boot OpenBSD's own loaders, not iPXE.

openbsd_title() { print OpenBSD; }
openbsd_long_title() { print OpenBSD; }
# The variables of each version start with NB_OPENBSD_
openbsd_prefix() { print OPENBSD; }
# The number in add's list, and the other names that the commands take
openbsd_number() { print 4; }
openbsd_names() { :; }
# openbsd_release VERSION: each version is a release (8.0)
openbsd_release() { print -r -- "$1"; }
# The NB_OPENBSD_ values of a version's record
openbsd_vars() { print VERSION URL; }
# The values that come from the version's own (derive_versions)
openbsd_derive() {
	[ -n "${NB_OPENBSD_VERSION:-}" ] || return 0
	NB_SITE_SET=site${NB_OPENBSD_VERSION%%.*}${NB_OPENBSD_VERSION#*.}.tgz
	# Where installed hosts get packages and patches: the mirrors the
	# downloads came from, not the server (A7)
	NB_OPENBSD_INSTALLURL=${NB_OPENBSD_URL%/$NB_OPENBSD_VERSION/*}
	[ "$NB_OPENBSD_INSTALLURL" != "$NB_OPENBSD_URL" ] ||
	    die "NB_OPENBSD_URL does not end in /$NB_OPENBSD_VERSION/ARCH"
	export NB_SITE_SET NB_OPENBSD_INSTALLURL
}
# The OS whose installer carries this one (OpenWrt: Alpine), which the server
# must serve too: none
openbsd_carrier() { :; }

# ---------------------------------------------------------------------
# The folder (16.3)

# The files that each folder needs when it serves OpenBSD: its loaders
openbsd_shared() {
	print tftp/openbsd/pxeboot tftp/openbsd/BOOTX64.EFI \
	    tftp/obsd-bios/auto_install tftp/obsd-uefi/auto_install tftp/bsd.rd \
	    tftp/etc/boot.conf
}
# openbsd_required VERSION: the files of one version (in its with_version)
openbsd_required() {
	typeset v=$1 o=www/pub/OpenBSD/$1/$NB_OPENBSD_ARCH
	print tftp/openbsd/$v/bsd.rd $o/SHA256.sig $o/bsd.rd \
	    $o/base${v%%.*}${v#*.}.tgz $o/index.txt $o/$NB_SITE_SET
}
# openbsd_tops VERSION: the folders of a version
openbsd_tops() { print "www/pub/OpenBSD/$1 tftp/openbsd/$1"; }
# openbsd_place VERSION: "FROM TOP SUB" for place_version: FROM under dl
# goes to SUB in the folder TOP
openbsd_place() {
	typeset arch=$NB_OPENBSD_ARCH
	print "openbsd/$1/$arch www/pub/OpenBSD/$1 $arch"
	print "openbsd/$1/$arch/bsd.rd tftp/openbsd/$1 bsd.rd"
}
# openbsd_placed DIR NEW SUB: after place_version links SUB into NEW. The
# sets get the site set, and index.txt names it.
openbsd_placed() {
	[ "$3" = "$NB_OPENBSD_ARCH" ] || return 0
	OWN_MODE=apply OWN_D=$1
	site_files "$2/$3" > /dev/null
}
# openbsd_dl_path VERSION PATH: where under dl the file PATH of a folder
# comes from
openbsd_dl_path() {
	case $2 in
	tftp/openbsd/$1/bsd.rd) print -r -- "openbsd/$1/$NB_OPENBSD_ARCH/bsd.rd" ;;
	www/pub/OpenBSD/*) print -r -- "openbsd/${2#www/pub/OpenBSD/}" ;;
	*) print -r -- "${2#www/}" ;;
	esac
}
# The folders that own_files makes, and those of the per-host files
openbsd_dirs() {
	print tftp/openbsd tftp/obsd-bios tftp/obsd-uefi tftp/etc \
	    www/obsd-bios www/obsd-uefi www/pub/OpenBSD
}
openbsd_host_dirs() { print www/obsd-bios www/obsd-uefi; }
# openbsd_version_dirs DIR: "openbsd VERSION PATH" for each version folder
openbsd_version_dirs() {
	typeset f
	for f in "$1/www/pub/OpenBSD"/* "$1/tftp/openbsd"/*; do
		[ -d "$f" ] || continue
		print -r -- "openbsd ${f##*/} ${f#$1/}"
	done
}

# openbsd_own DIR: OpenBSD's part of own_files: the newest version's
# loaders and bsd.rd, boot.conf, and each version's site set and
# index.txt. When netboot serves no OpenBSD, they go.
openbsd_own() {
	typeset d=$1 nv v t
	nv=$(versions_of openbsd | sed -n 1p)
	if [ -n "$nv" ]; then
		# OpenBSD hosts boot OpenBSD's own loaders, not iPXE: pxeboot gets
		# no packets through iPXE (rehearsal, 2026-11-30). The newest
		# version's loaders boot each version's bsd.rd (8.0's boot 7.9:
		# Phase 12). The name auto_install makes bsd.rd look for its
		# response file in www/obsd-FW.
		t=$ROOT/dl/openbsd/$nv/$NB_OPENBSD_ARCH
		own_link tftp/openbsd/pxeboot "$t/pxeboot"
		own_link tftp/openbsd/BOOTX64.EFI "$t/BOOTX64.EFI"
		own_link tftp/bsd.rd "$t/bsd.rd"
		own_sym tftp/obsd-bios/auto_install ../openbsd/pxeboot
		own_sym tftp/obsd-uefi/auto_install ../openbsd/BOOTX64.EFI
		# Everyone's boot.conf: the local disk. A host that waits to
		# install OpenBSD gets its own, tftp/IP/etc/boot.conf, which
		# tftpd -i sends it instead.
		render "$SHARE/templates/boot.conf.in" "$(own_new tftp/etc/boot.conf)"
		obsd_hints "$(own_new tftp/etc/boot.conf)"
		own_put tftp/etc/boot.conf
		for v in $(versions_of openbsd); do
			with_version openbsd $v openbsd_own_site "$d"
		done
	else
		for t in tftp/openbsd/pxeboot tftp/openbsd/BOOTX64.EFI tftp/bsd.rd \
		    tftp/obsd-bios/auto_install tftp/obsd-uefi/auto_install \
		    tftp/etc/boot.conf; do
			[ -e "$d/$t" ] || [ -L "$d/$t" ] || continue
			print -r -- "$t"
			[ $OWN_MODE = list ] || rm -f "$d/$t"
		done
	fi
}
# openbsd_own_site DIR: the site set and index.txt of a version (in its
# with_version), when its sets are in DIR
openbsd_own_site() {
	typeset o=$1/www/pub/OpenBSD/$NB_OPENBSD_VERSION/$NB_OPENBSD_ARCH
	[ ! -d "$o" ] || site_files "$o"
}

# site_files SETS: OpenBSD's installer has no doas.conf for the new user,
# so each version's sets get a site set whose install.site writes one
# (in its with_version). It holds only that script: tar keeps owners, and
# a "./" entry would give / to the user who built the folder. index.txt
# lists it, as the installer offers only what index.txt names: SETS gets
# its own index.txt, not the hard link into dl. The set is unsigned:
# install.conf allows that. Both are netboot's own files (own_files): a
# site set whose install.site is the same is left as it is.
site_files() {
	typeset o=$1 s=$NB_SITE_SET t
	t=$(mktemp -d /tmp/netboot-site.XXXXXXXX) || die "mktemp"
	render "$SHARE/templates/install.site.in" "$t/install.site"
	chmod 755 "$t/install.site"
	mkdir "$t/old"
	if [ -f "$o/$s" ] && (cd "$t/old" && tar -xzf "$o/$s" install.site) 2>/dev/null &&
	    cmp -s "$t/install.site" "$t/old/install.site" &&
	    grep -q " $s\$" "$o/index.txt" 2>/dev/null; then
		rm -rf "$t"
		return 0
	fi
	print -r -- "${o#$OWN_D/}/$s"
	if [ "$OWN_MODE" = apply ]; then
		(cd "$t" && tar -czf "$(tmp_name "$o/$s")" install.site) ||
		    { rm -rf "$t"; die "cannot make $o/$s"; }
		chmod 644 "$(tmp_name "$o/$s")"
		mv -f "$(tmp_name "$o/$s")" "$o/$s" || die "cannot write $o/$s"
		cp "$ROOT/dl/openbsd/$NB_OPENBSD_VERSION/$NB_OPENBSD_ARCH/index.txt" \
		    "$t/index.txt" || die "no index.txt of OpenBSD $NB_OPENBSD_VERSION in $ROOT/dl"
		(cd "$o" && ls -l "$s") >> "$t/index.txt"
		chmod 644 "$t/index.txt"
		cp -p "$t/index.txt" "$(tmp_name "$o/index.txt")" &&
		    mv -f "$(tmp_name "$o/index.txt")" "$o/index.txt" || die "cannot write $o/index.txt"
	fi
	rm -rf "$t"
}

# obsd_hints BOOT.CONF: after the line that names tftp:bsd.rd, a line for
# each older OpenBSD version, for an install by hand at the boot> prompt
# (2.14.0). boot shows 6 words after echo, and no comma.
obsd_hints() {
	typeset v lines=""
	for v in $(versions_of openbsd | sed 1d); do
		lines="$lines
echo To install $v type boot tftp:openbsd/$v/bsd.rd"
	done
	[ -n "$lines" ] || return 0
	# (In ENVIRON: awk -v refuses a newline in its value)
	NB_HINTS=${lines#?} awk '{ print }
	    /^echo .*tftp:bsd\.rd$/ { print ENVIRON["NB_HINTS"] }' \
	    "$1" > "$1.hints" && mv "$1.hints" "$1" || die "cannot write $1"
	chmod 644 "$1"
}

# ---------------------------------------------------------------------
# Hosts: add, install, check, watch

# openbsd_switch_ref VERSION: what a waiting host's switch names
openbsd_switch_ref() { print -r -- "openbsd/$1/bsd.rd"; }
# openbsd_bootfile FW: the boot file in dhcpd.conf (bios or uefi)
openbsd_bootfile() { print -r -- "obsd-$1/auto_install"; }
# Why a host must have a fixed address
openbsd_addr_why() {
	print "an OpenBSD host needs a fixed address, for its own boot.conf"
}
# openbsd_by_hand NAME: install -i. OpenBSD's own boot.conf, which every
# host gets, says how to start its installer by hand at the boot> prompt.
openbsd_by_hand() {
	die "$1: OpenBSD needs no -i. Start $1 from the network; at the" \
	    "boot> prompt, type boot tftp:bsd.rd (another version:" \
	    "boot tftp:openbsd/VERSION/bsd.rd)"
}
# Disk names, for add's question
openbsd_disks() { print "sd0, wd0"; }
# add's other questions: none
openbsd_add_ask() { :; }
# openbsd_arm MACH: install's values for the templates (after use_version)
openbsd_arm() {
	NB_OBSD_RD=openbsd/$NB_OPENBSD_VERSION/bsd.rd
	NB_OS_ARGS=""
	export NB_OBSD_RD
}
# openbsd_switch FW ADDR MAC MACH: the URL whose fetch starts the install,
# then the files, the switch first. tftpd sends tftp/IP/etc/boot.conf
# unlogged; httpd logs the response file.
openbsd_switch() {
	print "obsd-$1/$3-install.conf"
	print "tftp/$2/etc/boot.conf"
	print "www/obsd-$1/$3-install.conf"
}
# The response file is in the switch's files. OpenBSD's autoinstall has no
# step before it partitions: no erase script. With -U yes (3.5.0) the
# host's hosts/NAME.update: install.site, the same for every host, fetches
# it at the end of the install, and updates when it is there. It is an
# answer file: it stays until it is fetched.
openbsd_answers() {
	[ "$NB_UPDATE" != yes ] || print "www/hosts/$NB_NAME.update"
}
openbsd_erase_file() { :; }
openbsd_what() { print "the installer partitions it again"; }
# openbsd_render REL FILE: make a host's file
openbsd_render() {
	case $1 in
	*/boot.conf) render "$SHARE/templates/boot-armed.conf.in" "$2" ;;
	*-install.conf) render "$SHARE/templates/install.conf.in" "$2" ;;
	*.update) render "$SHARE/templates/openbsd-update.in" "$2" ;;
	esac
}
# openbsd_answer_urls MACH MAC: the paths of its answer files (watch)
openbsd_answer_urls() { print "/obsd-bios/$2-install.conf /obsd-uefi/$2-install.conf"; }
# openbsd_sent_url REL: the request in httpd's log that shows that the
# host's file REL (www/...) was fetched (reap): its own path (3.6.0;
# Proxmox VE's answer file comes by POST, from cgi/)
openbsd_sent_url() { print -r -- "${1#www/}"; }
# The paths of the kernel (watch): tftpd's log has bsd.rd
openbsd_kernel_re() { :; }
# The answer file's values: host_values sets H_ and NB_DISK first
openbsd_host_values() {
	if [ -n "$H_PROXY" ]; then
		NB_OBSD_PROXY=$H_PROXY
	else
		NB_OBSD_PROXY=none
	fi
	if [ -n "$H_PASSWORD" ]; then
		NB_OBSD_USER_PASSWORD=$H_PASSWORD
	else
		NB_OBSD_USER_PASSWORD="*************"
	fi
	# No answer takes the installer's default, the first disk
	if [ "$NB_DISK" = auto ]; then
		NB_OBSD_DISK_LINE=""
	else
		NB_OBSD_DISK_LINE="Which disk is the root disk = $NB_DISK"
	fi
	export NB_OBSD_PROXY NB_OBSD_USER_PASSWORD NB_OBSD_DISK_LINE
}

# ---------------------------------------------------------------------
# Downloads: fetch, verify, update, import

# The signify key of the OpenBSD release, which the release before it has.
obsd_key() {
	typeset v=$NB_OPENBSD_VERSION
	print "$SIGNIFY_KEYS/openbsd-${v%%.*}${v#*.}-base.pub"
}
# obsd_files SIG: the files that SHA256.sig names, but the disk images,
# which netboot does not use.
obsd_files() {
	sed -n 's/^SHA256 (\(.*\)) = .*/\1/p' "$1" | grep -vE '\.(iso|img)$'
}

openbsd_fetch() {
	typeset d=$DL/openbsd/$NB_OPENBSD_VERSION/$NB_OPENBSD_ARCH f files
	typeset v=$NB_OPENBSD_VERSION key n i
	key=$(obsd_key)
	heading "OpenBSD $v $NB_OPENBSD_ARCH"
	mkdir -p "$d"
	curl -fsSL -o "$d/SHA256.sig.new" "$NB_OPENBSD_URL/SHA256.sig" ||
	    die "cannot download $NB_OPENBSD_URL/SHA256.sig"
	if fetched "$d" "$(sha256 -q "$d/SHA256.sig.new")"; then
		rm "$d/SHA256.sig.new"
		say "  have:       every file, checked"
		return 0
	fi
	mv "$d/SHA256.sig.new" "$d/SHA256.sig"
	files=$(obsd_files "$d/SHA256.sig")
	n=$(print $files index.txt | wc -w | tr -d ' ') i=0
	for f in $files index.txt; do
		i=$((i + 1))
		[ -f "$d/$f" ] && continue
		stage "file|$i|$n|$f"
		curl -fsSL $(rate) -o "$d/$f" \
		    "$NB_OPENBSD_URL/$f" || die "cannot download $f"
		[ -z "${DONE_FILE:-}" ] || stat -f %z "$d/$f" >> "$DONE_FILE"
	done
	stage signature
	(cd "$d" && signify -C -p "$key" -x SHA256.sig $files) >/dev/null ||
	    die "OpenBSD: signify -C failed in $d"
	chmod -R a+rX "$d"
	mark "$d" "$(sha256 -q "$d/SHA256.sig")"
	say "  checked:    $(print $files | wc -w | tr -d ' ') files (signify)"
}
# openbsd_fetch_say VERSION: what fetch -n would download
openbsd_fetch_say() { say "  OpenBSD $1 from $NB_OPENBSD_URL"; }

# The sets that fetch keeps, with signify, as fetch checks them.
openbsd_verify() {
	typeset d=$ROOT/dl/openbsd/$NB_OPENBSD_VERSION/$NB_OPENBSD_ARCH key files
	key=$(obsd_key)
	say "OpenBSD $NB_OPENBSD_VERSION $NB_OPENBSD_ARCH"
	[ -f "$d/SHA256.sig" ] ||
	    { vbad "OpenBSD sets: no $d/SHA256.sig (fetch them first)"; return; }
	files=$(obsd_files "$d/SHA256.sig")
	[ -n "$files" ] || { vbad "OpenBSD sets: $d/SHA256.sig names no file"; return; }
	(cd "$d" && signify -C -p "$key" -x SHA256.sig $files) >/dev/null 2>&1 ||
	    { vbad "OpenBSD sets: signify -C with $key failed in $d"; return; }
	vok "$(print $files | wc -w | tr -d ' ') OpenBSD files (SHA256.sig, signify with ${key##*/})"
}
# openbsd_verify_say VERSION: what verify -n would check
openbsd_verify_say() {
	say "  OpenBSD $1: the sets in $ROOT/dl, with signify and $(obsd_key)"
}
# When obtain checks the signature: fetch checks it (signify)
openbsd_verify_when() { print none; }
# verify needs no sq: signify is in base
openbsd_needs_sq() { return 1; }

# openbsd_find [VERSION]: VERSION, or the release after the newest that
# netboot serves (8.0, 8.1 ... 8.9, 9.0), if it is out. Its signify key
# comes with the release before it.
openbsd_find() {
	typeset v=${1:-} major minor key url cur
	cur=$(point_of openbsd)
	if [ -z "$v" ]; then
		major=${cur%%.*} minor=${cur#*.}
		if [ "$minor" = 9 ]; then
			v=$((major + 1)).0
		else
			v=$major.$((minor + 1))
		fi
	fi
	url=$NB_OPENBSD_MIRROR/$v/$NB_OPENBSD_ARCH
	if ! vget "$url/SHA256.sig"; then
		C_VERSION=$cur C_LINES="" C_NEED=0
		say "OpenBSD $v is not out ($url/SHA256.sig)"
		return 0
	fi
	key=$SIGNIFY_KEYS/openbsd-${v%%.*}${v#*.}-base.pub
	[ -f "$key" ] || die "OpenBSD $v: no $key. Each OpenBSD release has" \
	    "the key of the next one: upgrade the server first"
	signify -V -e -p "$key" -x "$VT/SHA256.sig" -m "$VT/SHA256" >/dev/null 2>&1 ||
	    die "OpenBSD $v: SHA256.sig has no good signature by $key"
	C_VERSION=$v
	C_NEED=1500000000
	C_DOWNLOAD=1000000000
	C_SIGNED="good: SHA256.sig, signify with ${key##*/}"
	C_LINES="NB_OPENBSD_VERSION=$v
NB_OPENBSD_URL=$url"
}
# No point releases: why update stops
openbsd_points() {
	print "OpenBSD has no point releases: syspatch updates an" \
	    "installed host. A new release comes beside the others:" \
	    "doas netboot os add openbsd VERSION"
	return 1
}
# openbsd_point_want VERSION: not used (no point releases)
openbsd_point_want() { print -r -- "$1"; }
# A newer release than the newest that netboot serves: "found=V"
openbsd_next_release() {
	openbsd_find > /dev/null
	[ -z "$C_LINES" ] || print "found=$C_VERSION"
}
# The ISO images of a version: none (sets). Their settings: "NAME SHA256 URL"
openbsd_iso_vars() { :; }
openbsd_iso_use() { :; }
# openbsd_need: add to C_DOWNLOAD, C_NEED and C_KEEP what a version
# downloads outside its ISO images: its sets, about 1 GB (the server does
# not say)
openbsd_need() {
	C_DOWNLOAD=$((C_DOWNLOAD + 1000000000))
	C_NEED=$((C_NEED + 1000000000))
	C_KEEP=$((C_KEEP + 1000000000))
}
# The version in use is in dl, complete (fetch marked it)
openbsd_have() {
	[ -f "$ROOT/dl/openbsd/$NB_OPENBSD_VERSION/$NB_OPENBSD_ARCH/.fetched" ]
}
# The paths under dl of the version in use
openbsd_downloads() { print "openbsd/$NB_OPENBSD_VERSION"; }
# openbsd_import_name NAME: import takes no OpenBSD file
openbsd_import_name() { return 1; }
openbsd_import_hint() { :; }
