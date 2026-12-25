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
# share/os/alpine.sh - what netboot knows of Alpine Linux (3.2.0).
# netboot reads this file; it is not a command. openbsd.sh says what each
# function is. Alpine hosts boot iPXE, which loads Alpine's netboot files;
# the host's apkovl starts the install.

alpine_title() { print Alpine; }
alpine_long_title() { print "Alpine Linux"; }
alpine_prefix() { print ALPINE; }
alpine_number() { print 3; }
alpine_names() { :; }
# The release of a version: its branch (3.25)
alpine_release() { release_xy "$1"; }
alpine_vars() {
	print VERSION NETBOOT NETBOOT_URL NETBOOT_SHA256 EXTENDED \
	    EXTENDED_URL EXTENDED_SHA256
}
alpine_derive() {
	[ -n "${NB_ALPINE_NETBOOT_URL:-}" ] || return 0
	# https://dl-cdn.alpinelinux.org/alpine/v3.25
	NB_ALPINE_MIRROR=${NB_ALPINE_NETBOOT_URL%%/releases/*}
	[ "$NB_ALPINE_MIRROR" != "$NB_ALPINE_NETBOOT_URL" ] ||
	    die "NB_ALPINE_NETBOOT_URL has no /releases/"
	export NB_ALPINE_MIRROR
}
# The OS whose installer carries this one: none (openwrt.sh has one)
alpine_carrier() { :; }

alpine_shared() { :; }
alpine_required() {
	print www/alpine/$1/netboot/vmlinuz-lts \
	    www/alpine/$1/netboot/initramfs-lts www/alpine/$1/netboot/modloop-lts \
	    www/alpine/$1/apks/x86_64/APKINDEX.tar.gz
}
alpine_tops() { print "www/alpine/$1"; }
alpine_place() { print "alpine/$1 www/alpine/$1 ."; }
alpine_placed() { :; }
alpine_dl_path() { print -r -- "${2#www/}"; }
alpine_dirs() { print www/alpine/hosts; }
alpine_host_dirs() { print www/alpine/hosts; }
alpine_version_dirs() { www_version_dirs "$1" alpine; }
alpine_own() { :; }

alpine_switch_ref() { print -r -- "/alpine/$1"; }
alpine_bootfile() { print -r -- "$1/auto_install"; }
alpine_addr_why() { :; }
alpine_by_hand() { :; }
alpine_disks() { print "sda, nvme0n1, vda"; }
alpine_add_ask() { :; }
alpine_arm() { NB_OS_ARGS="apkovl=\${base}/alpine/hosts/$1.apkovl.tar.gz"; }
alpine_switch() { ipxe_switch "$4"; }
alpine_answers() { print "www/alpine/hosts/$1.apkovl.tar.gz"; }
alpine_erase_file() { print "www/hosts/$1.erase.sh"; }
alpine_what() { erase_what "$1"; }
alpine_render() {
	typeset t
	case $1 in
	*.apkovl.tar.gz)
		t=$(mktemp -d /tmp/netboot-apkovl.XXXXXXXX) || die "mktemp"
		mkdir -p "$t/etc/local.d" "$t/etc/netboot" \
		    "$t/etc/runlevels/default"
		render "$SHARE/templates/alpine-install.start.in" \
		    "$t/etc/local.d/netboot-install.start"
		chmod 755 "$t/etc/local.d/netboot-install.start"
		render "$SHARE/templates/alpine-answers.in" \
		    "$t/etc/netboot/answers"
		ln -s /etc/init.d/local "$t/etc/runlevels/default/local"
		# An apkovl is the whole /etc: without this, Alpine's
		# initramfs adds none of its usual boot services (mdev,
		# modloop, ...), and the first rehearsal had no modules.
		: > "$t/etc/.default_boot_services"
		(cd "$t" && tar -czf "$2" etc) || die "cannot make $2"
		chmod 644 "$2"
		rm -r "$t" ;;
	*.erase.sh) render "$SHARE/templates/erase.sh.in" "$2" ;;
	esac
}
alpine_answer_urls() { print "/alpine/hosts/$1.apkovl.tar.gz"; }
alpine_sent_url() { print -r -- "${1#www/}"; }
alpine_kernel_re() { print '/vmlinuz-lts$'; }
alpine_host_values() {
	if [ -n "$H_PROXY" ]; then
		NB_ALPINE_PROXYOPTS=$H_PROXY
		# Squid caches plain HTTP only; apk checks the signatures
		NB_ALPINE_REPO_MIRROR=${NB_ALPINE_MIRROR:-}
		NB_ALPINE_REPO_MIRROR=http://${NB_ALPINE_REPO_MIRROR#https://}
	else
		NB_ALPINE_PROXYOPTS=none
		NB_ALPINE_REPO_MIRROR=${NB_ALPINE_MIRROR:-}
	fi
	export NB_ALPINE_PROXYOPTS NB_ALPINE_REPO_MIRROR
}

alpine_fetch() {
	typeset d=$DL/alpine/$NB_ALPINE_VERSION t f
	typeset nb=$DL/iso/$NB_ALPINE_NETBOOT ext=$DL/iso/$NB_ALPINE_EXTENDED
	heading "Alpine $NB_ALPINE_VERSION"
	if fetched "$d" "$NB_ALPINE_NETBOOT_SHA256 $NB_ALPINE_EXTENDED_SHA256"
	then
		say "  have:       netboot files and packages"
		return 0
	fi
	get "$NB_ALPINE_NETBOOT_URL" "$nb" "$NB_ALPINE_NETBOOT_SHA256"
	get "$NB_ALPINE_EXTENDED_URL" "$ext" "$NB_ALPINE_EXTENDED_SHA256"
	rm -rf "$d"
	mkdir -p "$d/netboot"
	t=$(mktemp -d "$DL/tmp.XXXXXXXX") || die "mktemp"
	# A stop (Ctrl-C) removes it (fetch_tmp_gone)
	FETCH_TMP=$t
	stage "copy|$(date +%s)"
	tar -xzf "$nb" -C "$t" || die "cannot unpack $nb"
	for f in vmlinuz-lts initramfs-lts modloop-lts; do
		mv "$t/boot/$f" "$d/netboot/$f" || die "$nb has no boot/$f"
	done
	rm -rf "$t"
	FETCH_TMP=""
	iso_copy "$ext" "$d" apks
	chmod -R u+w,a+rX "$d"
	mark "$d" "$NB_ALPINE_NETBOOT_SHA256 $NB_ALPINE_EXTENDED_SHA256"
	say "  extracted:  netboot kernel, initramfs, modloop; apks/"
}
alpine_fetch_say() { say "  $NB_ALPINE_NETBOOT_URL"; say "  $NB_ALPINE_EXTENDED_URL"; }

# Alpine signs each image, not a checksum file: the images must be in
# ROOT/dl/iso, as fetch keeps them, with the SHA256 in versions.conf.
alpine_verify() {
	typeset i name url sum f
	say "Alpine $NB_ALPINE_VERSION"
	stage signature
	vkey alpine "$NB_ALPINE_SIGNER" || { vbad "Alpine images: $VERR"; return; }
	for i in NETBOOT EXTENDED; do
		eval "name=\$NB_ALPINE_$i url=\$NB_ALPINE_${i}_URL sum=\$NB_ALPINE_${i}_SHA256"
		f=$ROOT/dl/iso/$name
		[ -f "$f" ] || {
			vbad "$name: not in $ROOT/dl/iso (Alpine signs the image: fetch it first)"
			continue
		}
		[ "$(sha256 -q "$f")" = "$sum" ] ||
		    { vbad "$name: its SHA256 is not the one in versions.conf"; continue; }
		vget "$url.asc" || { vbad "$name: $VERR"; continue; }
		sqv "$VKEY" --signature-file "$VT/${url##*/}.asc" "$f" ||
		    { vbad "$name: no good signature by $NB_ALPINE_SIGNER"; continue; }
		vok "$name (${url##*/}.asc, signed by $NB_ALPINE_SIGNER)"
	done
}
alpine_verify_say() {
	say "  Alpine $1: download $NB_ALPINE_NETBOOT_URL.asc and ${NB_ALPINE_EXTENDED_URL##*/}.asc; the images in $ROOT/dl/iso"
}
# obtain checks each image's signature after the download
alpine_verify_when() { print after; }
alpine_needs_sq() { return 0; }

# Alpine's latest-releases.yaml (not signed) names each image of a branch
# with its SHA256; the image's .asc is checked after the download.
alpine_find() {
	typeset want=${1:-} branch dir v nb nbsha ext extsha nbsize extsize base
	base=$NB_ALPINE_RELEASES
	if [ -n "$want" ]; then
		branch=v$(print "$want" | awk -F. '{ print $1 "." $2 }')
	else
		branch=latest-stable
	fi
	vget "$base/$branch/releases/x86_64/latest-releases.yaml" ||
	    die "Alpine $branch: $VERR"
	# flavor version file sha256 size, one line for each image
	awk '/^-/ { if (f != "") print f, v, n, s, z; f = v = n = s = ""; z = 0 }
	    $1 == "flavor:" { f = $2 } $1 == "version:" { v = $2 }
	    $1 == "file:" { n = $2 } $1 == "sha256:" { s = $2 } $1 == "size:" { z = $2 }
	    END { if (f != "") print f, v, n, s, z }' \
	    "$VT/latest-releases.yaml" > "$VT/alpine.images"
	read -r _ v nb nbsha nbsize <<-EOF
	$(awk '$1 == "alpine-netboot"' "$VT/alpine.images")
	EOF
	read -r _ _ ext extsha extsize <<-EOF
	$(awk '$1 == "alpine-extended"' "$VT/alpine.images")
	EOF
	[ -n "${v:-}" ] && [ -n "${ext:-}" ] ||
	    die "Alpine $branch: latest-releases.yaml has no netboot or extended image"
	case $want in
	*.*.*) [ "$want" = "$v" ] || die "Alpine $want: the newest of $branch is $v." \
	    "update installs the newest of a branch" ;;
	esac
	dir=$base/v${v%.*}/releases/x86_64
	C_VERSION=$v
	C_NEED=$((nbsize + extsize * 2))
	C_DOWNLOAD=$((nbsize + extsize))
	C_SIGNED="checked after the download (each image's .asc)"
	C_LINES="NB_ALPINE_VERSION=$v
NB_ALPINE_NETBOOT=$nb
NB_ALPINE_NETBOOT_URL=$dir/$nb
NB_ALPINE_NETBOOT_SHA256=$nbsha
NB_ALPINE_EXTENDED=$ext
NB_ALPINE_EXTENDED_URL=$dir/$ext
NB_ALPINE_EXTENDED_SHA256=$extsha"
}
alpine_points() { :; }
alpine_point_want() { release alpine "$1"; }
# Alpine's latest-stable
alpine_next_release() {
	alpine_find > /dev/null
	print "found=$C_VERSION"
}
alpine_iso_vars() {
	print "NETBOOT NETBOOT_SHA256 NETBOOT_URL EXTENDED EXTENDED_SHA256 EXTENDED_URL"
}
# alpine_iso_use ISO: fetch takes the packages out of the extended image
# (all of it), and the kernel from the netboot files. Both stay.
alpine_iso_use() {
	[ "${1:-}" = "${NB_ALPINE_EXTENDED:-}" ] && print tree || print boot
}
alpine_need() { :; }
alpine_have() {
	fetched "$ROOT/dl/alpine/$NB_ALPINE_VERSION" \
	    "$NB_ALPINE_NETBOOT_SHA256 $NB_ALPINE_EXTENDED_SHA256" &&
	    [ -f "$ROOT/dl/iso/$NB_ALPINE_NETBOOT" ] && [ -f "$ROOT/dl/iso/$NB_ALPINE_EXTENDED" ]
}
alpine_downloads() {
	print "alpine/$NB_ALPINE_VERSION"; print "iso/$NB_ALPINE_NETBOOT"
	print "iso/$NB_ALPINE_EXTENDED"
}
alpine_import_name() {
	typeset v
	case $1 in
	alpine-extended-*-x86_64.iso | alpine-netboot-*-x86_64.tar.gz)
		v=${1#alpine-*-} ;;
	*) return 1 ;;
	esac
	print -r -- "${v%-x86_64.*}"
}
alpine_import_hint() { print alpine-extended-V-x86_64.iso; }
