#!/bin/ksh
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
# Tests for netboot/netboot on this server, as an ordinary user. Everything
# happens in a temporary folder with small stand-in downloads; the real
# /etc/dhcpd.conf and the netboot folder are not touched. Needs dhcptool 0.9.0.
# Usage: ksh tests/test_netboot.sh NETBOOT_DIR (a copy of netboot's repository)
R=$1
N=$R/netboot
ok=1
fail() { print -r -- "FAIL: $*"; ok=0; }
pass() { print -r -- "ok:   $*"; }
expect() {	# expect NAME TEXT OUTPUT
	case $3 in *"$2"*) pass "$1" ;; *) fail "$1: no \"$2\" in: $3" ;; esac
	# 3.0.0: only one version's values are set at a time; one that is not
	# set stops netboot (set -u), and init said so for each version
	case $3 in *"parameter not set"*) fail "$1: a value that is not set: $3" ;; esac
}
refuse() {	# refuse NAME TEXT COMMAND...: exits non-zero and says TEXT
	typeset name=$1 text=$2 out
	shift 2
	if out=$("$@" 2>&1); then
		fail "$name: it did not fail: $out"
	else
		expect "$name" "$text" "$out"
	fi
}

ksh -n "$N" && pass "ksh -n netboot" || fail "ksh -n netboot"
dhcptool -V | grep -qE '^dhcptool (0\.(9|[1-9][0-9])|[1-9])' ||
    { print "dhcptool 0.9.0 or later is needed"; exit 1; }
command -v sq >/dev/null ||
    { print "sq is needed (pkg_add sequoia-sq)"; exit 1; }

T=$(mktemp -d /var/tmp/nbtest.XXXXXXXX)
export NB_LOGGER=true
# The site's settings (4.0.0): invented ones, from tests/data, in the
# tests' own folder; its NB_ROOT is the tests' too, never the server's
mkdir -p $T/nbsite
cp $R/tests/data/netboot.conf $R/tests/data/alice.pub $T/nbsite/
print "NB_ROOT=$T/default-root" >> $T/nbsite/netboot.conf
export NB_CONF=$T/nbsite/netboot.conf
KEYF=$T/nbsite/alice.pub
# What stopped runs left (the home screen, clean): in the tests' own
# folder, not in the server's /tmp (2.12.0)
export NB_TMPDIR=$T/tmpd
mkdir -p $NB_TMPDIR
# keep OUTPUT: the output of an everyday command, for the test of its words
# and its width at the end (Phase 15.1)
keep() { print -r -- "$1" >> $T/everyday.out; }
ROOT=$T/root
REH="-c $R/rehearse/dhcpd.conf -i $R/rehearse/inventory"

# 3.0.0: each version is a record, OS-VERSION.conf; the repository's are
# in netboot/versions.d. The tests' NB_*_VERSION: the newest of each OS.
. "$R/share/versions.conf"
newest() {	# newest DIR OS: the newest version of OS with a record in DIR
	ls "$1" | sed -n "s/^$2-\(.*\)\.conf\$/\1/p" | sort -t. -k1,1nr -k2,2nr -k3,3nr | sed -n 1p
}
for os in openbsd ubuntu oel9 alpine freebsd proxmox openwrt; do
	. "$R/share/versions.d/$os-$(newest $R/share/versions.d $os).conf"
done
v=$NB_OPENBSD_VERSION
D=$ROOT/dl
# standin OS VERSION: stand-ins for its downloads, as phase 2 lays them out
standin() {
	typeset f o=openbsd/$2/amd64 n=${2%%.*}${2#*.}
	case $1 in
	openbsd) set -- $o/pxeboot $o/BOOTX64.EFI $o/bsd.rd $o/SHA256.sig $o/base$n.tgz $o/index.txt ;;
	ubuntu) set -- ubuntu/$2/ubuntu-$2-live-server-amd64.iso ubuntu/$2/casper/vmlinuz \
	    ubuntu/$2/casper/initrd ;;
	oel9) set -- oel9/$2/.treeinfo oel9/$2/images/pxeboot/vmlinuz oel9/$2/images/pxeboot/initrd.img ;;
	alpine) set -- alpine/$2/netboot/vmlinuz-lts alpine/$2/netboot/initramfs-lts \
	    alpine/$2/netboot/modloop-lts alpine/$2/apks/x86_64/APKINDEX.tar.gz ;;
	freebsd) set -- freebsd/$2/install.iso freebsd/$2/dists/MANIFEST \
	    freebsd/$2/dists/base.txz freebsd/$2/dists/kernel.txz ;;
	# 3.6.0: the kernel and initrd, and the ISO's tree (each folder's ISO
	# is made of it)
	proxmox) set -- proxmox/$2/boot/vmlinuz proxmox/$2/boot/initrd.img \
	    proxmox/$2/tree/.cd-info proxmox/$2/tree/pve-installer.squashfs ;;
	# 3.8.0: the two images, and IMAGE.raw (the size and SHA256 unpacked)
	openwrt) set -- openwrt/$2/$NB_OPENWRT_BIOS openwrt/$2/$NB_OPENWRT_UEFI ;;
	esac
	for f; do
		mkdir -p "$(dirname "$D/$f")"
		print "stand-in for $f" > "$D/$f"
		chmod 644 "$D/$f"
		case $f in
		openwrt/*.img.gz)
			print "126353408 $(print "raw ${f##*/}" | sha256)" > "$D/$f.raw"
			chmod 644 "$D/$f.raw" ;;
		esac
	done
}
for f in ipxe/$NB_IPXE_COMMIT/undionly.kpxe ipxe/$NB_IPXE_COMMIT/snponly.efi; do
	mkdir -p "$(dirname "$D/$f")"
	print "stand-in for $f" > "$D/$f"
	chmod 644 "$D/$f"
done
for f in $R/share/versions.d/*.conf; do
	f=${f##*/} f=${f%.conf}
	standin ${f%%-*} ${f#*-}
done
# The repository's versions, on one line, as build and versions say them
REPO_LINE="OpenBSD 8.0, 7.9; Ubuntu $NB_UBUNTU_VERSION; Oracle Linux $NB_OEL_VERSION; Alpine $NB_ALPINE_VERSION; FreeBSD $NB_FREEBSD_VERSION; Proxmox VE $NB_PROXMOX_VERSION; OpenWrt $NB_OPENWRT_VERSION"

# A production dhcpd.conf with one pilot host, and its inventory.
cat > $T/dhcpd.conf <<EOF
subnet 192.168.10.0 netmask 255.255.255.0 {
	host pilot {
		hardware ethernet 52:54:00:4e:42:61;
		fixed-address 192.168.10.61;
		next-server 192.168.10.1;
		filename "bios/auto_install";
	}
	host other {
		hardware ethernet 52:54:00:4e:42:62;
		fixed-address 192.168.10.62;
	}
}
EOF
print "pilot ubuntu sda" > $T/inventory
print "other ubuntu sda" > $T/inv-other
PROD="-c $T/dhcpd.conf -i $T/inventory"

print "== build"
out=$($N -r $ROOT -n build $T/dry 2>&1)
expect "build -n says what it would do" "would build a production folder" "$out"
expect "build -n: the repository's versions, with no serve folder" "$REPO_LINE" "$out"
[ ! -e $T/dry ] && pass "build -n makes nothing" || fail "build -n made $T/dry"
out=$($N -r $ROOT build $T/prod 2>&1)
expect "build: the repository's versions" "  $REPO_LINE" "$out"
case $out in *"missing"*) fail "build: missing downloads: $out" ;; *) pass "build: no download missing" ;; esac
[ "$(ls $T/prod/versions)" = "$(ls $R/share/versions.d)" ] && pass "build: the records of its versions" ||
    fail "build: records $(ls $T/prod/versions)"
P=$T/prod
[ -f $P/www/boot.ipxe ] && [ -f $P/tftp/etc/boot.conf ] &&
    pass "the scripts are there" || fail "scripts missing: $(ls $P/www)"
[ "$(readlink $P/tftp/bios/auto_install)" = ../undionly.kpxe ] &&
    [ "$(readlink $P/tftp/uefi/auto_install)" = ../snponly.efi ] &&
    pass "auto_install links point at iPXE" || fail "auto_install links"
# OpenBSD's loaders get no packets through iPXE (rehearsal, 2026-11-30):
# OpenBSD hosts boot them directly.
[ "$(readlink $P/tftp/obsd-bios/auto_install)" = ../openbsd/pxeboot ] &&
    [ "$(readlink $P/tftp/obsd-uefi/auto_install)" = ../openbsd/BOOTX64.EFI ] &&
    pass "OpenBSD's auto_install links point at OpenBSD's loaders" || fail "obsd links"
# 2.14.0: no menu, and no iPXE script for each version: a host's own
# script holds its installer's lines
[ -z "$(ls $P/www/*.ipxe | grep -v '/boot\.ipxe$')" ] &&
    pass "no menu.ipxe, and no script for each OS" || fail "iPXE scripts in www: $(ls $P/www/*.ipxe)"
# OpenBSD's installer makes no doas.conf (rehearsal, 2026-11-30): a site
# set with only install.site writes one.
O=$P/www/pub/OpenBSD/$v/amd64
S=site${v%%.*}${v#*.}.tgz
[ "$(tar -tzf $O/$S 2>&1)" = install.site ] &&
    pass "site set: install.site and nothing else (no ./ entry)" || fail "site set: $(tar -tzf $O/$S 2>&1)"
mkdir $T/site && (cd $T/site && tar -xzf $O/$S)
[ -x $T/site/install.site ] && pass "site set: install.site can run" || fail "install.site not executable"
# The site set is the same for every host: install.site finds the host's
# user (uid 1000) and proxy (rc.firsttime) in the new system. Run on a copy
# with its paths moved into $T/root, as the installer leaves the system.
site_prep() {	# site_prep [PROXY_LINE]: a fresh copy, and install.site for it
	rm -rf $T/sroot; mkdir -p $T/sroot/etc
	print nb-host.my.domain > $T/sroot/etc/myname && : > $T/sroot/install.site
	printf 'root:*:0:0::/root:/bin/ksh\nwww:*:67:67::/var/www:/sbin/nologin\nlab:*:1000:1000::/home/lab:/bin/ksh\n' > $T/sroot/etc/passwd
	# What the installer writes: the HTTP server of the sets (A7, 2026-12-01)
	print http://10.0.2.2/pub/OpenBSD > $T/sroot/etc/installurl
	{ print '/usr/sbin/fw_update'; [ -z "${1:-}" ] || print -r -- "$1"; } > $T/sroot/etc/rc.firsttime
	# (3.5.0: the update's paths too, /usr /var /tmp /bsd; one expression,
	# so that $T, in /var/tmp, is not moved again)
	sed -E "s#([ \"=(])/(etc/|usr/|var/|tmp/|bsd)#\1$T/sroot/\2#g; s# /install.site# $T/sroot/install.site#" \
	    $T/site/install.site > $T/site/run.sh
}
site_run() {	# site_run [PROXY_LINE]: run install.site on a fresh copy
	site_prep "${1:-}"
	# 2.13.0: its call home goes to a stand-in ftp, not to this server's httpd;
	# http_proxy is set, as the installer sets it with the proxy
	env PATH=$T/site/bin:$PATH http_proxy=http://192.168.10.1:3128 sh $T/site/run.sh
}
mkdir -p $T/site/bin
# (3.5.0: hosts/NAME.update, -U yes, only with $T/site/has-update)
cat > $T/site/bin/ftp <<-EOF
	#!/bin/sh
	echo "proxy=\${http_proxy:-none} \$*" >> $T/site/ftp.log
	case \$* in *.update) [ -f $T/site/has-update ] ;; esac
	EOF
chmod 755 $T/site/bin/ftp
site_run
# 2.13.0: its last step calls home, with the host's name, past the proxy
expect "install.site calls home, with its name" "proxy=none -MV -w 10 -o /dev/null http://192.168.10.1/done?nb-host" \
    "$(cat $T/site/ftp.log)"
grep -q '|| true' $T/site/install.site && pass "install.site: a call home that fails does not fail the install" ||
    fail "install.site: no || true for its call home"
# The installer does not ask a host with one DHCP interface for its domain,
# so it was NAME.my.domain (pilot, 2026-12-01): install.site sets it.
[ "$(cat $T/sroot/etc/myname)" = nb-host.home.arpa ] && pass "install.site: the host is in home.arpa" ||
    fail "install.site: /etc/myname is $(cat $T/sroot/etc/myname)"
[ ! -e $T/sroot/install.site ] && pass "install.site removes itself" || fail "install.site is still there"
[ "$(cat $T/sroot/etc/doas.conf)" = "permit nopass lab" ] &&
    pass "install.site: doas for the installer's user (uid 1000)" || fail "install.site: doas.conf: $(cat $T/sroot/etc/doas.conf)"
# Packages and patches come from OpenBSD's mirror, not from the boot server,
# which has none: pkg_add and syspatch failed on the pilot hosts (A7)
[ "$(cat $T/sroot/etc/installurl)" = https://cdn.openbsd.org/pub/OpenBSD ] &&
    pass "install.site: installurl is OpenBSD's mirror" ||
    fail "install.site: installurl is $(cat $T/sroot/etc/installurl)"
# With the package proxy, which the installer writes to rc.firsttime as
# quote() quotes it: doas keeps it, and the mirror is plain HTTP for Squid
for line in "export 'http_proxy=http://192.168.10.1:3128'" "export http_proxy=http://192.168.10.1:3128"; do
	site_run "$line"
	[ "$(cat $T/sroot/etc/doas.conf)" = "permit nopass setenv { http_proxy=http://192.168.10.1:3128 } lab" ] &&
	    pass "install.site: doas keeps the proxy ($line)" || fail "install.site: doas.conf with proxy: $(cat $T/sroot/etc/doas.conf)"
	[ "$(cat $T/sroot/etc/installurl)" = http://cdn.openbsd.org/pub/OpenBSD ] &&
	    pass "install.site: with the proxy, the HTTP mirror" || fail "install.site: installurl with proxy: $(cat $T/sroot/etc/installurl)"
done
doas -C $T/sroot/etc/doas.conf && pass "install.site: doas -C takes the doas.conf with setenv" ||
    fail "install.site: doas -C refuses: $(cat $T/sroot/etc/doas.conf)"
# 3.5.0 (-U, Phase 18.B): without hosts/NAME.update, no update
expect "install.site asks the server for the host's update file, past the proxy" \
    "proxy=none -MV -w 10 -o /dev/null http://192.168.10.1/hosts/nb-host.update" "$(cat $T/site/ftp.log)"
case $(cat $T/site/ftp.log) in
*"/update"[d-]*) fail "install.site reported an update without the update file: $(cat $T/site/ftp.log)" ;;
*) pass "install.site: no update file, no update" ;;
esac
# With it: the update, with stand-ins for syspatch, sysctl, sha256 and make.
# site_upd [MP]: run install.site with the update file; MP: bsd.mp was
# installed (the installer kept the other as /bsd.sp). sysctl names the
# installer's kernel, as in the installer.
cat > $T/site/bin/sysctl <<-EOF
	#!/bin/sh
	case \$2 in kern.osversion) echo 'RAMDISK_CD#79' ;; *) echo 1 ;; esac
	EOF
cat > $T/site/bin/syspatch <<-EOF
	#!/bin/sh
	echo "syspatch \$*" >> $T/site/upd.log
	cat $T/site/syspatch-c 2>/dev/null || :
	EOF
cat > $T/site/bin/sha256 <<-EOF
	#!/bin/sh
	echo "sha256 \$*" >> $T/site/upd.log
	EOF
cat > $T/site/bin/make <<-EOF
	#!/bin/sh
	echo "make \$* in \$(pwd)" >> $T/site/upd.log
	EOF
chmod 755 $T/site/bin/*
site_upd() {
	typeset k=GENERIC
	site_prep "${2:-}"
	mkdir -p $T/sroot/usr/sbin $T/sroot/var/db \
	    $T/sroot/var/log $T/sroot/tmp $T/sroot/usr/share/relink/kernel/RAMDISK_CD
	[ "${1:-}" != MP ] || k=GENERIC.MP
	[ "${1:-}" != MP ] || : > $T/sroot/bsd.sp
	# The installer's relink extracted its kernel's folder
	mkdir -p $T/sroot/usr/share/relink/kernel/$k
	: > $T/sroot/usr/share/relink/kernel/$k/Makefile
	# syspatch as OpenBSD's: the kernel's name from sysctl
	printf '#!/bin/ksh\n\t_kernel=$(sysctl -n kern.osversion)\necho "patch ${_kernel%%#*} proxy=${http_proxy:-none}" >> %s/site/upd.log\n' \
	    $T > $T/sroot/usr/sbin/syspatch
	: > $T/site/ftp.log; : > $T/site/upd.log; : > $T/site/has-update
	env PATH=$T/site/bin:$PATH http_proxy=http://192.168.10.1:3128 sh $T/site/run.sh
	rm -f $T/site/has-update
}
site_upd
U=$(cat $T/site/upd.log)
expect "install.site -U: syspatch with the installed kernel's name (GENERIC), not the installer's" \
    "patch GENERIC proxy=none" "$U"
[ "$(grep -c '^patch GENERIC ' $T/site/upd.log)" = 2 ] && pass "install.site -U: syspatch twice" ||
    fail "install.site -U: not two syspatch runs: $U"
expect "install.site -U: then syspatch -c" "syspatch -c" "$U"
expect "install.site -U: the kernel's checksum first, as reorder_kernel" \
    "sha256 -C $T/sroot/var/db/kernel.SHA256 $T/sroot/bsd" "$U"
[ "$(grep '^make' $T/site/upd.log)" = "make newbsd in $T/sroot/usr/share/relink/kernel/GENERIC
make reconfig in $T/sroot/usr/share/relink/kernel/GENERIC
make newinstall in $T/sroot/usr/share/relink/kernel/GENERIC" ] &&
    pass "install.site -U: the kernel relinked, in its own folder" || fail "install.site -U: the relink: $U"
[ ! -e $T/sroot/usr/share/relink/kernel/RAMDISK_CD ] &&
    pass "install.site -U: no folder of syspatch's failed relink left" ||
    fail "install.site -U: relink/kernel/RAMDISK_CD is still there"
[ ! -e $T/sroot/tmp/netboot-syspatch ] && pass "install.site -U: its copy of syspatch goes" ||
    fail "install.site -U: tmp/netboot-syspatch is left"
F=$(cat $T/site/ftp.log)
[ "$(print -r -- "$F" | sed 's/.*http:..192.168.10.1//')" = "/hosts/nb-host.update
/updated?nb-host
/done?nb-host" ] && pass "install.site -U: reports updated, past the proxy, then calls home" ||
    fail "install.site -U: its requests: $F"
case $F in *"proxy=http"*) fail "install.site -U: a report through the proxy: $F" ;;
*) pass "install.site -U: no report through the proxy" ;; esac
[ -f $T/sroot/var/log/netboot-update.log ] &&
    pass "install.site -U: the log of the update stays" || fail "install.site -U: no var/log/netboot-update.log"
# bsd.mp installed: GENERIC.MP; and with the proxy, syspatch goes through it
site_upd MP "export http_proxy=http://192.168.10.1:3128"
U=$(cat $T/site/upd.log)
[ "$(grep -c '^patch GENERIC.MP proxy=http://192.168.10.1:3128$' $T/site/upd.log)" = 2 ] &&
    pass "install.site -U: GENERIC.MP when bsd.mp was installed; through the proxy" ||
    fail "install.site -U, MP: $U"
expect "install.site -U: GENERIC.MP relinked" "make newinstall in $T/sroot/usr/share/relink/kernel/GENERIC.MP" "$U"
# A patch left after the second run: the update failed; the install goes on
print 001_ppp > $T/site/syspatch-c
site_upd
rm -f $T/site/syspatch-c
F=$(cat $T/site/ftp.log)
expect "install.site -U: a patch left is a failed update" "/update-failed?nb-host" "$F"
expect "install.site -U: and the call home all the same" "/done?nb-host" "$F"
grep -q '^make' $T/site/upd.log && fail "install.site -U: relinked after a failed update" ||
    pass "install.site -U: no relink after a failed update"
[ ! -e $T/sroot/install.site ] && [ "$(cat $T/sroot/etc/myname)" = nb-host.home.arpa ] &&
    pass "install.site -U: after a failed update the rest is done" || fail "install.site -U failed: the rest not done"
# The installer's relink folder of another kernel: no Makefile, no update
site_prep
mkdir -p $T/sroot/usr/share/relink/kernel/GENERIC.MP $T/sroot/var/log $T/sroot/tmp
: > $T/site/ftp.log; : > $T/site/upd.log; : > $T/site/has-update
env PATH=$T/site/bin:$PATH sh $T/site/run.sh
rm -f $T/site/has-update
expect "install.site -U: the wrong kernel's folder is a failed update" "/update-failed?nb-host" "$(cat $T/site/ftp.log)"
[ ! -s $T/site/upd.log ] && pass "install.site -U: then no syspatch" || fail "install.site -U: ran: $(cat $T/site/upd.log)"
# OpenBSD's own syspatch, where this runs: its kernel line is the one the
# copy changes (a newer syspatch would fail the update, not patch GENERIC
# alone)
if [ -f /usr/sbin/syspatch ]; then
	sed "s/_kernel=\$(sysctl -n kern.osversion)/_kernel=GENERIC.MP/" /usr/sbin/syspatch > $T/syspatch.mp
	[ "$(grep -c '_kernel=GENERIC.MP$' $T/syspatch.mp)" = 1 ] && ! grep -q 'kern.osversion' $T/syspatch.mp &&
	    ksh -n $T/syspatch.mp && pass "install.site -U: its change fits this OpenBSD's syspatch" ||
	    fail "install.site -U: /usr/sbin/syspatch has no line _kernel=\$(sysctl -n kern.osversion)"
	grep -F 'sed "s/_kernel=\$(sysctl -n kern.osversion)/_kernel=$k/"' $T/site/install.site > /dev/null &&
	    pass "install.site -U: the same change as this test's" || fail "install.site -U: its sed changed: update this test"
fi
expect "the tree's index.txt offers the site set" "$S" "$(cat $O/index.txt)"
case $(cat $D/openbsd/$v/amd64/index.txt) in
*"$S"*) fail "the download's index.txt was changed" ;;
*) pass "the download's index.txt is untouched" ;;
esac
[ "$(stat -f %l $O/index.txt)" = 1 ] && pass "the tree's index.txt is its own file" ||
    fail "index.txt is still a hard link"
[ "$(stat -f %l $P/tftp/bsd.rd)" -ge 2 ] &&
    [ "$(stat -f %l $P/www/ubuntu/$NB_UBUNTU_VERSION/casper/vmlinuz)" -ge 2 ] &&
    pass "downloads are hard links, not copies" || fail "not hard links"
# 2.14.0: a host that does not wait to install comes back from boot.ipxe
# at once, and embed.ipxe boots its disk (G12): its last command is exit,
# whether the host's script is there or not (iPXE goes on after "||")
expect "boot.ipxe: a host's own script first" \
    'chain --autofree ${base}/hosts/${netX/mac:hexhyp}.ipxe ||' "$(cat $P/www/boot.ipxe)"
[ "$(grep -v '^#' $P/www/boot.ipxe | awk 'NF' | tail -1)" = exit ] &&
    pass "boot.ipxe: then it exits, to the local disk" || fail "boot.ipxe does not end with exit: $(cat $P/www/boot.ipxe)"
grep -q menu $P/www/boot.ipxe && fail "boot.ipxe names a menu" || pass "boot.ipxe: no menu"
expect "everyone's boot.conf boots the local disk" "set device hd0a" "$(cat $P/tftp/etc/boot.conf)"
# pxeboot puts the device before the image: "set image tftp:bsd.rd" made it
# try tftp:tftp:bsd.rd (rehearsal, 2026-11-30). And boot's echo drops all
# after a comma or a bracket.
grep -q '^set image .*:' $P/tftp/etc/boot.conf && fail "boot.conf: a device in set image" ||
    pass "boot.conf: no device in set image"
grep '^echo' $P/tftp/etc/boot.conf | grep -q '[,()]' && fail "boot.conf: echo with , or ( )" ||
    pass "boot.conf: echo lines without , or ( )"
# boot shows only the first 6 words after echo: "Disk sd0 will be erased in
# 15 seconds" lost "15 seconds" (pilot, 2026-12-01, BOOTX64 3.71).
long_echo() { awk '$1 == "echo" && NF > 7' "$@"; }
[ -z "$(long_echo $P/tftp/etc/boot.conf)" ] && pass "boot.conf: echo lines of 6 words or fewer" ||
    fail "boot.conf: echo lines too long for boot: $(long_echo $P/tftp/etc/boot.conf)"
expect "boot.conf: the hint names the installer" "type boot tftp:bsd.rd" "$(cat $P/tftp/etc/boot.conf)"
grep -q "stty\|tty com" $P/tftp/etc/boot.conf && fail "production boot.conf has a serial console" ||
    pass "production boot.conf has no serial console"
# A host's script in a production tree (on a copy, which is not used again)
cp -RP $P $T/pcons
$N -r $ROOT $PROD arm -y -t $T/pcons pilot > /dev/null 2>&1
f=$T/pcons/www/hosts/52-54-00-4e-42-61.ipxe
[ -f $f ] && ! grep -q console= $f && pass "production kernels have no serial console" ||
    fail "production host script: $(cat $f 2>&1)"
rm -rf $T/pcons
expect "the tree says what it is" "server=192.168.10.1" "$(cat $P/.netboot-env)"
# 2.13.0: the call home's file: httpd answers /done?NAME with 200
[ -f $P/www/done ] && [ ! -s $P/www/done ] && [ "$(stat -f %Lp $P/www/done)" = 644 ] &&
    pass "the tree has the call home's file, empty, for everyone" || fail "no www/done: $(ls -l $P/www/done 2>&1)"
refuse "build refuses a folder that is not empty" "is not empty" $N -r $ROOT build $P
refuse "build refuses an unknown kind" "production or rehearsal" $N -r $ROOT build -e test $T/x

print "== check"
out=$($N -r $ROOT $PROD check $P 2>&1)
expect "a fresh production tree passes" "passes every check" "$out"
out=$($N -r $ROOT build -e rehearsal $T/reh 2>&1)
H=$T/reh
expect "rehearsal tree for 10.0.2.2" "for boot server 10.0.2.2" "$out"
cmp -s $H/tftp/etc/boot.conf $P/tftp/etc/boot.conf &&
    pass "rehearsal OpenBSD uses the screen, to watch in Proxmox" ||
    fail "rehearsal boot.conf: $(cat $H/tftp/etc/boot.conf)"
out=$($N -r $ROOT $REH check $H 2>&1)
expect "a fresh rehearsal tree passes with the rehearsal hosts" "passes every check" "$out"
refuse "production hosts fail against a rehearsal tree" "its boot server is 192.168.10.1, not 10.0.2.2" \
    $N -r $ROOT $PROD check $H
refuse "check refuses a folder that is not a tree" "is not a folder that netboot made" $N -r $ROOT check $T

# Each kind of mistake, on a copy of the production tree.
broken() {	# broken NAME TEXT: run check on $T/b, which must fail with TEXT
	refuse "$1" "$2" $N -r $ROOT $PROD check $T/b
	rm -rf $T/b
}
newcopy() { rm -rf $T/b; cp -RP $P $T/b; }
newcopy; rm $T/b/www/ubuntu/$NB_UBUNTU_VERSION/casper/initrd
broken "a missing download" "missing: www/ubuntu/$NB_UBUNTU_VERSION/casper/initrd"
newcopy; chmod 600 $T/b/tftp/etc/boot.conf
broken "a file tftpd would not send" "not readable by everyone: tftp/etc/boot.conf"
newcopy; rm $T/b/tftp/uefi/auto_install; ln -s /tftpboot/snponly.efi $T/b/tftp/uefi/auto_install
broken "an absolute link" "absolute link"
newcopy; print 'chain ${base}/nowhere.ipxe' >> $T/b/www/boot.ipxe
broken "a script that names a missing file" "names www/nowhere.ipxe"
newcopy; print 'chain http://boot.ipxe.org/demo/boot.php' >> $T/b/www/boot.ipxe
broken "a script that names another server" "names another server: boot.ipxe.org"
newcopy; print 'echo @LEFT_OVER@' >> $T/b/www/boot.ipxe
broken "a placeholder left in a script" "has a placeholder left"
newcopy; print '#!ipxe' > $T/b/www/hosts/52-54-00-4e-42-61.ipxe
broken "a per-host file with no armed host" "no armed host: www/hosts/52-54-00-4e-42-61.ipxe"
print "pilot ubuntu sda\nghost oel9 sda" > $T/inv2
refuse "an inventory host that does not netboot" "ghost is in the inventory, but does not netboot" \
    $N -r $ROOT -c $T/dhcpd.conf -i $T/inv2 check $P
print "pilot windows sda" > $T/inv3
refuse "an unknown OS in the inventory" "pilot: no OS windows" \
    $N -r $ROOT -c $T/dhcpd.conf -i $T/inv3 check $P
sed 's/192.168.10.1;/192.168.10.2;/' $T/dhcpd.conf > $T/dhcpd2.conf
refuse "a host with another boot server" "its boot server is 192.168.10.2" \
    $N -r $ROOT -c $T/dhcpd2.conf -i $T/inventory check $P
sed 's|bios/auto_install|pxelinux.0|' $T/dhcpd.conf > $T/dhcpd3.conf
refuse "a host whose boot file is not in the tree" "boot file \"pxelinux.0\" is not in" \
    $N -r $ROOT -c $T/dhcpd3.conf -i /dev/null check $P
print "pilot openbsd sd0" > $T/inv4
refuse "an OpenBSD host with iPXE as its boot file" \
    "pilot: an OpenBSD host, but its boot file is bios/auto_install" \
    $N -r $ROOT -c $T/dhcpd.conf -i $T/inv4 check $P
refuse "arm refuses an OpenBSD host with iPXE as its boot file" \
    "pilot: an OpenBSD host, but its boot file is bios/auto_install" \
    $N -r $ROOT -c $T/dhcpd.conf -i $T/inv4 arm -y -t $P pilot

print "== arm"
for h in $(sed -e 's/#.*//' $R/rehearse/inventory | awk 'NF { print $1 }'); do
	out=$($N -r $ROOT $REH arm -y -t $H $h 2>&1) || fail "arm $h: $out"
	# 2.14.0: with a long name a line was 84 columns
	keep "$out"
done
# 2.11.0: hosts (status's new name): a table of 80 columns at most
out=$($N -r $ROOT $REH hosts -t $H 2>&1)
[ "$(print -r -- "$out" | grep -c ' waits since ')" = 14 ] &&
    pass "hosts lists the 14 hosts that wait to install" || fail "hosts: not 14 waiting: $out"
print -r -- "$out" | grep -qE '^nb-oel9-uefi +Oracle Linux [0-9.]+ +[0-9.-]+ +waits since ' &&
    pass "hosts gives the OS and the state" || fail "hosts: no row for nb-oel9-uefi: $out"
expect "hosts: the table's head" "NAME" "$(print -r -- "$out" | sed -n 1p)"
[ -z "$(print -r -- "$out" | awk 'length > 80')" ] && pass "hosts: no line over 80 columns" ||
    fail "hosts: lines over 80 columns: $(print -r -- "$out" | awk 'length > 80')"
out=$($N -r $ROOT $REH status -t $H 2>&1)
expect "status, the old name, shows the same" " waits since " "$out"
out=$($N -r $ROOT $REH status -c -t $H 2>&1)
expect "status -c: still the CSV" "name,os,mac,disk,armed,started" "$out"
out=$($N -r $ROOT $REH check $H 2>&1)
expect "the rehearsal tree passes with every host armed" "passes every check" "$out"
f=$H/www/hosts/52-54-00-4e-42-03.ipxe
expect "ubuntu host script: autoinstall and its seed" \
    'set os-args autoinstall ds=nocloud;s=${base}/ubuntu/hosts/52-54-00-4e-42-03/' "$(cat $f)"
expect "host script warns about the disk" "Disk vda will be erased." "$(cat $f)"
# 2.14.0: the host's script holds its installer's lines and names its
# version's folder; no script for each version
expect "host script: the version's folder" "set dir \${base}/ubuntu/$NB_UBUNTU_VERSION" "$(cat $f)"
expect "host script: the installer's kernel" 'kernel ${dir}/casper/vmlinuz initrd=initrd ip=dhcp' "$(cat $f)"
[ "$(grep -v '^#' $f | awk 'NF' | tail -1)" = boot ] && pass "host script: it ends with boot" ||
    fail "host script: no boot at its end: $(cat $f)"
grep -q 'chain' $f && fail "host script chains another script: $(grep chain $f)" ||
    pass "host script chains no other script"
grep -q '@' $f && fail "host script: a placeholder left: $(grep @ $f)" || pass "host script: no placeholder left"
# 3.6.4: the RAM that the host needs comes from its version's ISO. 3.6.3
# said "about 12 GB" for each version, and a test host (10 GB) stopped at the
# language question with 24.04.5, whose ISO is 4.1 GB and needs 16 GB.
# Our iPXE has no ${memsize}: the line that showed it always had no number.
expect "ubuntu host script: the RAM for a small ISO" \
    "this host needs 12 GB of RAM or more." "$(cat $f)"
grep -v '^#' $f | grep -q 'memsize' && fail "ubuntu host script: \${memsize}, which our iPXE leaves empty" ||
    pass "ubuntu host script: no \${memsize}"
iso=$H/www/ubuntu/$NB_UBUNTU_VERSION/ubuntu-$NB_UBUNTU_VERSION-live-server-amd64.iso
mv $iso $iso.keep
# A sparse file the size of 24.04.5's ISO
dd if=/dev/null of=$iso bs=1 seek=4080486400 count=0 2>/dev/null
out=$($N -r $ROOT $REH arm -y -t $H nb-ubuntu-bios 2>&1) || fail "arm nb-ubuntu-bios again: $out"
expect "ubuntu host script: the RAM for a 4.1 GB ISO (24.04.5)" \
    "this host needs 16 GB of RAM or more." "$(cat $f)"
rm -f $iso; mv $iso.keep $iso
out=$($N -r $ROOT $REH arm -y -t $H nb-ubuntu-bios 2>&1) || fail "arm nb-ubuntu-bios back: $out"
expect "ubuntu host script: 12 GB again with the stand-in ISO" \
    "this host needs 12 GB of RAM or more." "$(cat $f)"
for c in 2927861760:12 3500000000:12 3500000001:16 4080486400:16 5000000000:20 :12; do
	got=$(ksh -c '. "$1"; ubuntu_ram "$2"' ksh $R/share/os/ubuntu.sh "${c%%:*}")
	[ "$got" = "${c##*:}" ] && pass "ubuntu_ram ${c%%:*}: ${c##*:} GB" ||
	    fail "ubuntu_ram ${c%%:*}: \"$got\", not ${c##*:}"
done
# Cancel at the warning: the request reap sees, then exit, to the disk
c=$(sed -n '/^:cancel$/,/^:install$/p' $f)
expect "host script: cancel asks for MAC.cancel" 'imgfetch ${base}/hosts/52-54-00-4e-42-03.cancel ||' "$c"
[ "$(print -r -- "$c" | grep -v '^#' | grep -v '^:install$' | awk 'NF' | tail -1)" = exit ] &&
    pass "host script: cancel ends with exit, to the local disk" || fail "host script: cancel: $c"
grep -q menu $f && fail "host script names a menu" || pass "host script: no menu"
expect "rehearsal kernels: serial log, then the screen as the console" \
    "console=ttyS0,115200 console=tty0" "$(cat $H/www/hosts/52-54-00-4e-42-06.ipxe)"
expect "Oracle Linux host script: its version's folder" "set dir \${base}/oel9/$NB_OEL_VERSION" \
    "$(cat $H/www/hosts/52-54-00-4e-42-06.ipxe)"
expect "Alpine host script: its version's folder" "set dir \${base}/alpine/$NB_ALPINE_VERSION" \
    "$(cat $H/www/hosts/52-54-00-4e-42-07.ipxe)"
expect "Alpine host script: the apkovl" "set os-args apkovl=\${base}/alpine/hosts/52-54-00-4e-42-07.apkovl.tar.gz" \
    "$(cat $H/www/hosts/52-54-00-4e-42-07.ipxe)"
# 3.7.2: Alpine's initramfs takes the port that netbooted, not eth0 (with
# two ports, spike W0's host fetched no apkovl)
expect "Alpine host script: the kernel takes the port that netbooted (BOOTIF)" \
    ' ip=dhcp BOOTIF=01-${netX/mac:hexhyp} ' "$(grep '^kernel ' $H/www/hosts/52-54-00-4e-42-07.ipxe)"
# 3.3.0: a FreeBSD host boots its version's install image as a disk
f=$H/www/hosts/52-54-00-4e-42-09.ipxe
expect "FreeBSD host script: the warning names the disk" "Disk vtbd0 will be erased." "$(cat $f)"
[ "$(grep -v '^#' $f | awk 'NF' | tail -1)" = "sanboot --no-describe \${base}/freebsd/$NB_FREEBSD_VERSION/install.iso" ] &&
    pass "FreeBSD host script: it ends with the sanboot of its version's image" ||
    fail "FreeBSD host script: no sanboot at its end: $(cat $f)"
grep -q '@' $f && fail "FreeBSD host script: a placeholder left: $(grep @ $f)" ||
    pass "FreeBSD host script: no placeholder left"
# 3.6.0: a Proxmox VE host boots the installer's kernel and initrd, and
# the folder's own copy of the ISO as a second initrd, proxmox.iso
f=$H/www/hosts/52-54-00-4e-42-0b.ipxe
expect "Proxmox VE host script: its version's folder" "set dir \${base}/proxmox/$NB_PROXMOX_VERSION" "$(cat $f)"
expect "Proxmox VE host script: the automatic install" "set os-args proxmox-start-auto-installer" "$(cat $f)"
expect "Proxmox VE host script: the kernel" \
    'kernel ${dir}/vmlinuz ramdisk_size=16777216 rw quiet initrd=initrd.img splash=silent' "$(cat $f)"
expect "Proxmox VE host script: the folder's ISO, as proxmox.iso" \
    "initrd \${base}/proxmox/iso/$NB_PROXMOX_VERSION.iso proxmox.iso" "$(cat $f)"
expect "Proxmox VE host script: the RAM that it needs" "this host needs 6 GB RAM" "$(cat $f)"
[ "$(grep -v '^#' $f | awk 'NF' | tail -1)" = boot ] && pass "Proxmox VE host script: it ends with boot" ||
    fail "Proxmox VE host script: no boot at its end: $(cat $f)"
grep -q '@' $f && fail "Proxmox VE host script: a placeholder left: $(grep @ $f)" ||
    pass "Proxmox VE host script: no placeholder left"
[ ! -e $H/www/hosts/52-54-00-4e-42-0b.erase.sh ] && [ ! -e $H/www/hosts/52-54-00-4e-42-0c.erase.sh ] &&
    pass "Proxmox VE hosts get no erase.sh: the installer erases the disk" ||
    fail "a Proxmox VE host has an erase.sh"
# Its answer file comes by POST, from the answer script's folder (cgi/),
# which httpd does not serve
PA=$H/cgi/proxmox/hosts/52-54-00-4e-42-0b.toml
[ -f $PA ] && [ -z "$(find $H/www -name '*.toml')" ] &&
    pass "Proxmox VE: its answer file in cgi/proxmox/hosts, none in www" ||
    fail "Proxmox VE answer files: $(find $H -name '*.toml')"
for l in 'fqdn = "nb-proxmox-bios.home.arpa"' 'mailto = "root@nb-proxmox-bios.home.arpa"' \
    'disk-list = ["vda"]' 'filesystem = "zfs"' 'zfs.raid = "raid0"' 'source = "from-dhcp"' \
    'url = "http://10.0.2.2/proxmox/hosts/52-54-00-4e-42-0b.firstboot.sh"' 'ordering = "network-online"' \
    "root-ssh-keys = [\"$(sed -n 1p $KEYF)\"]" "root-password-hashed = '!'" \
    'reboot-on-error = false'; do
	expect "Proxmox VE answer file: $l" "$l" "$(cat $PA)"
done
grep -qE '^keyboard = "[a-z-]+"$' $PA && grep -qE '^country = "[a-z][a-z]"$' $PA &&
    pass "Proxmox VE answer file: the keyboard and the country" ||
    fail "Proxmox VE answer file: $(grep -E '^(keyboard|country)' $PA)"
# Spike P0: the installer refuses a filter with from-dhcp
grep -v "^#" $PA | grep -q filter && fail "Proxmox VE answer file: a network filter" ||
    pass "Proxmox VE answer file: no network filter"
grep -qE '@[A-Z][A-Z0-9_]*@' $PA && fail "Proxmox VE answer file: a placeholder left" ||
    pass "Proxmox VE answer file: no placeholder left"
expect "Proxmox VE UEFI host: its own answer file" 'fqdn = "nb-proxmox-uefi.home.arpa"' \
    "$(cat $H/cgi/proxmox/hosts/52-54-00-4e-42-0c.toml 2>&1)"
# 3.8.0: an OpenWrt host boots Alpine's netboot files (the carrier), with
# its own apkovl, which writes the image of its firmware to the disk
f=$H/www/hosts/52-54-00-4e-42-0d.ipxe
expect "OpenWrt host script: Alpine's folder" "set dir \${base}/alpine/$NB_ALPINE_VERSION" "$(cat $f)"
expect "OpenWrt host script: the BIOS image" \
    "set image \${base}/openwrt/$NB_OPENWRT_VERSION/$NB_OPENWRT_BIOS" "$(cat $f)"
expect "OpenWrt host script: the apkovl" "set os-args apkovl=\${base}/openwrt/hosts/52-54-00-4e-42-0d.apkovl.tar.gz" "$(cat $f)"
expect "OpenWrt host script: the port that netbooted (BOOTIF)" \
    ' ip=dhcp BOOTIF=01-${netX/mac:hexhyp} ' "$(grep '^kernel ' $f)"
expect "OpenWrt host script: the warning names the disk" "Disk vda will be erased." "$(cat $f)"
[ "$(grep -v '^#' $f | awk 'NF' | tail -1)" = boot ] && pass "OpenWrt host script: it ends with boot" ||
    fail "OpenWrt host script: no boot at its end: $(cat $f)"
grep -q '@' $f && fail "OpenWrt host script: a placeholder left: $(grep @ $f)" ||
    pass "OpenWrt host script: no placeholder left"
expect "OpenWrt UEFI host script: the UEFI image" \
    "set image \${base}/openwrt/$NB_OPENWRT_VERSION/$NB_OPENWRT_UEFI" "$(cat $H/www/hosts/52-54-00-4e-42-0e.ipxe)"
expect "OpenWrt: the record names Alpine, the carrier" "carrier=alpine $NB_ALPINE_VERSION" \
    "$(cat $H/.armed/nb-openwrt-bios)"
[ -f $H/www/hosts/52-54-00-4e-42-0d.erase.sh ] && pass "OpenWrt host: its erase.sh" ||
    fail "OpenWrt host: no erase.sh"
f=$H/www/openwrt/hosts/52-54-00-4e-42-0d.apkovl.tar.gz
list=$(tar -tzf $f 2>&1)
for l in etc/local.d/netboot-install.start etc/runlevels/default/local etc/.default_boot_services \
    etc/netboot/sysupgrade.tgz; do
	expect "OpenWrt apkovl: $l" "$l" "$list"
done
mkdir $T/wovl && (cd $T/wovl && tar -xzf $f)
st=$T/wovl/etc/local.d/netboot-install.start
[ -x $st ] && pass "OpenWrt apkovl: the start script can run" || fail "OpenWrt start script not executable"
grep -qE '@[A-Z][A-Z0-9_]*@' $st && fail "OpenWrt start script: a placeholder left: $(grep @ $st)" ||
    pass "OpenWrt start script: no placeholder left"
grep -qx 'srv=10.0.2.2' $st && pass "OpenWrt start script: the boot server" ||
    fail "OpenWrt start script: srv: $(grep '^srv=' $st)"
expect "OpenWrt start script: it fetches the host's erase.sh" \
    "wget -q -O /tmp/erase.sh \"http://\$srv/hosts/52-54-00-4e-42-0d.erase.sh\"" "$(cat $st)"
expect "OpenWrt start script: it writes the BIOS image" \
    "wget -q -O - \"http://\$srv/openwrt/$NB_OPENWRT_VERSION/$NB_OPENWRT_BIOS\"" "$(cat $st)"
# The size and SHA256 of the image unpacked: fetch wrote them in IMAGE.raw
read -r rsize rsha < $H/www/openwrt/$NB_OPENWRT_VERSION/$NB_OPENWRT_BIOS.raw
expect "OpenWrt start script: it reads the image's size back" \
    "head -c $rsize \"/dev/\$disk\"" "$(cat $st)"
expect "OpenWrt start script: and checks its SHA256" "[ \"\$got\" = $rsha ]" "$(cat $st)"
expect "OpenWrt start script: it says written, then the reboot" \
    'wget -q -T 10 -O /dev/null "http://$srv/written?nb-openwrt-bios" || true
say "starting OpenWrt"
reboot' "$(cat $st)"
[ "$(grep -n '^sh /tmp/erase.sh' $st | cut -d: -f1)" -lt "$(grep -n 'gunzip -c | dd' $st | cut -d: -f1)" ] &&
    pass "OpenWrt start script: the erase runs before the write" || fail "OpenWrt start script: no erase before the write"
# 3.8.0's first rehearsal: the archive kept the owner of the user who made
# the folder (no root), OpenWrt's restore kept it, and dropbear refused
# root's key. The start script (root) gives the settings to root, and
# copies that archive
expect "OpenWrt start script: root owns the settings" \
    'chown -R 0:0 /tmp/cfg && (cd /tmp/cfg && tar -czf /tmp/sysupgrade.tgz etc)' "$(cat $st)"
expect "OpenWrt start script: it copies root's archive" \
    'cp /tmp/sysupgrade.tgz /mnt/p1/sysupgrade.tgz ||' "$(cat $st)"
grep -q '^cp /etc/netboot/sysupgrade.tgz' $st && fail "OpenWrt start script: copies the archive as it came" ||
    pass "OpenWrt start script: not the archive as it came"
# A failed install zeroes the start of the disk: run fail() on a file
# (a file for /dev/$disk; OpenBSD's dd has no conv=fsync, busybox's has)
awk '/^fail\(\) \{/ { on = 1 } on { print } on && /^}$/ { exit }' $st |
    sed 's|of="/dev/$disk"|of="$disk"|; s/ conv=fsync//' > $T/wovl/fail.sh
dd if=/dev/urandom of=$T/wovl/disk bs=1048576 count=2 2>/dev/null
out=$(sh -c '. "$1"; disk=$2; say() { echo "$*"; }; fail "the test"; echo after' sh \
    $T/wovl/fail.sh $T/wovl/disk 2>&1)
grep -q 'of="/dev/$disk"' $st && pass "OpenWrt fail(): it zeroes the disk itself, /dev/\$disk" ||
    fail "OpenWrt fail(): no dd to /dev/\$disk"
[ "$(dd if=$T/wovl/disk bs=1048576 count=1 2>/dev/null | tr -d '\0' | wc -c | tr -d ' ')" = 0 ] &&
    pass "OpenWrt start script: fail zeroes the first MiB of the disk" || fail "OpenWrt fail(): disk not zeroed: $out"
case $out in *after*) fail "OpenWrt fail(): it did not stop" ;; *) pass "OpenWrt fail(): it stops" ;; esac
# The settings, which OpenWrt's first boot restores
mkdir $T/wcfg && (cd $T/wcfg && tar -xzf $T/wovl/etc/netboot/sysupgrade.tgz)
W=$T/wcfg/etc
for f in config/network config/dhcp config/system config/dropbear uci-defaults/99-netboot rc.local \
    netboot-done.sh dropbear/authorized_keys; do
	[ -f $W/$f ] && pass "OpenWrt settings: $f" || fail "OpenWrt settings: no $f"
done
grep -rqE '@[A-Z][A-Z0-9_]*@' $W && fail "OpenWrt settings: a placeholder left: $(grep -rE '@[A-Z][A-Z0-9_]*@' $W)" ||
    pass "OpenWrt settings: no placeholder left"
# The vendor's defaults have a static 192.168.1.1, a DHCP server and RA
# on lan: on our LAN those would be a second DHCP server (22.4)
grep -rq '192\.168\.1\.' $W && fail "OpenWrt settings: the vendor's 192.168.1.x" ||
    pass "OpenWrt settings: not the vendor's 192.168.1.1"
expect "OpenWrt network: lan by DHCP" "option proto 'dhcp'" "$(cat $W/config/network)"
for l in "option ignore		'1'" "option dhcpv4		'disabled'" "option dhcpv6		'disabled'" \
    "option ra		'disabled'" "config odhcpd 'odhcpd'"; do
	expect "OpenWrt dhcp: $l" "$l" "$(cat $W/config/dhcp)"
done
expect "OpenWrt dropbear: no password login" "option PasswordAuth	'off'" "$(cat $W/config/dropbear)"
expect "OpenWrt dropbear: no root password login" "option RootPasswordAuth	'off'" "$(cat $W/config/dropbear)"
expect "OpenWrt system: the host's name" "option hostname		'nb-openwrt-bios'" "$(cat $W/config/system)"
tz=$(sed -n 's/^NB_TIMEZONE=//p' $NB_CONF)
expect "OpenWrt system: the zone's name" "option zonename		'$tz'" "$(cat $W/config/system)"
expect "OpenWrt system: the zone's rule, from the zone file" \
    "option timezone		'$(tail -1 /usr/share/zoneinfo/$tz)'" "$(cat $W/config/system)"
expect "OpenWrt system: the time from the boot server" "list server		'10.0.2.2'" "$(cat $W/config/system)"
expect "OpenWrt: the port with the host's MAC" "mac=52:54:00:4e:42:0d" "$(cat $W/uci-defaults/99-netboot)"
expect "OpenWrt: an inventory host's root is not locked, has no password" \
    "sed -i 's|^root:[^:]*:|root:*:|' /etc/shadow" "$(cat $W/uci-defaults/99-netboot)"
expect "OpenWrt: the key" "$(sed -n 1p $KEYF)" "$(cat $W/dropbear/authorized_keys)"
expect "OpenWrt: the call home" "done?nb-openwrt-bios" "$(cat $W/netboot-done.sh)"
[ ! -e $W/profile.d ] && pass "OpenWrt settings: no proxy, as the host has none" ||
    fail "OpenWrt settings: a proxy file: $(ls $W/profile.d)"
# The modes in the archive: dropbear refuses a key file that others can read
tar -tzvf $T/wovl/etc/netboot/sysupgrade.tgz > $T/wtv 2>&1
for m in "drwx------ etc/dropbear" "-rw------- etc/dropbear/authorized_keys" \
    "-rwxr-xr-x etc/uci-defaults/99-netboot" "-rwxr-xr-x etc/netboot-done.sh"; do
	awk -v m="${m%% *}" -v n="${m#* }" '$1 == m && ($NF == n || $NF == n "/") { f = 1 } END { exit !f }' $T/wtv &&
	    pass "OpenWrt settings: $m" || fail "OpenWrt settings: not $m: $(grep "${m#* }" $T/wtv)"
done
rm -rf $T/wovl $T/wcfg
PB1=$H/www/proxmox/hosts/52-54-00-4e-42-0b.firstboot.sh
sh -n $PB1 && pass "Proxmox VE first-boot script: sh -n" || fail "Proxmox VE first-boot script: syntax"
expect "first-boot script: the user, with sudo" "useradd -m -s /bin/bash -G sudo 'alice'" "$(cat $PB1)"
expect "first-boot script: the user's key" "$(sed -n 1p $KEYF)" "$(cat $PB1)"
expect "first-boot script: the web page's Administrator role" \
    "pveum acl modify / --users 'alice@pam' --roles Administrator" "$(cat $PB1)"
expect "first-boot script: root logs in by key only (D30)" "PermitRootLogin prohibit-password" "$(cat $PB1)"
expect "first-boot script: no password, so no password login" \
    "[ -n '' ] || echo 'PasswordAuthentication no'" "$(cat $PB1)"
expect "first-boot script: its copy goes (D31)" "rm -f /var/lib/proxmox-first-boot/proxmox-first-boot" "$(cat $PB1)"
[ "$(tail -2 $PB1 | sed -n 1p)" = "curl -fsS -m 10 --noproxy '*' -o /dev/null 'http://10.0.2.2/done?nb-proxmox-bios' || true" ] &&
    pass "first-boot script: its last step calls home" || fail "first-boot script: its end: $(tail -3 $PB1)"
grep -qE '@[A-Z][A-Z0-9_]*@' $PB1 && fail "first-boot script: a placeholder left" ||
    pass "first-boot script: no placeholder left"
# Each folder's ISO names that folder's answer script
PI=$H/www/proxmox/iso/$NB_PROXMOX_VERSION
[ -f $PI.iso ] && pass "Proxmox VE: the rehearsal folder has its own ISO" || fail "no $PI.iso"
expect "Proxmox VE: the rehearsal folder's ISO names its server" 'url = "http://10.0.2.2/proxmox/answer"' \
    "$(cat $PI.mode 2>&1)"
grep -aq 'url = "http://10.0.2.2/proxmox/answer"' $PI.iso && grep -aq auto-installer-mode.toml $PI.iso &&
    pass "Proxmox VE: the ISO holds the mode file, by its name" || fail "Proxmox VE: no mode file in $PI.iso"
grep -aq "stand-in for proxmox/$NB_PROXMOX_VERSION/tree/pve-installer.squashfs" $PI.iso &&
    pass "Proxmox VE: the ISO holds the download's tree" || fail "Proxmox VE: the tree is not in $PI.iso"
expect "Proxmox VE: the production folder's ISO names the server" 'url = "http://192.168.10.1/proxmox/answer"' \
    "$(cat $P/www/proxmox/iso/$NB_PROXMOX_VERSION.mode 2>&1)"
for c in bin/sh bin/dd bin/cat proxmox-answer; do
	[ "$(stat -f %Lp $H/cgi/$c 2>&1)" = 555 ] || fail "cgi/$c: $(ls -l $H/cgi/$c 2>&1)"
done
pass "Proxmox VE: the answer script, sh, dd and cat in cgi/, mode 555"
[ -d $H/www/run ] && pass "www/run, for slowcgi's socket" || fail "no www/run"
# 2.14.0: written under temporary names, then renamed: none is left
[ -z "$(find $H -name '.new.*')" ] && pass "install leaves no temporary file" ||
    fail "temporary files left: $(find $H -name '.new.*')"
f=$H/www/ubuntu/hosts/52-54-00-4e-42-03/user-data
expect "user-data: the host name" "hostname: nb-ubuntu-bios" "$(cat $f)"
expect "user-data: the disk" "path: /dev/vda" "$(cat $f)"
expect "user-data: the key" "$(sed -n 1p $KEYF)" "$(cat $f)"
expect "user-data: sudo without a password" 'sudo: "ALL=(ALL) NOPASSWD:ALL"' "$(cat $f)"
# 2.13.0: the last step calls home, past the proxy; a failure never fails
# the install
expect "user-data: late-commands call home, with the host's name" \
    "- sh -c 'curl -fsS -m 10 --noproxy \"*\" -o /dev/null \"http://10.0.2.2/done?nb-ubuntu-bios\" || true'" "$(cat $f)"
# An older install's LVM on the disk stopped the install (Phase 6 pilot):
# early-commands run erase.sh before the installer probes the disks, and a
# failed fetch or erase stops the install (sh of a missing file fails)
expect "user-data: early-commands" "early-commands:" "$(cat $f)"
expect "user-data: early-commands fetch and run the host's erase.sh" \
    "sh -c 'curl -fsS -o /tmp/erase.sh http://10.0.2.2/hosts/52-54-00-4e-42-03.erase.sh || wget -q -O /tmp/erase.sh http://10.0.2.2/hosts/52-54-00-4e-42-03.erase.sh; sh /tmp/erase.sh'" "$(cat $f)"
# (/dev/null, of the call home, is not a disk)
[ "$(grep -o '/dev/[a-z0-9]\{1,\}' $f | grep -vx /dev/null | sort -u)" = /dev/vda ] &&
    pass "user-data names no disk but /dev/vda" || fail "user-data disks: $(grep -o '/dev/[a-z0-9]\{1,\}' $f | sort -u)"
# erase.sh writes the disk it erased; the second command puts it in the
# installer's own copy, which it reads again after early-commands
expect "user-data: the erased disk goes into /autoinstall.yaml" \
    "- 'sh -c ''sed -i \"s|path: /dev/vda|path: /dev/\$(cat /tmp/netboot-disk)|\" /autoinstall.yaml'''" "$(cat $f)"
# In YAML an unquoted item with ": " starts a mapping: the first version of
# that line made the whole user-data invalid (validate-answers.sh, Phase 9)
[ -z "$(grep '^    - sh ' $f | grep ': ')" ] && pass "user-data: no unquoted early-command has \": \"" ||
    fail "user-data: an unquoted early-command with \": \": $(grep '^    - sh ' $f | grep ': ')"
expect "user-data: Ubuntu minimized by default" "id: ubuntu-server-minimal" "$(cat $f)"
expect "user-data: no proxy by default" "# no package proxy" "$(cat $f)"
expect "user-data: no password by default" "lock_passwd: true" "$(cat $f)"
f=$H/www/obsd-bios/52:54:00:4e:42:01-install.conf
[ -f $f ] && pass "OpenBSD BIOS response file in obsd-bios/, MAC with colons" || fail "no $f"
expect "install.conf: sets from the tree's server" "HTTP Server = 10.0.2.2" "$(cat $f)"
expect "install.conf: the root disk" "Which disk is the root disk = sd0" "$(cat $f)"
expect "install.conf: the site set too" "Set name(s) = -game* -x* +site*" "$(cat $f)"
# Without it the installer names the host NAME.my.domain (pilot, 2026-12-01).
expect "install.conf: the DNS domain" "DNS domain name = home.arpa" "$(cat $f)"
# For a set SHA256.sig does not list, the installer asks two questions
# (rehearsal, 2026-11-30): "Checksum test for site80.tgz failed. Continue
# anyway?", then "Unverified sets: site80.tgz. Continue without
# verification?". Both keys name the site set alone, so a real checksum
# failure, or another unverified set, still stops the install.
expect "install.conf: the site set's failed checksum, and only its, is taken" \
    "Checksum test for site${v%%.*}${v#*.}.tgz failed. Continue anyway = yes" "$(cat $f)"
expect "install.conf: the site set, and only it, may be unverified" \
    "Unverified sets: site${v%%.*}${v#*.}.tgz. Continue without verification = yes" "$(cat $f)"
grep -qE "^Continue (anyway|without)|Checksum test for base" $f &&
    fail "install.conf: it would accept other sets" ||
    pass "install.conf: no answer that accepts other sets"
[ -f $H/www/obsd-uefi/52:54:00:4e:42:02-install.conf ] &&
    pass "OpenBSD UEFI response file in obsd-uefi/" || fail "no UEFI response file"
[ ! -e $H/www/hosts/52-54-00-4e-42-01.ipxe ] &&
    pass "an OpenBSD host gets no iPXE host script" || fail "OpenBSD host script"
f=$H/tftp/10.0.2.101/etc/boot.conf
# 3.0.0: each version's bsd.rd is in its own folder
expect "OpenBSD: its own boot.conf, by its fixed address, loads its version's installer" \
    "set image openbsd/$NB_OPENBSD_VERSION/bsd.rd" "$(cat $f 2>&1)"
grep -q '^set image .*:' $f && fail "armed boot.conf: a device in set image" ||
    pass "armed boot.conf: no device in set image"
grep '^echo' $f | grep -q '[,()]' && fail "armed boot.conf: echo with , or ( )" ||
    pass "armed boot.conf: echo lines without , or ( )"
[ -z "$(long_echo $f)" ] && pass "armed boot.conf: echo lines of 6 words or fewer" ||
    fail "armed boot.conf: echo lines too long for boot: $(long_echo $f)"
expect "OpenBSD: its boot.conf warns about the disk" "Erasing disk sd0 in 15 seconds" "$(cat $f 2>&1)"
expect "OpenBSD: and waits before it installs" "set timeout 15" "$(cat $f 2>&1)"
# 3.8.2: the warning named cancel by its old name, disarm
expect "OpenBSD: its boot.conf says how to cancel" "and then run netboot cancel nb-openbsd-bios" "$(cat $f 2>&1)"
grep -q disarm $f && fail "armed boot.conf: the old name disarm" ||
    pass "armed boot.conf: no old command name"
f=$H/www/oel9/hosts/52-54-00-4e-42-05.ks
expect "kickstart: the disk comes from %pre" "%include /tmp/netboot-disk.ks" "$(cat $f)"
expect "kickstart: the key" "sshkey --username=alice" "$(cat $f)"
expect "kickstart: no password by default" "user --name=alice --groups=wheel --lock" "$(cat $f)"
# 2.13.0: the last step calls home, in the installer (it has curl)
expect "kickstart: the last section calls home" "# The last step: tell the server that the install has finished" \
    "$(sed -n '/^%post --nochroot$/,$p' $f)"
expect "kickstart: its call home, with the host's name" \
    "curl -fsS -m 10 --noproxy '*' -o /dev/null 'http://10.0.2.2/done?nb-oel9-bios' || true
%end" "$(cat $f)"
[ "$(tail -1 $f)" = %end ] && [ "$(grep -n '^%post --nochroot' $f | tail -1 | cut -d: -f1)" -gt \
    "$(grep -n '^%post$' $f | cut -d: -f1)" ] && pass "kickstart: the call home is the last section" ||
    fail "kickstart: the call home is not last"
# Old LVM where a new partition starts was switched on by udev before the
# installer could wipe it (Oracle Linux over Alpine over Oracle Linux,
# 2026-12-01). %pre turns that off: run its lvm.conf change on a copy.
pre=$(awk '/^%pre/ { on = 1; next } /^%end/ { on = 0 } on' $f)
[ -n "$pre" ] && pass "kickstart: a %pre section" || fail "kickstart: no %pre"
grep -qx '%pre --erroronfail' $f && pass "kickstart: a failed %pre stops the install" ||
    fail "kickstart: %pre without --erroronfail"
expect "kickstart: %pre fetches the host's erase.sh" \
    "curl -fsS -o /tmp/erase.sh http://10.0.2.2/hosts/52-54-00-4e-42-05.erase.sh || exit 1" "$pre"
expect "kickstart: %pre runs it" "sh /tmp/erase.sh || exit 1" "$pre"
mkdir -p $T/ksroot/etc/lvm
printf 'config {\n}\nactivation {\n\tudev_sync = 1\n}\n' > $T/ksroot/etc/lvm/lvm.conf
# What erase.sh leaves: the name of the disk it erased
print vda > $T/ksroot/netboot-disk
# Without the erase: it needs the network and a Linux disk
print -r -- "$pre" | grep -v -e '^curl' -e '^sh ' -e '^vgchange' | sed "s|/tmp/|$T/ksroot/|g; s|/etc/lvm/|$T/ksroot/etc/lvm/|g" > $T/ksroot/pre.sh
sh $T/ksroot/pre.sh
[ "$(cat $T/ksroot/netboot-disk.ks 2>&1)" = "ignoredisk --only-use=vda
clearpart --all --initlabel --drives=vda
bootloader --boot-drive=vda" ] && pass "kickstart: %pre writes the disk lines for the erased disk" ||
    fail "kickstart: netboot-disk.ks: $(cat $T/ksroot/netboot-disk.ks 2>&1)"
[ "$(awk '/^activation \{/ { on = 1 } on && /auto_activation_volume_list/ { print "in"; exit }' $T/ksroot/etc/lvm/lvm.conf)" = in ] &&
    pass "kickstart: %pre puts an empty auto_activation_volume_list in lvm.conf's activation section" ||
    fail "kickstart: lvm.conf after %pre: $(cat $T/ksroot/etc/lvm/lvm.conf)"
expect "kickstart: the list is empty" "auto_activation_volume_list = []" "$(cat $T/ksroot/etc/lvm/lvm.conf)"
f=$H/www/alpine/hosts/52-54-00-4e-42-07.apkovl.tar.gz
list=$(tar -tzf $f 2>&1)
expect "apkovl: the start script" "etc/local.d/netboot-install.start" "$list"
expect "apkovl: local runs at boot" "etc/runlevels/default/local" "$list"
expect "apkovl: the answers" "etc/netboot/answers" "$list"
# Without it the first Alpine rehearsal started no boot services, loaded
# no kernel modules, and could not mount its new disk.
expect "apkovl: Alpine's own boot services too" "etc/.default_boot_services" "$list"
mkdir $T/ovl && (cd $T/ovl && tar -xzf $f)
[ -x $T/ovl/etc/local.d/netboot-install.start ] && pass "apkovl: the start script can run" ||
    fail "start script not executable"
expect "apkovl: setup-disk on the disk that erase.sh erased" \
    'disk=$(cat /tmp/netboot-disk) || exit 1
ERASE_DISKS=/dev/$disk setup-disk -m sys /dev/$disk || exit 1' \
    "$(cat $T/ovl/etc/local.d/netboot-install.start)"
expect "apkovl: no password for root" "passwd -l root" \
    "$(cat $T/ovl/etc/local.d/netboot-install.start)"
# 2.13.0: the call home, after setup-disk and before the reboot
expect "apkovl: the last step calls home, then the reboot" \
    'wget -q -T 10 -O /dev/null "http://10.0.2.2/done?nb-alpine-bios" || true
reboot' "$(cat $T/ovl/etc/local.d/netboot-install.start)"
# setup-disk copies only what lbu saves (/etc): the first installed
# rehearsal had the user but not the key in /home.
expect "apkovl: the user is not locked, so sshd takes the key" \
    "sed -i 's/^alice:![^:]*:/alice:*:/' /etc/shadow" \
    "$(cat $T/ovl/etc/local.d/netboot-install.start)"
expect "apkovl: the user's home, with the key, goes to the disk" \
    "lbu include /home/alice" "$(cat $T/ovl/etc/local.d/netboot-install.start)"
# The installed system's repositories are Alpine's mirror, not the boot
# server's netboot tree, which has no community and no updates (A7,
# 2026-12-01). The start script writes a first-boot script for that,
# before setup-disk copies /etc: run it on a copy.
st=$T/ovl/etc/local.d/netboot-install.start
awk '/^cat > \/etc\/local.d\/netboot-repos.start <</ { on = 1; next } /^REPOS$/ { on = 0 } on' $st > $T/ovl/repos.sh
[ -s $T/ovl/repos.sh ] && pass "apkovl: the start script writes the first-boot repository script" ||
    fail "apkovl: no netboot-repos.start in the start script"
[ "$(grep -n 'netboot-repos.start <<' $st | cut -d: -f1)" -lt "$(grep -n '^ERASE_DISKS=.*setup-disk' $st | cut -d: -f1)" ] &&
    pass "apkovl: the script is there before setup-disk copies /etc" || fail "apkovl: netboot-repos.start comes after setup-disk"
mkdir -p $T/aroot/etc/apk $T/aroot/etc/local.d
print http://10.0.2.2/alpine/3.24.4/apks > $T/aroot/etc/apk/repositories
: > $T/aroot/etc/local.d/netboot-repos.start
sed "s|/etc/|$T/aroot/etc/|g" $T/ovl/repos.sh > $T/ovl/repos-run.sh
sh $T/ovl/repos-run.sh
[ "$(cat $T/aroot/etc/apk/repositories)" = "https://dl-cdn.alpinelinux.org/alpine/v${NB_ALPINE_VERSION%.*}/main
https://dl-cdn.alpinelinux.org/alpine/v${NB_ALPINE_VERSION%.*}/community" ] &&
    pass "apkovl: the installed system uses Alpine's mirror, main and community" ||
    fail "apkovl: repositories: $(cat $T/aroot/etc/apk/repositories)"
[ ! -e $T/aroot/etc/local.d/netboot-repos.start ] && pass "apkovl: the first-boot script removes itself" ||
    fail "apkovl: netboot-repos.start is still there"
expect "apkovl: the start script fetches the host's erase.sh" \
    "wget -q -O /tmp/erase.sh http://10.0.2.2/hosts/52-54-00-4e-42-07.erase.sh || exit 1" "$(cat $st)"
[ "$(grep -n '^sh /tmp/erase.sh || exit 1$' $st | cut -d: -f1)" -lt "$(grep -n '^ERASE_DISKS=' $st | cut -d: -f1)" ] &&
    pass "apkovl: the erase runs before setup-disk" || fail "apkovl: no erase before setup-disk"
# 3.3.0: FreeBSD's answer file: bsdinstall runs its first part (the
# preamble) in the installer, and the part from #!/bin/sh in the new system
f=$H/www/freebsd/hosts/52-54-00-4e-42-09.installerconfig
[ -f $f ] && pass "FreeBSD's answer file in freebsd/hosts/" || fail "no $f"
pre=$(sed '/^#!/,$d' $f)
post=$(sed -n '/^#!\/bin\/sh$/,$p' $f)
sh -n $f && pass "installerconfig: sh -n" || fail "installerconfig: syntax"
expect "installerconfig: fetches and runs the host's erase.sh" \
    'fetch -q -T 30 -o /tmp/erase.sh "http://10.0.2.2/hosts/52-54-00-4e-42-09.erase.sh"
sh /tmp/erase.sh' "$pre"
expect "installerconfig: the dist sets from the boot server" \
    "BSDINSTALL_DISTSITE=http://10.0.2.2/freebsd/$NB_FREEBSD_VERSION/dists" "$pre"
expect "installerconfig: ZFS on the disk that erase.sh erased" 'ZFSBOOT_DISKS=$(cat /tmp/netboot-disk)' "$pre"
expect "installerconfig: for BIOS and UEFI" "ZFSBOOT_BOOT_TYPE=BIOS+UEFI" "$pre"
[ "$(grep -n '^sh /tmp/erase.sh$' $f | cut -d: -f1)" -lt "$(grep -n '^export ZFSBOOT_DISKS=' $f | cut -d: -f1)" ] &&
    pass "installerconfig: the erase comes before the disk is read" || fail "installerconfig: the erase is not first"
expect "installerconfig: the host name" "sysrc hostname=nb-freebsd-bios.home.arpa" "$post"
expect "installerconfig: the key" "$(sed -n 1p $KEYF)" "$post"
expect "installerconfig: no password, so no password login" "PasswordAuthentication no" "$post"
expect "installerconfig: root is locked" "pw usermod root -h -" "$post"
expect "installerconfig: doas without a password" "permit nopass alice" "$post"
expect "installerconfig: a step that fails stops the install" "set -e" "$post"
[ "$(tail -1 $f)" = 'fetch -q -T 10 -o /dev/null "http://10.0.2.2/done?nb-freebsd-bios" || true' ] &&
    pass "installerconfig: the last step calls home, with the host's name" ||
    fail "installerconfig: its last line: $(tail -1 $f)"
grep -q '@' $f && fail "installerconfig: a placeholder left: $(grep @ $f)" || pass "installerconfig: no placeholder left"
expect "FreeBSD UEFI host: its own answer file" "sysrc hostname=nb-freebsd-uefi.home.arpa" \
    "$(cat $H/www/freebsd/hosts/52-54-00-4e-42-0a.installerconfig 2>&1)"

print "== Proxmox VE's answer script (3.6.0)"
# slowcgi runs it in cgi/; here it runs as it is, and finds the answer
# files beside it
C=$H/cgi/proxmox-answer
cgi() {	# cgi METHOD FILE: the script's answer to the body in FILE
	env -i PATH=/bin REQUEST_METHOD=$1 CONTENT_LENGTH=$(wc -c < $2 | tr -d ' ') sh $C < $2 2>&1
}
body() { print -rn -- "$1" > $T/body; }
body '{"network_interfaces":[{"link":"enp0s2","mac":"52:54:00:4E:42:0B"}]}'
out=$(cgi POST $T/body)
expect "answer script: a known MAC, in upper case as the installer sends it" "Status: 200 OK" "$out"
expect "answer script: as TOML" "Content-Type: application/toml" "$out"
expect "answer script: the host's answer file" 'fqdn = "nb-proxmox-bios.home.arpa"' "$out"
body '{"a":"aa:bb:cc:dd:ee:ff","b":"52:54:00:4e:42:0c"}'
expect "answer script: the first MAC that has a file" 'fqdn = "nb-proxmox-uefi.home.arpa"' "$(cgi POST $T/body)"
body '{"mac":"aa:bb:cc:dd:ee:ff"}'
out=$(cgi POST $T/body)
expect "answer script: an unknown MAC" "Status: 404 Not Found" "$out"
case $out in *fqdn*) fail "answer script: an answer for an unknown MAC" ;; *) pass "answer script: no answer for an unknown MAC" ;; esac
expect "answer script: a GET" "Status: 405 Method Not Allowed" "$(cgi GET /dev/null)"
body '{"mac":"../../www/boot"}'
expect "answer script: a path is no MAC" "Status: 404" "$(cgi POST $T/body)"
# httpd refuses a body over 64 KB; the script reads 64 KB at most
{ dd if=/dev/zero bs=1024 count=70 2>/dev/null | tr '\0' x; print -n 52:54:00:4e:42:0b; } > $T/body
expect "answer script: a MAC past 64 KB does not count" "Status: 404" "$(cgi POST $T/body)"
{ print -n 52:54:00:4e:42:0b; dd if=/dev/zero bs=1024 count=70 2>/dev/null | tr '\0' x; } > $T/body
expect "answer script: a MAC in the first 64 KB counts" "Status: 200 OK" "$(cgi POST $T/body)"
# Spike P0: slowcgi's chroot has no /dev, a redirect to /dev/null fails,
# and the shell skips the command: the script answered 404
grep -v "^[[:space:]]*#" $C | grep -q /dev/null && fail "answer script: a redirect to /dev/null" ||
    pass "answer script: no redirect to /dev/null"
# serve-stage: its httpd sends the POST to the script; a large body is
# refused before
out=$($N -r $ROOT -n serve-stage -t $H 2>&1)
expect "serve-stage -n: httpd sends Proxmox VE's POST to the answer script" 'location "/proxmox/answer" {' "$out"
expect "serve-stage -n: slowcgi's socket in httpd's chroot" 'socket "/run/slowcgi.sock"' "$out"
expect "serve-stage -n: a body of 64 KB at most" "connection max request body 65536" "$out"
expect "serve-stage -n: its own slowcgi" "would run slowcgi in $H/cgi" "$out"
# the example httpd.conf: the same
grep -q 'location "/proxmox/answer"' $R/examples/httpd.conf && grep -q 'connection max request body 65536' $R/examples/httpd.conf &&
    pass "examples/httpd.conf: Proxmox VE's answer script" || fail "examples/httpd.conf: no location for the answer script"

print "== erase.sh"
# Leftovers of older installs broke the pilot twice (2026-12-01): an old
# LVM came back at a new partition, and an old XFS journal inside a new
# volume. Each Linux install now erases its disk first, with erase.sh;
# each FreeBSD install too (3.3.0).
for m in 03 04 05 06 07 08 09 0a; do
	[ -f $H/www/hosts/52-54-00-4e-42-$m.erase.sh ] || fail "no erase.sh for 52-54-00-4e-42-$m"
done
pass "each armed Linux and FreeBSD host has its erase.sh"
[ ! -e $H/www/hosts/52-54-00-4e-42-01.erase.sh ] && [ ! -e $H/www/hosts/52-54-00-4e-42-02.erase.sh ] &&
    pass "OpenBSD hosts get no erase.sh" || fail "an OpenBSD host has an erase.sh"
E=$H/www/hosts/52-54-00-4e-42-03.erase.sh
expect "erase.sh: the armed disk" "name=vda" "$(cat $E)"
expect "erase.sh: quick from the rehearsal inventory" "mode=quick" "$(cat $E)"
sh -n $E && pass "erase.sh: sh -n" || fail "erase.sh: syntax"
# The inventory's fourth column. The rehearsals keep both ways (D39,
# 3.7.0): the BIOS cases quick, the UEFI cases full
expect "erase.sh: full from the rehearsal inventory" "mode=full" \
    "$(cat $H/www/hosts/52-54-00-4e-42-04.erase.sh 2>&1)"
# inv COLUMNS...: the rehearsal inventory, nb-ubuntu-uefi with these
# columns after its disk
inv() {
	awk -v OFS='\t' -v c="$*" '$1 == "nb-ubuntu-uefi" { $0 = $1 OFS $2 OFS $3 (c == "" ? "" : OFS c) } { print }' \
	    $R/rehearse/inventory
}
inv quick > $T/inv-quick
out=$($N -r $ROOT $REH -i $T/inv-quick arm -y -t $H nb-ubuntu-uefi 2>&1)
expect "erase.sh: quick from the inventory" "mode=quick" "$(cat $H/www/hosts/52-54-00-4e-42-04.erase.sh 2>&1)"
out=$($N -r $ROOT $REH -i $T/inv-quick check $H 2>&1)
expect "check takes the erase column" "passes every check" "$out"
# 3.7.0: no fourth column is a quick erase (D37; before: full)
inv > $T/inv-none
out=$($N -r $ROOT $REH -i $T/inv-none arm -y -t $H nb-ubuntu-uefi 2>&1)
expect "erase.sh: quick when the inventory says nothing" "mode=quick" \
    "$(cat $H/www/hosts/52-54-00-4e-42-04.erase.sh 2>&1)"
expect "install: a quick erase when the inventory says nothing" \
    "  erases:    vda (the parts that hold old data: quick erase)" "$out"
inv slow > $T/inv-bad
refuse "arm refuses an unknown erase" 'no erase "slow" in the inventory: full or quick' \
    $N -r $ROOT $REH -i $T/inv-bad arm -y -t $H nb-ubuntu-uefi
refuse "check refuses an unknown erase" "nb-ubuntu-uefi: no erase slow, full or quick" \
    $N -r $ROOT $REH -i $T/inv-bad check $H
inv quick no extra > $T/inv-bad
refuse "check refuses a sixth column" "is not NAME OS DISK [ERASE [UPDATE]]" $N -r $ROOT $REH -i $T/inv-bad check $H
# 3.5.0: the fifth column is update, yes or no
inv quick maybe > $T/inv-bad
refuse "check refuses an unknown update" "nb-ubuntu-uefi: no update maybe, yes or no" \
    $N -r $ROOT $REH -i $T/inv-bad check $H
out=$($N -r $ROOT $REH arm -y -t $H nb-ubuntu-uefi 2>&1)
expect "install: what a full erase erases" "  erases:    vda (all of it: full erase)" "$out"

# Run it: a 64 MiB file of 0xff bytes is the disk, with stand-ins for the
# Linux commands and a /sys with two partitions at 1 and 20 MiB
ET=$T/erase
EB=$T/erase-bin
mkdir -p $EB
for c in vgchange mdadm swapoff blockdev udevadm dmsetup; do
	printf '#!/bin/sh\necho "%s $*" >> %s/log\n' $c $T > $EB/$c
done
# blkdiscard: BLK=fail fails (no support), BLK=lie says it zeroed but did not
# BLK=hold zeroes it, but leaves a holder on vda2, as udev switched an old
# LVM on again during the erase (pilot, 2026-12-01)
printf '#!/bin/sh\necho "blkdiscard $*" >> %s/log\ncase $BLK in fail) exit 1 ;; lie) exit 0 ;; esac\neval d=\\${$#}\ndd if=/dev/zero of="$d" bs=1048576 count=64 conv=notrunc 2>/dev/null\n[ "$BLK" = hold ] && mkdir -p $NB_ERASE_TEST/sys/block/vda/vda2/holders && : > $NB_ERASE_TEST/sys/block/vda/vda2/holders/dm-1\nexit 0\n' $T > $EB/blkdiscard
# dmsetup: DM=works removes the device NAME, as the real one does: the
# holders that name its dm-N go
cat > $EB/dmsetup <<EOF
#!/bin/sh
echo "dmsetup \$*" >> $T/log
[ "\$DM" = works ] && [ "\$1" = remove ] || exit 0
for d in \$NB_ERASE_TEST/sys/block/dm-*; do
	[ "\$(cat \$d/dm/name 2>/dev/null)" = "\$2" ] || continue
	rm -f \$NB_ERASE_TEST/sys/block/*/holders/\${d##*/} \$NB_ERASE_TEST/sys/block/*/*/holders/\${d##*/}
done
exit 0
EOF
chmod 755 $EB/*
newdisk() {
	rm -rf $ET; mkdir -p $ET/sys/block/vda/vda1 $ET/sys/block/vda/vda2 $ET/proc
	dd if=/dev/zero bs=1048576 count=64 2>/dev/null | tr '\000' '\377' > $ET/disk
	print 2048 > $ET/sys/block/vda/vda1/start
	print 40960 > $ET/sys/block/vda/vda2/start
	print "Filename Type Size Used Priority" > $ET/proc/swaps
	print "$ET/disk2 partition 1048572 0 -2" >> $ET/proc/swaps
	: > $ET/proc/mounts
	: > $T/log
}
erase() {	# erase MODE: run erase.sh with MODE on $ET
	sed "s/^mode=.*/mode=$1/" $E > $T/erase.sh
	env PATH=$EB:$PATH NB_ERASE_TEST=$ET BLK=${BLK:-} DM=${DM:-} sh $T/erase.sh 2>&1
}
zero_at() {	# zero_at SECTOR: is that sector of the disk all zeros?
	[ "$(dd if=$ET/disk bs=512 skip=$1 count=1 2>/dev/null | tr -d '\000' | wc -c | tr -d ' ')" = 0 ]
}
newdisk; out=$(erase quick); st=$?
[ $st = 0 ] && pass "erase.sh quick: exits 0" || fail "erase.sh quick: exit $st: $out"
expect "erase.sh quick: says what it did" "zeroed the start of 2 partitions, and the first and last 16 MiB" "$out"
ok_z=1
for s in 0 2048 32767 40960 73727 98304 131071; do zero_at $s || ok_z=0; done
[ $ok_z = 1 ] && pass "erase.sh quick: the start, each partition's first 16 MiB and the end are zero" ||
    fail "erase.sh quick: not zero where it should be"
zero_at 36000 || zero_at 73728 || zero_at 98303 || ok_z=2
[ $ok_z = 2 ] && pass "erase.sh quick: the rest is left as it was" || fail "erase.sh quick: zeroed more than it should"
[ "$(wc -c < $ET/disk | tr -d ' ')" = 67108864 ] && pass "erase.sh quick: the disk keeps its size" || fail "erase.sh quick: size changed"
expect "erase.sh: switches off LVM" "vgchange -an" "$(cat $T/log)"
expect "erase.sh: stops md RAID" "mdadm --stop --scan" "$(cat $T/log)"
expect "erase.sh: switches off swap on the disk" "swapoff $ET/disk2" "$(cat $T/log)"
newdisk; out=$(BLK=fail erase full); st=$?
[ $st = 0 ] && expect "erase.sh full: dd when blkdiscard cannot" "zeroing 64 MiB with dd" "$out" ||
    fail "erase.sh full with dd: exit $st: $out"
[ -z "$(tr -d '\000' < $ET/disk | wc -c | tr -d ' ' | grep -v '^0$')" ] &&
    pass "erase.sh full: the whole disk is zero" || fail "erase.sh full: not all zero"
[ "$(wc -c < $ET/disk | tr -d ' ')" = 67108864 ] && pass "erase.sh full: the disk keeps its size" || fail "erase.sh full: size changed"
newdisk; out=$(erase full); st=$?
[ $st = 0 ] && expect "erase.sh full: blkdiscard -z" "zeroed with blkdiscard -z" "$out" ||
    fail "erase.sh full with blkdiscard: exit $st: $out"
# util-linux's blkdiscard refuses a disk with a partition table without -f
expect "erase.sh: blkdiscard with -f" "blkdiscard -f -z $ET/disk" "$(cat $T/log)"
newdisk; out=$(BLK=hold erase full); st=$?
[ $st != 0 ] && expect "erase.sh: stops when something holds a partition again after the erase" \
    "vda2 is in use by dm-1 again after the erase" "$out" || fail "erase.sh: a holder after the erase: $out"
# 3.6.4: a test host (2026-12-13): Ubuntu 24.04's LVM switched the old volume
# group on again during the erase, and only dmsetup removes it after the
# erase (vgchange no longer finds it). 3.6.3 stopped: "sda3 is in use by
# dm-0 again after the erase".
newdisk; mkdir -p $ET/sys/block/dm-1/dm; print ubuntu--vg-ubuntu--lv > $ET/sys/block/dm-1/dm/name
out=$(BLK=hold DM=works erase full); st=$?
[ $st = 0 ] && pass "erase.sh: removes an old LVM that came back during the erase" ||
    fail "erase.sh: an LVM that came back during the erase: exit $st: $out"
expect "erase.sh: dmsetup removes it after the erase" "blkdiscard -f -z $ET/disk
dmsetup remove ubuntu--vg-ubuntu--lv" "$(cat $T/log)"
[ "$(cat $ET/netboot-disk 2>&1)" = vda ] && pass "erase.sh: then writes the disk's name" ||
    fail "erase.sh: no netboot-disk after removing the LVM: $(cat $ET/netboot-disk 2>&1)"
newdisk; out=$(BLK=lie erase full); st=$?
[ $st != 0 ] && expect "erase.sh: the check finds a disk that is not zero" "is not zero at sector 0" "$out" ||
    fail "erase.sh: no check after the erase: $out"
newdisk; mkdir -p $ET/sys/block/vda/vda2/holders $ET/sys/block/dm-0/dm
: > $ET/sys/block/vda/vda2/holders/dm-0
print oldvg-root > $ET/sys/block/dm-0/dm/name
out=$(erase full); st=$?
expect "erase.sh: removes a device-mapper device on the disk" "dmsetup remove oldvg-root" "$(cat $T/log)"
[ $st != 0 ] && expect "erase.sh: stops when a partition is still in use" "vda2 is still in use by dm-0" "$out" ||
    fail "erase.sh: erased a partition in use: $out"
zero_at 0 && fail "erase.sh: wrote before it stopped" || pass "erase.sh: writes nothing when it stops"
newdisk; print "$ET/disk1 /mnt ext4 rw 0 0" > $ET/proc/mounts
out=$(erase full); st=$?
[ $st != 0 ] && expect "erase.sh: stops when a partition is mounted" "$ET/disk1 is mounted on /mnt" "$out" ||
    fail "erase.sh: erased a mounted disk: $out"
newdisk; rm $ET/disk
out=$(erase full); st=$?
[ $st != 0 ] && expect "erase.sh: stops with no disk" "no disk $ET/disk" "$out" || fail "erase.sh: no disk: $out"
out=$(newdisk; erase slow); st=$?
[ $st != 0 ] && expect "erase.sh: stops with an unknown mode" 'no erase mode "slow"' "$out" || fail "erase.sh: mode slow: $out"
# The installer reads the disk's name from what erase.sh writes
newdisk; erase quick >/dev/null
[ "$(cat $ET/netboot-disk 2>&1)" = vda ] && pass "erase.sh: writes the disk's name for the installer" ||
    fail "erase.sh: netboot-disk: $(cat $ET/netboot-disk 2>&1)"
# "auto": the first internal disk by name. Not a loop device, not a
# removable disk (sda), not a disk on USB (sdb): vda, before vdb.
auto_disks() {
	newdisk
	mkdir -p $ET/sys/block/loop0 $ET/sys/block/sda $ET/sys/block/sdb $ET/sys/block/vdb $ET/devices/usb1/1-1
	for d in loop0 sda sdb vda vdb; do print 131072 > $ET/sys/block/$d/size; print 0 > $ET/sys/block/$d/removable; done
	print 1 > $ET/sys/block/sda/removable
	ln -s $ET/devices/usb1/1-1 $ET/sys/block/sdb/device
}
auto_disks
sed "s/^name=.*/name=auto/; s/^mode=.*/mode=quick/" $E > $T/erase.sh
out=$(env PATH=$EB:$PATH NB_ERASE_TEST=$ET sh $T/erase.sh 2>&1); st=$?
[ $st = 0 ] && expect "erase.sh auto: the first internal disk" "the first internal disk is vda" "$out" ||
    fail "erase.sh auto: exit $st: $out"
[ "$(cat $ET/netboot-disk 2>&1)" = vda ] && pass "erase.sh auto: writes vda for the installer" ||
    fail "erase.sh auto: netboot-disk: $(cat $ET/netboot-disk 2>&1)"
auto_disks; print 1 > $ET/sys/block/vda/removable; print 1 > $ET/sys/block/vdb/removable
out=$(env PATH=$EB:$PATH NB_ERASE_TEST=$ET sh $T/erase.sh 2>&1); st=$?
[ $st != 0 ] && expect "erase.sh auto: stops with no internal disk" "no internal disk" "$out" ||
    fail "erase.sh auto with no internal disk: $out"
rm -rf $ET $ET-devices

# 2.11.0: the files only with -v
out=$($N -r $ROOT $REH -n -v arm -y -t $H nb-ubuntu-bios 2>&1)
expect "arm -n -v lists the files" "would write $H/www/ubuntu/hosts/52-54-00-4e-42-03/user-data" "$out"
out=$($N -r $ROOT $REH -n arm -y -t $H nb-ubuntu-bios 2>&1)
case $out in *"would write"*) fail "arm -n lists the files without -v" ;; *) pass "arm -n: no file list without -v" ;; esac
refuse "arm refuses a host not in the inventory" "nosuchhost is not set up: add it first (doas netboot add)" \
    $N -r $ROOT $REH arm -y -t $H nosuchhost
refuse "arm refuses a host that does not netboot" "other does not netboot" \
    $N -r $ROOT -c $T/dhcpd.conf -i $T/inv-other arm -y -t $P other
refuse "arm refuses a host for another server" "is built for 10.0.2.2" \
    $N -r $ROOT $PROD arm -y -t $H pilot
out=$($N -r $ROOT $PROD arm -y -t $P pilot 2>&1)
expect "arm a production host" "pilot waits to install Ubuntu" "$out"
out=$($N -r $ROOT $PROD arm -y -t $P pilot 2>&1)
[ "$(ls $P/.armed)" = pilot ] && [ "$(ls $P/.used | wc -l | tr -d ' ')" = 1 ] &&
    pass "arming again replaces the files and keeps one record" || fail "re-arm: $(ls $P/.armed $P/.used)"
out=$($N -r $ROOT $PROD disarm -t $P pilot 2>&1)
expect "disarm by hand" "pilot no longer waits to install: cancelled" "$out"
[ ! -e $P/www/hosts/52-54-00-4e-42-61.ipxe ] && [ ! -e $P/www/ubuntu/hosts/52-54-00-4e-42-61 ] &&
    pass "disarm removes the files and the host folder" || fail "disarm left files"
refuse "disarm refuses a host that is not armed" "does not wait to install" \
    $N -r $ROOT $PROD disarm -t $P pilot

print "== erase-freebsd.sh (3.3.0)"
# FreeBSD's own erase script: the same work with FreeBSD's tools. Run on
# a 128 MiB file of 0xff bytes, with a stand-in kern.disks and partitions
# at 40 (1024 sectors) and 2048 (200000 sectors)
EF=$H/www/hosts/52-54-00-4e-42-09.erase.sh
expect "erase-freebsd.sh: the armed disk" "name=vtbd0" "$(cat $EF)"
expect "erase-freebsd.sh: quick from the rehearsal inventory" "mode=quick" "$(cat $EF)"
sh -n $EF && pass "erase-freebsd.sh: sh -n" || fail "erase-freebsd.sh: syntax"
FE=$T/ferase
fnew() {	# fnew [MIB]: a new disk of MIB (128) MiB of 0xff bytes
	rm -rf $FE; mkdir -p $FE
	dd if=/dev/zero bs=1048576 count=${1:-128} 2>/dev/null | tr '\000' '\377' > $FE/disk
	printf '40 1024\n2048 200000\n' > $FE/parts
	print "cd0 da0 vtbd0" > $FE/disks
}
ferase() {	# ferase MODE [NAME]: run it with MODE, on disk NAME ("": auto)
	sed "s/^mode=.*/mode=$1/; s/^name=.*/name=${2-vtbd0}/" $EF > $T/erase-fb.sh
	env NB_ERASE_TEST=$FE sh $T/erase-fb.sh 2>&1
}
fzero() {	# fzero SECTOR: is that sector all zeros?
	[ "$(dd if=$FE/disk bs=512 skip=$1 count=1 2>/dev/null | tr -d '\000' | wc -c | tr -d ' ')" = 0 ]
}
fnew; out=$(ferase quick); st=$?
[ $st = 0 ] && expect "erase-freebsd.sh quick: says what it did" \
    "zeroed both ends of 2 partitions, and the first and last 16 MiB" "$out" ||
    fail "erase-freebsd.sh quick: exit $st: $out"
ok_z=1
for z in 0 40 1063 2048 34815 169280 202047 229376 262143; do fzero $z || ok_z=0; done
[ $ok_z = 1 ] && pass "erase-freebsd.sh quick: both ends of each partition and of the disk are zero" ||
    fail "erase-freebsd.sh quick: not zero where it should be"
! fzero 100000 && ! fzero 210000 && pass "erase-freebsd.sh quick: the rest stays" ||
    fail "erase-freebsd.sh quick: it zeroed the middle"
[ "$(cat $FE/netboot-disk 2>&1)" = vtbd0 ] && pass "erase-freebsd.sh: writes the disk for the installer" ||
    fail "erase-freebsd.sh: netboot-disk: $(cat $FE/netboot-disk 2>&1)"
fnew; out=$(ferase full); st=$?
[ $st = 0 ] && expect "erase-freebsd.sh full: with dd" "zeroing 128 MiB with dd" "$out" ||
    fail "erase-freebsd.sh full: exit $st: $out"
[ "$(tr -d '\000' < $FE/disk | wc -c | tr -d ' ')" = 0 ] && pass "erase-freebsd.sh full: all of the disk is zero" ||
    fail "erase-freebsd.sh full: not all zero"
fnew; out=$(ferase quick ""); st=$?
[ $st = 0 ] && expect "erase-freebsd.sh auto: the first internal disk, vtbd before da" \
    "the first internal disk is vtbd0" "$out" || fail "erase-freebsd.sh auto: exit $st: $out"
[ "$(cat $FE/netboot-disk 2>&1)" = vtbd0 ] && pass "erase-freebsd.sh auto: writes the disk it found" ||
    fail "erase-freebsd.sh auto: netboot-disk: $(cat $FE/netboot-disk 2>&1)"
fnew; print "nda1 ada0" > $FE/disks; out=$(ferase quick "")
expect "erase-freebsd.sh auto: NVMe first" "the first internal disk is nda1" "$out"
# 3.3.0: FreeBSD writes a disk unbuffered, 17 ms for each write: blocks
# of 512 bytes made a quick erase take over an hour. A stand-in dd logs
# each block size, then runs dd
mkdir -p $T/fbbin
printf '#!/bin/sh\nfor a; do case $a in bs=*) echo "$a" >> %s/ddlog ;; esac; done\nexec /bin/dd "$@"\n' $T > $T/fbbin/dd
chmod 755 $T/fbbin/dd
fnew; : > $T/ddlog
out=$(sed "s/^mode=.*/mode=quick/" $EF > $T/erase-fb.sh; env PATH=$T/fbbin:$PATH NB_ERASE_TEST=$FE sh $T/erase-fb.sh 2>&1); st=$?
[ $st = 0 ] && [ -s $T/ddlog ] && ! grep -qx 'bs=512' $T/ddlog &&
    pass "erase-freebsd.sh quick: no block of 512 bytes ($(sort -u $T/ddlog | tr '\n' ' '))" ||
    fail "erase-freebsd.sh quick: exit $st, blocks: $(sort $T/ddlog | uniq -c | tr '\n' ' ')"
# gpart counts in the disk's own sectors: 4096 bytes on some disks. The
# same partitions in those: 256 = 2048 of 512 bytes
fnew; print 4096 > $FE/sectorsize; printf '5 128\n256 25000\n' > $FE/parts
out=$(ferase quick); st=$?
ok_z=1
for z in 40 1063 2048 34815 169280 202047; do fzero $z || ok_z=0; done
[ $st = 0 ] && [ $ok_z = 1 ] && ! fzero 100000 &&
    pass "erase-freebsd.sh quick: partitions in sectors of 4096 bytes" ||
    fail "erase-freebsd.sh quick, 4096-byte sectors: exit $st: $out"
ferr() {	# ferr NAME TEXT ARGS: it fails, says TEXT, and writes no disk
	typeset out st
	out=$(ferase $3 "${4-vtbd0}"); st=$?
	[ $st = 1 ] && [ ! -e $FE/netboot-disk ] && expect "erase-freebsd.sh: $1" "$2" "$out" ||
	    fail "erase-freebsd.sh, $1: exit $st: $out"
}
fnew; print "cd0 md0" > $FE/disks
ferr "no internal disk" "no internal disk (kern.disks: cd0 md0)" quick ""
fnew; ferr "an unknown mode" 'no erase mode "slow": full or quick' slow
fnew; print 520 > $FE/sectorsize
ferr "a sector size it does not know" "has sectors of 520 bytes" quick
fnew 32; ferr "a disk too small" "has only 32 MiB" quick
# A write that fails stops it. The first write is in the loop over the
# partitions: a here-document, not a pipe, where exit ends only the pipe
if [ "$(id -u)" != 0 ]; then
	fnew; chmod 444 $FE/disk
	ferr "a write that fails stops it, in the loop too" \
	    "cannot write $FE/disk at sector 40
netboot erase: stopped: $FE/disk is not erased" quick
fi

print "== updates at the end of the install (3.5.0, -U, Phase 18.B)"
# Without update (no fifth column): Ubuntu's installer takes the security
# updates, as it does by itself (D19); the others update nothing
expect "user-data: the security updates by default" "  updates: security" \
    "$(cat $H/www/ubuntu/hosts/52-54-00-4e-42-03/user-data)"
[ ! -e $H/www/hosts/nb-openbsd-bios.update ] && pass "OpenBSD: no update file by default" ||
    fail "OpenBSD: an update file without update"
expect "kickstart: no update by default" 'if [ "no" = yes ]; then' "$(cat $H/www/oel9/hosts/52-54-00-4e-42-05.ks)"
expect "installerconfig: no update by default" "if [ 'no' = yes ]; then" \
    "$(cat $H/www/freebsd/hosts/52-54-00-4e-42-09.installerconfig)"
rm -rf $T/uovl; mkdir $T/uovl
(cd $T/uovl && tar -xzf $H/www/alpine/hosts/52-54-00-4e-42-07.apkovl.tar.gz)
expect "apkovl: no update by default" 'if [ "no" = yes ]; then' "$(cat $T/uovl/etc/local.d/netboot-install.start)"
# Update yes: the inventory's fifth column, for each BIOS host. 3.8.0:
# not OpenWrt's, which updates by a new image only
awk -v OFS='\t' '$1 ~ /^nb-.*-bios$/ && $1 !~ /openwrt/ { $4 = "full"; $5 = "yes" } { print }' \
    $R/rehearse/inventory > $T/inv-upd
awk -v OFS='\t' '$1 == "nb-openwrt-bios" { $5 = "yes" } { print }' $R/rehearse/inventory > $T/inv-owu
refuse "install: OpenWrt, update yes in the inventory" \
    "nb-openwrt-bios: OpenWrt updates by a new image, not in the install" \
    $N -r $ROOT $REH -i $T/inv-owu arm -y -t $H nb-openwrt-bios
[ -f $H/www/openwrt/hosts/52-54-00-4e-42-0d.apkovl.tar.gz ] && [ -f $H/.armed/nb-openwrt-bios ] &&
    pass "install: the refused OpenWrt host still waits, as it was" || fail "install: the refused OpenWrt host changed"
# The size and SHA256 that fetch wrote, and the zone file's rule, are
# checked before they go into the start script and the settings
raw=$H/www/openwrt/$NB_OPENWRT_VERSION/$NB_OPENWRT_BIOS.raw
cp $raw $T/raw.keep
for bad in "" "126353408" "12x 0123" "126353408 $(print x | sha256 | cut -c1-63)" "1 $(print x | sha256)Z"; do
	print -r -- "$bad" > $raw
	refuse "install: OpenWrt, a bad IMAGE.raw: \"$bad\"" "not \"SIZE SHA256\": download OpenWrt" \
	    $N -r $ROOT $REH arm -y -t $H nb-openwrt-bios
done
cp $T/raw.keep $raw
mkdir -p $T/zi/Asia
print 'TZif2 rule; rm -rf /' > $T/zi/Europe/London
refuse "install: OpenWrt, a zone file whose rule has other characters" "no time zone rule at its end" \
    env NB_ZONEINFO=$T/zi $N -r $ROOT $REH arm -y -t $H nb-openwrt-bios
refuse "install: OpenWrt, no zone file" "no time zone rule at its end" \
    env NB_ZONEINFO=$T/nozi $N -r $ROOT $REH arm -y -t $H nb-openwrt-bios
rm -r $T/zi
$N -r $ROOT $REH arm -y -t $H nb-openwrt-bios > /dev/null 2>&1 || fail "arm nb-openwrt-bios again"
out=$($N -r $ROOT $REH -i $T/inv-upd check $H 2>&1)
expect "check takes the update column" "passes every check" "$out"
for h in openbsd ubuntu oel9 alpine freebsd; do
	out=$($N -r $ROOT $REH -i $T/inv-upd arm -y -t $H nb-$h-bios 2>&1) || fail "arm nb-$h-bios, update yes: $out"
	keep "$out"
	case $h in
	ubuntu) expect "install, update yes: Ubuntu says all the updates" "  updates:   all, in the install" "$out" ;;
	*) expect "install, update yes: $h says it updates" "  updates:   at the end of the install" "$out" ;;
	esac
done
# Ubuntu: all the updates (D19)
expect "user-data, update yes: all the updates" "  updates: all" \
    "$(cat $H/www/ubuntu/hosts/52-54-00-4e-42-03/user-data)"
# OpenBSD: install.site is the same for each host: the host's update file
# says yes. It is an answer file: it stays until install.site fetches it.
f=$H/www/hosts/nb-openbsd-bios.update
expect "OpenBSD, update yes: the host's update file" "update=yes" "$(cat $f 2>&1)"
grep -q '@' $f && fail "OpenBSD's update file: a placeholder left: $(grep @ $f)" ||
    pass "OpenBSD's update file: no placeholder left"
grep -qx 'file=www/hosts/nb-openbsd-bios.update' $H/.armed/nb-openbsd-bios &&
    pass "OpenBSD's update file: an answer file of the install" || fail "OpenBSD: update file not in .armed: $(cat $H/.armed/nb-openbsd-bios)"
# Oracle Linux: dnf upgrade in %post, after the installer's choice of UEK
# repository; the last %post --nochroot reports it, before the call home.
# The rehearsal (2026-12-07): the installer's 80-enableUEKR8.ks runs after
# the kickstart's %post, so the update took UEK R7 and left UEK R8's
# kernel old. The first %post --nochroot copies its dnf config-manager
# lines, and %post runs them before the upgrade.
f=$H/www/oel9/hosts/52-54-00-4e-42-05.ks
expect "kickstart, update yes: the installer's UEK choice, then dnf upgrade" \
    'if [ "yes" = yes ]; then
	if { sh -ex /root/netboot-repos.sh && dnf -y upgrade; } \
	    > /root/netboot-update.log 2>&1' "$(cat $f)"
grep -c 'dnf -y upgrade' $f | grep -qx 1 && pass "kickstart: one dnf upgrade" ||
    fail "kickstart: dnf upgrade $(grep -c 'dnf -y upgrade' $f) times"
n1=$(awk '/^%post --nochroot$/ { n++ } n == 1, /^%end$/' $f)
nc=$(awk '/^%post --nochroot$/ { n++ } n == 2, /^%end$/' $f)
[ "$(grep -n '^%post --nochroot$' $f | head -1 | cut -d: -f1)" -lt "$(grep -n '^%post$' $f | cut -d: -f1)" ] &&
    [ "$(grep -n '^%post$' $f | cut -d: -f1)" -lt "$(grep -n '^%post --nochroot$' $f | tail -1 | cut -d: -f1)" ] &&
    pass "kickstart: the UEK choice's %post --nochroot before %post, the report after" ||
    fail "kickstart: the order of the %post sections: $(grep -n '^%post' $f | tr '\n' ' ')"
# Run the first %post --nochroot with the installer's scripts of Oracle
# Linux 9.9 (stand-ins): only the dnf config-manager lines, in order
rm -rf $T/ksu; mkdir -p $T/ksu/ps $T/ksu/mnt/sysroot/root
cat > $T/ksu/ps/80-enableUEKR8.ks <<-'EOF'
	# By default the UEK R7 repo will be disabled
	%post
	dnf config-manager --set-enabled ol9_UEKR8
	dnf config-manager --set-disabled ol9_UEKR7
	%end
	EOF
printf '%%post\necho "Restoring SElinux contexts..."\nrestorecon -ir /etc\n%%end\n' > $T/ksu/ps/80-setfilecons.ks
print -r -- "$n1" | sed '1d; $d' | sed -e "s|/mnt/sysroot/|$T/ksu/mnt/sysroot/|g" \
    -e "s|/usr/share/anaconda/post-scripts/|$T/ksu/ps/|g" > $T/ksu/n1.sh
sh $T/ksu/n1.sh
[ "$(cat $T/ksu/mnt/sysroot/root/netboot-repos.sh 2>&1)" = 'dnf config-manager --set-enabled ol9_UEKR8
dnf config-manager --set-disabled ol9_UEKR7' ] &&
    pass "kickstart's first %post --nochroot: the installer's UEK choice, nothing else" ||
    fail "kickstart's first %post --nochroot: $(cat $T/ksu/mnt/sysroot/root/netboot-repos.sh 2>&1)"
# Without the installer's script (another release): an empty file, and
# the update goes on with the repositories as they are
rm $T/ksu/ps/80-enableUEKR8.ks $T/ksu/mnt/sysroot/root/netboot-repos.sh
sh $T/ksu/n1.sh
[ -f $T/ksu/mnt/sysroot/root/netboot-repos.sh ] && [ ! -s $T/ksu/mnt/sysroot/root/netboot-repos.sh ] &&
    pass "kickstart's first %post --nochroot: no UEK script, an empty file" ||
    fail "kickstart's first %post --nochroot: no UEK script: $(ls -l $T/ksu/mnt/sysroot/root 2>&1)"
rm -r $T/ksu
expect "kickstart, update yes: the installer reports it" \
    'curl -fsS -m 10 --noproxy '"'*'"' -o /dev/null "http://10.0.2.2/$r?nb-oel9-bios" || true' "$nc"
[ "$(print -r -- "$nc" | grep -n 'netboot-update.result' | head -1 | cut -d: -f1)" -lt \
    "$(print -r -- "$nc" | grep -n 'done?nb-oel9-bios' | cut -d: -f1)" ] &&
    pass "kickstart: the report before the call home" || fail "kickstart: the report after the call home: $nc"
mkdir -p $T/ksr/mnt/sysroot/root $T/ksr/bin
cat > $T/ksr/bin/curl <<-EOF
	#!/bin/sh
	echo "\$*" >> $T/ksr/curl.log
	EOF
chmod 755 $T/ksr/bin/curl
for r in updated update-failed ""; do
	: > $T/ksr/curl.log
	[ -z "$r" ] || print $r > $T/ksr/mnt/sysroot/root/netboot-update.result
	print -r -- "$nc" | sed '1d; $d' | sed "s|/mnt/sysroot/|$T/ksr/mnt/sysroot/|g" > $T/ksr/nc.sh
	PATH=$T/ksr/bin:$PATH sh $T/ksr/nc.sh
	got=$(sed 's/.*http:..10.0.2.2//' $T/ksr/curl.log | tr '\n' ' ')
	want="/done?nb-oel9-bios "
	[ -z "$r" ] || want="/$r?nb-oel9-bios /done?nb-oel9-bios "
	[ "$got" = "$want" ] && pass "kickstart's %post --nochroot: ${r:-no update}: $want" ||
	    fail "kickstart's %post --nochroot, ${r:-no update}: $got"
	[ ! -e $T/ksr/mnt/sysroot/root/netboot-update.result ] || fail "kickstart: the result file stays"
done
# Alpine: apk in a chroot of the new system, after setup-disk, before the
# call home
rm -rf $T/uovl; mkdir $T/uovl
(cd $T/uovl && tar -xzf $H/www/alpine/hosts/52-54-00-4e-42-07.apkovl.tar.gz)
st=$T/uovl/etc/local.d/netboot-install.start
sh -n $st && pass "apkovl, update yes: sh -n" || fail "apkovl, update yes: syntax"
expect "apkovl, update yes: apk upgrade in the new system" \
    "chroot /mnt env http_proxy='' https_proxy='' \\
		    sh -c 'apk update && apk upgrade'" "$(cat $st)"
expect "apkovl, update yes: from Alpine's mirror" \
    "printf '%s\n' https://dl-cdn.alpinelinux.org/alpine/v${NB_ALPINE_VERSION%.*}/main https://dl-cdn.alpinelinux.org/alpine/v${NB_ALPINE_VERSION%.*}/community \\
		    > /mnt/etc/apk/repositories" "$(cat $st)"
expect "apkovl, update yes: reports it" 'wget -q -T 10 -O /dev/null "http://10.0.2.2/$r?nb-alpine-bios" || true' "$(cat $st)"
[ "$(grep -n '^ERASE_DISKS=' $st | cut -d: -f1)" -lt "$(grep -n 'apk upgrade' $st | cut -d: -f1)" ] &&
    [ "$(grep -n 'apk upgrade' $st | cut -d: -f1)" -lt "$(grep -n 'done?nb-alpine-bios' $st | cut -d: -f1)" ] &&
    pass "apkovl: the update after setup-disk, before the call home" || fail "apkovl: the update's place"
# setup-disk's sys layout: the root is the third partition
cs=$(sed -n '/^	case \$disk in$/,/^	esac$/p' $st)
for d in vda:/dev/vda3 sda:/dev/sda3 nvme0n1:/dev/nvme0n1p3 mmcblk0:/dev/mmcblk0p3; do
	got=$(disk=${d%%:*}; eval "$cs"; print $root)
	[ "$got" = "${d#*:}" ] && pass "apkovl: the root of ${d%%:*} is ${d#*:}" || fail "apkovl: the root of ${d%%:*}: $got"
done
# Run the update, with stand-ins for mount, findfs, chroot, umount,
# mountpoint and wget, the new system in $T/amnt. A step that fails is a
# failed update: in "( ... ) && r=updated" the shell ignored set -e in
# the ( ), and a root that did not mount went on to apk (3.5.0's tests).
A5=$T/amnt
mkdir -p $A5/bin
for c in mount umount chroot; do
	cat > $A5/bin/$c <<-EOF
		#!/bin/sh
		echo "$c \$*" >> $A5/cmd.log
		[ -f $A5/fail-$c ] || exit 0
		case "\$*" in "\$(cat $A5/fail-$c)"*) exit 1 ;; esac
		EOF
done
printf '#!/bin/sh\necho /dev/vda1\n' > $A5/bin/findfs
printf '#!/bin/sh\nexit 1\n' > $A5/bin/mountpoint
cat > $A5/bin/wget <<-EOF
	#!/bin/sh
	echo "\$*" >> $A5/wget.log
	EOF
chmod 755 $A5/bin/*
sed -n '/^if \[ "yes" = yes \]; then$/,/^fi$/p' $st |
    sed -E "s#/(mnt|tmp/)#$A5/\1#g" > $A5/upd.sh
grep -q 'apk upgrade' $A5/upd.sh && pass "apkovl: its update block, to run" || fail "apkovl: no update block: $(cat $A5/upd.sh)"
# a5run FAIL...: run it, each FAIL a "COMMAND ARGS" that fails
a5run() {
	rm -rf $A5/mnt $A5/tmp $A5/fail-* $A5/cmd.log $A5/wget.log
	mkdir -p $A5/mnt/etc/apk $A5/mnt/var/log $A5/tmp
	print 'UUID=1234-abcd /boot ext4 rw,relatime 0 2' > $A5/mnt/etc/fstab
	for f; do print -r -- "${f#* }" >> $A5/fail-${f%% *}; done
	(disk=vda; PATH=$A5/bin:$PATH; . $A5/upd.sh)
}
a5run
expect "apkovl update: the root, then /boot from the new system's fstab" \
    "mount /dev/vda3 $A5/mnt
mount -t ext4 /dev/vda1 $A5/mnt/boot" "$(cat $A5/cmd.log)"
expect "apkovl update: apk in the chroot" "chroot $A5/mnt env http_proxy= https_proxy= sh -c apk update && apk upgrade" "$(cat $A5/cmd.log)"
expect "apkovl update: updated" "http://10.0.2.2/updated?nb-alpine-bios" "$(cat $A5/wget.log)"
[ -f $A5/mnt/var/log/netboot-update.log ] && pass "apkovl update: its log in the new system" || fail "apkovl update: no log"
a5run "chroot $A5/mnt"
expect "apkovl update: apk fails, update-failed" "http://10.0.2.2/update-failed?nb-alpine-bios" "$(cat $A5/wget.log)"
a5run "mount /dev/vda3"
expect "apkovl update: the root does not mount, update-failed" "http://10.0.2.2/update-failed?nb-alpine-bios" "$(cat $A5/wget.log)"
grep -q '^chroot' $A5/cmd.log && fail "apkovl update: apk after a root that did not mount: $(cat $A5/cmd.log)" ||
    pass "apkovl update: nothing after a step that fails"
# FreeBSD: freebsd-update and pkg upgrade, in an "if" (set -e); the
# report goes past the proxy, then the call home is still the last line
f=$H/www/freebsd/hosts/52-54-00-4e-42-09.installerconfig
sh -n $f && pass "installerconfig, update yes: sh -n" || fail "installerconfig, update yes: syntax"
expect "installerconfig, update yes: freebsd-update, then pkg upgrade" \
    "if [ 'yes' = yes ]; then
	if { env PAGER=cat freebsd-update --not-running-from-cron fetch install &&
	    env ASSUME_ALWAYS_YES=yes pkg upgrade -y; } \\" "$(cat $f)"
[ "$(grep -n '^unset HTTP_PROXY' $f | cut -d: -f1)" -lt "$(grep -n '?nb-freebsd-bios' $f | head -1 | cut -d: -f1)" ] &&
    pass "installerconfig: the report goes past the proxy" || fail "installerconfig: the report before the unset"
[ "$(tail -1 $f)" = 'fetch -q -T 10 -o /dev/null "http://10.0.2.2/done?nb-freebsd-bios" || true' ] &&
    pass "installerconfig, update yes: the call home is still the last line" || fail "installerconfig: last line $(tail -1 $f)"
out=$($N -r $ROOT $REH -i $T/inv-upd check $H 2>&1)
expect "check passes with every BIOS host set to update" "passes every check" "$out"
# Again without update: OpenBSD's update file goes with the other files
for h in openbsd ubuntu oel9 alpine freebsd; do
	$N -r $ROOT $REH arm -y -t $H nb-$h-bios > /dev/null 2>&1 || fail "arm nb-$h-bios again"
done
[ ! -e $H/www/hosts/nb-openbsd-bios.update ] && pass "OpenBSD: installed again without update, its update file goes" ||
    fail "OpenBSD: the update file stays"
expect "user-data: installed again without update, security" "  updates: security" \
    "$(cat $H/www/ubuntu/hosts/52-54-00-4e-42-03/user-data)"
out=$($N -r $ROOT $REH check $H 2>&1)
expect "check passes after that" "passes every check" "$out"

print "== reap"
# Until the first rehearsal (2026-11-30), reap took the answer files away
# with the host script, before the installer could fetch them.
L=$T/access.log
get() {	# get PATH STATUS: an httpd log line
	print "netboot 10.0.2.15 - - [30/Nov/2026:15:00:00 +0300] \"GET /$1 HTTP/1.1\" $2 120 \"\" \"iPXE/2.0.0\""
}
reap() { $N -r $ROOT $REH reap -t $H -l $L 2>&1; }
post() {	# post PATH STATUS: a POST's log line, as Proxmox VE's installer makes
	print "netboot 10.0.2.15 - - [30/Nov/2026:15:00:00 +0300] \"POST /$1 HTTP/1.1\" $2 1200 \"\" \"ureq/2.12.1\""
}
U=www/ubuntu/hosts/52-54-00-4e-42-03
{ get hosts/52-54-00-4e-42-01.ipxe 404; get hosts/52-54-00-4e-42-03.ipxe 200; } > $L
out=$(reap)
expect "reap: a sent host script starts the install" "nb-ubuntu-bios: its install started" "$out"
case $out in *nb-openbsd-bios*) fail "reap acted on a 404" ;; *) pass "a 404 does nothing" ;; esac
[ ! -e $H/www/hosts/52-54-00-4e-42-03.ipxe ] && pass "the host script goes at once" || fail "script left"
[ -f $H/$U/user-data ] && [ -f $H/$U/meta-data ] &&
    pass "the answer files stay for the installer" || fail "answer files gone too early"
expect "status shows the started install" "started" "$($N -r $ROOT $REH status -t $H 2>&1)"
out=$(reap)
[ -z "$out" ] && pass "reap reads only new lines" || fail "second reap: $out"
get ${U#www/}/user-data 200 >> $L
out=$(reap)
[ ! -e $H/$U/user-data ] && [ -f $H/$U/meta-data ] && [ -f $H/.armed/nb-ubuntu-bios ] &&
    pass "each answer file goes once it is sent" || fail "after user-data: $out"
get ${U#www/}/meta-data 200 >> $L
out=$(reap)
[ -f $H/.armed/nb-ubuntu-bios ] && [ -f $H/www/hosts/52-54-00-4e-42-03.erase.sh ] &&
    pass "the host stays armed until its erase.sh is sent" || fail "disarmed before erase.sh: $out"
get hosts/52-54-00-4e-42-03.erase.sh 200 >> $L
out=$(reap)
expect "the host is disarmed once its answer files are sent" \
    "nb-ubuntu-bios no longer waits to install: its installer fetched its answer files" "$out"
[ ! -e $H/$U ] && pass "the host's answer folder goes too" || fail "folder left"
# Arm the same host again: its old user-data and meta-data lines are still
# in the log, and a tree without .reap reads the log from its start. Until
# the second rehearsal (2026-11-30) they counted, and the new answer files
# went before the installer could fetch them.
$N -r $ROOT $REH arm -y -t $H -l $L nb-ubuntu-bios >/dev/null
mv $H/.reap $H/.reap.saved
get hosts/52-54-00-4e-42-03.ipxe 200 >> $L
out=$(reap)
expect "re-armed host: its install starts" "nb-ubuntu-bios: its install started" "$out"
[ -f $H/$U/user-data ] && [ -f $H/$U/meta-data ] &&
    pass "re-armed host: old log lines do not take its answer files" ||
    fail "re-armed host lost its answer files: $out"
$N -r $ROOT $REH disarm -t $H nb-ubuntu-bios >/dev/null
rm -f $H/.reap.saved
# OpenBSD: no iPXE script; the response file's fetch is the sign. Its
# installer adds a query, which reap missed until the OpenBSD rehearsal.
get "obsd-bios/52:54:00:4e:42:01-install.conf?path=8.0/amd64" 200 >> $L
out=$(reap)
expect "OpenBSD: the response file's fetch, with a query, disarms" \
    "nb-openbsd-bios no longer waits to install: its installer fetched its answer files" "$out"
[ ! -e $H/tftp/10.0.2.101 ] &&
    pass "OpenBSD: its own boot.conf goes, so it boots its disk again" ||
    fail "OpenBSD boot.conf left: $(ls -R $H/tftp/10.0.2.101)"
get "obsd-uefi/52%3A54%3A00%3A4e%3A42%3A02-install.conf?path=8.0/amd64" 200 >> $L
out=$(reap)
expect "OpenBSD: colons as %3A count too" \
    "nb-openbsd-uefi no longer waits to install: its installer fetched its answer files" "$out"
# 3.5.0: with update, OpenBSD's update file is its last answer file:
# install.site fetches it at the end of the install
awk -v OFS='\t' '$1 == "nb-openbsd-uefi" { $4 = "full"; $5 = "yes" } { print }' $R/rehearse/inventory > $T/inv-upd2
$N -r $ROOT $REH -i $T/inv-upd2 arm -y -t $H -l $L nb-openbsd-uefi >/dev/null
get "obsd-uefi/52:54:00:4e:42:02-install.conf?path=8.0/amd64" 200 >> $L
out=$(reap)
[ -f $H/.armed/nb-openbsd-uefi ] && [ -f $H/www/hosts/nb-openbsd-uefi.update ] &&
    pass "OpenBSD, update yes: it waits for install.site's fetch of its update file" ||
    fail "OpenBSD, update yes: disarmed before its update file was fetched: $out"
get "hosts/nb-openbsd-uefi.update" 200 >> $L
out=$(reap)
expect "OpenBSD, update yes: then it is installing" \
    "nb-openbsd-uefi no longer waits to install: its installer fetched its answer files" "$out"
[ ! -e $H/www/hosts/nb-openbsd-uefi.update ] && pass "OpenBSD: the update file goes once fetched" ||
    fail "OpenBSD: the update file stays"
mv $L $L.0; get hosts/52-54-00-4e-42-05.ipxe 200 > $L
out=$(reap)
expect "reap reads a rotated log from its start" "nb-oel9-bios: its install started" "$out"
out=$(NB_ANSWER_TTL=0 $N -r $ROOT $REH reap -t $H -l $L 2>&1)
expect "answer files that are never fetched expire" \
    "nb-oel9-bios no longer waits to install: its answer files were not fetched within 0 seconds" "$out"
[ ! -e $H/www/oel9/hosts/52-54-00-4e-42-05.ks ] && pass "the expired kickstart is gone" || fail "ks left"
get hosts/52-54-00-4e-42-07.cancel 404 >> $L
out=$(reap)
expect "cancel at the warning disarms at once" "nb-alpine-bios no longer waits to install: cancelled at the warning" "$out"
[ ! -e $H/www/alpine/hosts/52-54-00-4e-42-07.apkovl.tar.gz ] && pass "cancel removes the apkovl" || fail "apkovl left"
# 3.3.0: FreeBSD: the host script, then the answer file and erase.sh
get hosts/52-54-00-4e-42-09.ipxe 200 >> $L
out=$(reap)
expect "FreeBSD: a sent host script starts the install" "nb-freebsd-bios: its install started" "$out"
get freebsd/hosts/52-54-00-4e-42-09.installerconfig 200 >> $L
out=$(reap)
[ -f $H/.armed/nb-freebsd-bios ] && [ -f $H/www/hosts/52-54-00-4e-42-09.erase.sh ] &&
    [ ! -e $H/www/freebsd/hosts/52-54-00-4e-42-09.installerconfig ] &&
    pass "FreeBSD: the answer file goes once sent; the host stays armed until erase.sh is sent" ||
    fail "FreeBSD after the answer file: $out"
get hosts/52-54-00-4e-42-09.erase.sh 200 >> $L
out=$(reap)
expect "FreeBSD: disarmed once its answer file and erase.sh are sent"     "nb-freebsd-bios no longer waits to install: its installer fetched its answer files" "$out"
# 3.6.0: Proxmox VE's answer file comes by POST, and the log does not
# show its MAC; the GET of its first-boot script, right after, counts
get hosts/52-54-00-4e-42-0b.ipxe 200 >> $L
out=$(reap)
expect "Proxmox VE: a sent host script starts the install" "nb-proxmox-bios: its install started" "$out"
post proxmox/answer 200 >> $L
out=$(reap)
[ -f $H/.armed/nb-proxmox-bios ] && [ -f $H/cgi/proxmox/hosts/52-54-00-4e-42-0b.toml ] &&
    pass "Proxmox VE: a POST alone takes no answer file" || fail "Proxmox VE after the POST: $out"
get proxmox/hosts/52-54-00-4e-42-0b.firstboot.sh 200 >> $L
out=$(reap)
expect "Proxmox VE: disarmed once its first-boot script is sent" \
    "nb-proxmox-bios no longer waits to install: its installer fetched its answer files" "$out"
[ ! -e $H/cgi/proxmox/hosts/52-54-00-4e-42-0b.toml ] &&
    [ ! -e $H/www/proxmox/hosts/52-54-00-4e-42-0b.firstboot.sh ] &&
    pass "Proxmox VE: both answer files go" || fail "Proxmox VE: answer files left: $(ls $H/cgi/proxmox/hosts $H/www/proxmox/hosts)"
# 3.8.0: OpenWrt: the host script, then its apkovl and erase.sh
get hosts/52-54-00-4e-42-0d.ipxe 200 >> $L
out=$(reap)
expect "OpenWrt: a sent host script starts the install" "nb-openwrt-bios: its install started" "$out"
get openwrt/hosts/52-54-00-4e-42-0d.apkovl.tar.gz 200 >> $L
out=$(reap)
[ -f $H/.armed/nb-openwrt-bios ] && [ ! -e $H/www/openwrt/hosts/52-54-00-4e-42-0d.apkovl.tar.gz ] &&
    pass "OpenWrt: the apkovl goes once sent; the host stays armed until erase.sh is sent" ||
    fail "OpenWrt after the apkovl: $out"
get hosts/52-54-00-4e-42-0d.erase.sh 200 >> $L
out=$(reap)
expect "OpenWrt: disarmed once its apkovl and erase.sh are sent" \
    "nb-openwrt-bios no longer waits to install: its installer fetched its answer files" "$out"
out=$($N -r $ROOT $REH status -t $H 2>&1)
[ "$(print -r -- "$out" | grep -c " waits since ")" = 6 ] && pass "6 hosts still wait to install" || fail "not 6 waiting: $out"
out=$($N -r $ROOT $REH reap -t $T/none -l $L 2>&1); st=$?
[ $st = 0 ] && [ -z "$out" ] && pass "reap without a tree is quiet" || fail "reap without a tree: $st $out"
out=$($N -r $ROOT $REH check $H 2>&1)
expect "the tree still passes after reaping" "passes every check" "$out"
# newsyslog renames access.log to access.log.0 between two reaps. Until
# Phase 7 (2026-12-01) reap then read only the new log, and missed what
# came after its last read: a host that never started stayed armed.
turnover() { mv $L $L.0; get boot.ipxe 200 > $L; }
reap >/dev/null
get hosts/52-54-00-4e-42-06.ipxe 200 >> $L
turnover
out=$(reap)
expect "reap: a start just before the turn-over counts" "nb-oel9-uefi: its install started" "$out"
get hosts/52-54-00-4e-42-06.erase.sh 200 >> $L
get oel9/hosts/52-54-00-4e-42-06.ks 200 >> $L
turnover
out=$(reap)
expect "reap: an answer file sent just before the turn-over counts" \
    "nb-oel9-uefi no longer waits to install: its installer fetched its answer files" "$out"
# A line from before the host was armed must not count, in LOG.0 too
U4=www/ubuntu/hosts/52-54-00-4e-42-04
reap >/dev/null
get ${U4#www/}/user-data 200 >> $L
$N -r $ROOT $REH arm -y -t $H -l $L nb-ubuntu-uefi >/dev/null
get hosts/52-54-00-4e-42-04.ipxe 200 >> $L
turnover
out=$(reap)
expect "reap: re-armed before the turn-over, its install starts" "nb-ubuntu-uefi: its install started" "$out"
[ -f $H/$U4/user-data ] &&
    pass "reap: in LOG.0 too, a line from before the arming does not count" ||
    fail "reap took user-data for a line from before the arming: $out"
out=$(reap)
[ -z "$out" ] && pass "reap: after a turn-over, the next reap reads only new lines" || fail "reap after turn-over: $out"

print "== the history and the call home (Phase 15.5, 2.13.0)"
# The stage tree's history is its own: the rehearsals stay out of this server's
HF=$H/.history
[ -f $HF ] && [ "$(stat -f %Lp $HF)" = 644 ] && pass "history: the stage tree's own, for everyone to read" ||
    fail "history: $(ls -l $HF 2>&1)"
[ ! -e $ROOT/history ] && pass "history: the stage tree's steps are not in the server's history" ||
    fail "history: the stage tree wrote $ROOT/history"
for l in "nb-ubuntu-bios install: Ubuntu $NB_UBUNTU_VERSION (BIOS), erases vda" \
    "nb-ubuntu-bios started: its install began" "nb-ubuntu-bios installing: it fetched its answer files" \
    "nb-ubuntu-bios cancelled: cancelled" "nb-openbsd-bios installing: it fetched its answer files" \
    "nb-oel9-bios stalled: its answer files were not fetched within 0 seconds" \
    "nb-alpine-bios cancelled: cancelled at the warning" "nb-oel9-uefi installing: it fetched its answer files"; do
	# The whole line after its time, as it is (no pattern: "(BIOS)")
	awk -v l="$l" '$1 ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/ &&
	    $2 ~ /^[0-9][0-9]:[0-9][0-9]:[0-9][0-9]$/ {
	    s = $0; sub(/^[^ ]* [^ ]* /, "", s); if (s == l) f = 1 } END { exit !f }' $HF &&
	    pass "history: $l" || fail "history has no \"$l\": $(cat $HF)"
done
grep -q 'armed again' $HF && fail "history: arming again is not a step of an install" ||
    pass "history: no line for arming again"
# The call home: GET /done?NAME, from the installer's last step. One from an
# older install, which the log still holds, does not count.
getnow() {	# getnow PATH STATUS: an httpd log line of now
	print "netboot 10.0.2.15 - - [$(date '+%d/%b/%Y:%H:%M:%S') +0300] \"GET /$1 HTTP/1.1\" $2 0 \"\" \"curl/8.0\""
}
get "done?nb-oel9-uefi" 200 >> $L
reap >/dev/null
grep -q ' nb-oel9-uefi installed:' $HF && fail "reap: a call home from before the answer files counted" ||
    pass "reap: a call home from before the answer files does not count"
getnow "done?nb-oel9-uefi" 404 >> $L
reap >/dev/null; reap >/dev/null
[ "$(grep -c ' nb-oel9-uefi installed: it called home$' $HF)" = 1 ] &&
    pass "reap: the call home ends the install, once (a 404 counts too)" || fail "reap: call home: $(cat $HF)"
# 3.3.0: installed again within 2 minutes of the last call home (the RAM
# rehearsal): the last install's call home is not this one's, although it
# came less than 120 s before "installing". The log and the history count
# seconds: each step here in a second of its own
sleep 1
$N -r $ROOT $REH install -y -t $H nb-oel9-uefi >/dev/null 2>&1
getnow hosts/52-54-00-4e-42-06.ipxe 200 >> $L
for f in oel9/hosts/52-54-00-4e-42-06.ks hosts/52-54-00-4e-42-06.erase.sh; do getnow $f 200 >> $L; done
reap >/dev/null; reap >/dev/null
[ "$(grep -c ' nb-oel9-uefi installed: it called home$' $HF)" = 1 ] &&
    pass "reap: the call home of the last install does not end the next one" ||
    fail "reap: the last install's call home counted again: $(grep nb-oel9-uefi $HF | tail -4)"
grep ' nb-oel9-uefi ' $HF | tail -1 | grep -q ' installing: ' && pass "reap: the new install is installing" ||
    fail "reap: nb-oel9-uefi: $(grep nb-oel9-uefi $HF | tail -3)"
sleep 1
getnow "done?nb-oel9-uefi" 200 >> $L
reap >/dev/null
[ "$(grep -c ' nb-oel9-uefi installed: it called home$' $HF)" = 2 ] &&
    pass "reap: then its own call home ends it" || fail "reap: the new call home: $(grep nb-oel9-uefi $HF | tail -3)"
# 3.5.0 (-U): the host's report before its call home goes into the line
# ins_oel9 REPORT: install nb-oel9-uefi again, to its call home, with the
# report /REPORT?nb-oel9-uefi before it (httpd has no such file: a 404)
ins_oel9() {
	sleep 1
	$N -r $ROOT $REH install -y -t $H nb-oel9-uefi >/dev/null 2>&1
	getnow hosts/52-54-00-4e-42-06.ipxe 200 >> $L
	for f in oel9/hosts/52-54-00-4e-42-06.ks hosts/52-54-00-4e-42-06.erase.sh; do getnow $f 200 >> $L; done
	reap >/dev/null; reap >/dev/null
	sleep 1
	[ -z "$1" ] || getnow "$1?nb-oel9-uefi" 404 >> $L
	getnow "done?nb-oel9-uefi" 404 >> $L
	reap >/dev/null
}
ins_oel9 update-failed
grep ' nb-oel9-uefi ' $HF | tail -1 | grep -q ' installed: it called home, but its update failed$' &&
    pass "reap: a failed update in the installed line" || fail "reap: update-failed: $(grep nb-oel9-uefi $HF | tail -2)"
out=$($N -r $ROOT $REH hosts -t $H 2>&1)
keep "$out"
print -r -- "$out" | grep -qE '^nb-oel9-uefi .* update failed [0-9]+ [A-Z][a-z][a-z] [0-9:]+$' &&
    pass "hosts: update failed, and when it was installed" || fail "hosts: nb-oel9-uefi: $out"
# The next install's line has no report of the last one's
ins_oel9 ""
grep ' nb-oel9-uefi ' $HF | tail -1 | grep -q ' installed: it called home$' &&
    pass "reap: an older install's report does not count" || fail "reap: the old report: $(grep nb-oel9-uefi $HF | tail -2)"
ins_oel9 updated
grep ' nb-oel9-uefi ' $HF | tail -1 | grep -q ' installed: it called home, updated$' &&
    pass "reap: updated in the installed line" || fail "reap: updated: $(grep nb-oel9-uefi $HF | tail -2)"
$N -r $ROOT $REH disarm -t $H nb-oel9-uefi >/dev/null 2>&1
grep -q 'nb-oel9-uefi ssh:' $HF && fail "reap: SSH for a host of the stage tree" ||
    pass "reap: no SSH for the stage tree's hosts"
out=$($N -r $ROOT $REH hosts -t $H 2>&1)
print -r -- "$out" | grep -qE '^nb-openbsd-bios .* installing since [0-9]+ [A-Z][a-z][a-z] [0-9:]+$' &&
    pass "hosts: installing since" || fail "hosts: nb-openbsd-bios not installing: $out"
# No call home within NB_CALL_HOURS: stalled
for f in user-data meta-data; do get ubuntu/hosts/52-54-00-4e-42-04/$f 200 >> $L; done
get hosts/52-54-00-4e-42-04.erase.sh 200 >> $L
reap >/dev/null
grep -q ' nb-ubuntu-uefi installing:' $HF && pass "reap: its answer files, then installing" ||
    fail "reap: nb-ubuntu-uefi is not installing: $(cat $HF)"
reap >/dev/null
grep -q ' nb-ubuntu-uefi stalled:' $HF && fail "reap: stalled at once" || pass "reap: not stalled within NB_CALL_HOURS"
# 3.8.0: OpenWrt's carrier wrote the image (/written?NAME), but OpenWrt
# did not call home
getnow "written?nb-openwrt-bios" 404 >> $L
NB_CALL_HOURS=0 $N -r $ROOT $REH reap -t $H -l $L >/dev/null 2>&1
grep -q ' nb-ubuntu-uefi stalled: no call home within 0 hours$' $HF && pass "reap: no call home within NB_CALL_HOURS: stalled" ||
    fail "reap: not stalled: $(cat $HF)"
grep -qE ' nb-openwrt-bios stalled: no call home within 0 hours, but its image was written at [0-9][0-9]:[0-9][0-9]$' $HF &&
    pass "reap: OpenWrt stalled, but its image was written" || fail "reap: OpenWrt stalled: $(grep nb-openwrt-bios $HF)"
out=$($N -r $ROOT $REH hosts -t $H 2>&1)
print -r -- "$out" | grep -qE '^nb-oel9-uefi .* installed [0-9]+ [A-Z][a-z][a-z] [0-9:]+ \([0-9]+ (s|min)\)$' &&
    pass "hosts: installed, with how long it took" || fail "hosts: nb-oel9-uefi not installed: $out"
print -r -- "$out" | grep -qE '^nb-ubuntu-uefi .* stalled [0-9]+ [A-Z][a-z][a-z] [0-9:]+$' &&
    pass "hosts: stalled" || fail "hosts: nb-ubuntu-uefi not stalled: $out"
# 3.7.1: an install that ends between two runs of reap (a test host's Alpine,
# 2026-12-13: "installed (0 s)"). The history has the times of the
# requests in httpd's log, not the time of the run that saw them
getat() {	# getat SECONDS PATH STATUS: an httpd log line of that time
	print "netboot 10.0.2.15 - - [$(date -r $1 '+%d/%b/%Y:%H:%M:%S') +0300] \"GET /$2 HTTP/1.1\" $3 0 \"\" \"curl/8.0\""
}
hline() { grep " nb-oel9-uefi $1: " $HF | tail -1 | cut -d' ' -f1-2; }
hsec() { date -r $1 '+%Y-%m-%d %H:%M:%S'; }
hist_epoch_t() { date -j -f '%Y-%m-%d %H:%M:%S' "$1" +%s 2>/dev/null; }
T0=$(( $(date +%s) - 600 ))
NB_NOW=$T0 $N -r $ROOT $REH install -y -t $H nb-oel9-uefi >/dev/null 2>&1
getat $((T0 + 100)) hosts/52-54-00-4e-42-06.ipxe 200 >> $L
getat $((T0 + 120)) oel9/hosts/52-54-00-4e-42-06.ks 200 >> $L
getat $((T0 + 130)) hosts/52-54-00-4e-42-06.erase.sh 200 >> $L
getat $((T0 + 340)) "done?nb-oel9-uefi" 200 >> $L
reap >/dev/null
[ "$(hline started)" = "$(hsec $((T0 + 100)))" ] && [ "$(hline installing)" = "$(hsec $((T0 + 130)))" ] &&
    [ "$(hline installed)" = "$(hsec $((T0 + 340)))" ] &&
    pass "history: the times of the requests, all seen in one run of reap" ||
    fail "history: not the requests' times: $(grep nb-oel9-uefi $HF | tail -4)"
out=$($N -r $ROOT $REH hosts -t $H 2>&1)
print -r -- "$out" | grep -qE '^nb-oel9-uefi .* installed [0-9]+ [A-Z][a-z][a-z] [0-9:]+ \(4 min\)$' &&
    pass "hosts: how long it took, from the requests' times (4 min, not 0 s)" ||
    fail "hosts: nb-oel9-uefi: $out"
# A log line from before the host's last history line: the history keeps
# its order, and the install does not look stalled
sleep 1
$N -r $ROOT $REH install -y -t $H nb-oel9-uefi >/dev/null 2>&1
getat $((T0 + 10)) hosts/52-54-00-4e-42-06.ipxe 200 >> $L
reap >/dev/null
a=$(hist_epoch_t "$(grep ' nb-oel9-uefi install: ' $HF | tail -1 | cut -d' ' -f1-2)")
b=$(hist_epoch_t "$(hline started)")
[ -n "$a" ] && [ -n "$b" ] && [ "$b" -ge "$a" ] &&
    pass "history: a log time before the host's last line takes that line's time" ||
    fail "history: out of order: $(grep nb-oel9-uefi $HF | tail -3)"
$N -r $ROOT $REH disarm -t $H nb-oel9-uefi >/dev/null 2>&1

print "== serve-stage and fetch (-n only: they need root)"
out=$($N -r $ROOT -n serve-stage -t $P 2>&1)
expect "serve-stage -n: httpd on port 8080" "listen on 192.168.10.1 port 8080" "$out"
expect "serve-stage -n: chroot to the tree's www" "chroot \"$P/www\"" "$out"
# Without it httpd serves /htdocs in the chroot, and every file is a 404
# (found by probe on this server, 2026-11-30).
expect "serve-stage -n: the tree's www is the server root" "root \"/\"" "$out"
# 3.3.0: FreeBSD's image comes in 16 KB ranges: 10 ms each without nodelay
expect "serve-stage -n: httpd sends at once (tcp nodelay)" "tcp nodelay" "$out"
expect "serve-stage -n: tftpd on port 6969" "192.168.10.1:6969" "$out"
refuse "serve-stage refuses a missing tree" "no folder $T/nowhere" $N -r $ROOT serve-stage -t $T/nowhere
out=$($N -r $ROOT -n fetch 2>&1)
expect "fetch -n names the Oracle ISO" "$NB_OEL_URL" "$out"
refuse "fetch needs root" "fetch needs root" $N -r $ROOT fetch

print "== promote and migrate (4.0.0: gone)"
refuse "promote is not a command" 'no command "promote"' $N -r $ROOT $PROD promote $P
refuse "migrate is not a command" 'no command "migrate"' $N -r $ROOT $PROD migrate

print "== probe (a stand-in curl that serves the tree)"
# probe had no way to test the live servers: the staging ports were fixed
# (found by the first live run, 2026-11-30). -l uses ports 80 and 69.
mkdir -p $T/bin
cat > $T/bin/curl <<'EOF'
#!/bin/sh
for u; do :; done
echo "$u" >> "$CURL_LOG"
case $u in
http://*) d=www ;;
tftp://*) d=tftp ;;
esac
p=${u#*://}
p=${p#*/}
# 4.1.0: with http_proxy, only --noproxy reaches the server (the proxy
# cannot: 503)
case " $* " in *" --noproxy "*) ;; *) [ -z "${http_proxy:-}" ] || exit 22 ;; esac
cat "$CURL_TREE/$d/$p"
EOF
chmod 755 $T/bin/curl
export CURL_LOG=$T/curl.log CURL_TREE=$P
: > $CURL_LOG
out=$(PATH=$T/bin:$PATH $N -r $ROOT $PROD probe -t $P 2>&1); rc=$?
[ $rc = 0 ] && expect "probe -t passes on a good tree" "0 failed" "$out" || fail "probe -t exit $rc: $out"
grep -q '^http://192\.168\.10\.1:8080/' $CURL_LOG && grep -q '^tftp://192\.168\.10\.1:6969/' $CURL_LOG &&
    pass "probe uses the staging ports 8080 and 6969" || fail "probe URLs: $(head -3 $CURL_LOG)"
mkdir -p $ROOT && cp -RP $P $ROOT/serve
export CURL_TREE=$ROOT/serve
: > $CURL_LOG
out=$(PATH=$T/bin:$PATH $N -r $ROOT $PROD probe -l 2>&1); rc=$?
[ $rc = 0 ] && expect "probe -l passes on the live tree" "0 failed" "$out" || fail "probe -l exit $rc: $out"
[ -s $CURL_LOG ] && ! grep -vE '^(http|tftp)://192\.168\.10\.1/' $CURL_LOG &&
    pass "probe -l uses the live ports 80 and 69" || fail "probe -l URLs: $(head -3 $CURL_LOG)"
grep -q '^tftp://192\.168\.10\.1/undionly\.kpxe$' $CURL_LOG &&
    pass "probe -l fetches undionly.kpxe over TFTP" || fail "probe -l: no tftp undionly.kpxe"
# The server does not send boot.ipxe, which the tree has (a file the tree
# lacks is for check, not probe)
cp -RP $ROOT/serve $T/served && rm $T/served/www/boot.ipxe
export CURL_TREE=$T/served
out=$(PATH=$T/bin:$PATH $N -r $ROOT $PROD probe -l 2>&1); rc=$?
[ $rc = 1 ] && expect "probe -l fails when the server lacks a file" "FAIL  http://192.168.10.1/boot.ipxe" "$out" || fail "probe -l missing file: exit $rc: $out"
# 4.1.0: a server that netboot installed has the package proxy in
# doas.conf (http_proxy). probe of its own address went through it: 503.
export CURL_TREE=$ROOT/serve
out=$(http_proxy=http://192.0.2.1:3128 PATH=$T/bin:$PATH $N -r $ROOT $PROD probe -l 2>&1); rc=$?
[ $rc = 0 ] && expect "probe -l does not use http_proxy" "0 failed" "$out" || fail "probe -l with http_proxy: exit $rc: $out"
rm -r $ROOT/serve $T/served
# 2.12.0: without a command, the home screen (exit 0), not the usage
out=$($N -r $T/nothing 2>&1); st=$?
[ $st = 0 ] && expect "netboot without a command: the home screen" "Serves        nothing yet" "$out" ||
    fail "netboot without a command: exit $st: $out"
out=$($N -h 2>&1)
expect "the usage names the home screen" "  (no command) where things stand, and what to do next" "$out"
for c in init add install cancel watch wake hosts remove os update undo clean; do
	print -r -- "$out" | grep -qE "^  $c +[a-z]" && pass "usage names $c" ||
	    fail "usage does not name $c"
done
# 2.11.0: the usage has the everyday commands only; -h all, the others too
for c in fetch verify build check serve-stage probe reap refresh; do
	print -r -- "$out" | grep -qE "^  $c +[a-z]" && fail "the usage names $c, a maintenance command" ||
	    pass "the usage leaves out $c"
	$N -h all | grep -qE "^  $c +[a-z]" && pass "-h all names $c" || fail "-h all does not name $c"
done
# The old names still work, and their help is the new command's
$N -h all | grep -qE "^  (promote|migrate) +[a-z]" && fail "-h all names promote or migrate, which are gone" ||
    pass "-h all: no promote, no migrate"
for c in arm:install disarm:cancel forget:remove prune:clean show:hosts status:hosts; do
	[ "$($N ${c%:*} -h | sed -n 1p | awk '{ print $3 }')" = "${c#*:}" ] &&
	    pass "${c%:*} is ${c#*:}" || fail "${c%:*} -h is not ${c#*:}'s help"
done
[ -z "$($N -h all | awk 'length > 80')" ] && pass "-h all: no line over 80 columns" ||
    fail "-h all: lines over 80 columns: $($N -h all | awk 'length > 80')"

# Each loop variable of a function is its own (typeset): build's "for os"
# changed update's os, and update said "Alpine 9.4 -> 9.9" (2.6.0)
out=$(awk '/^[a-z_]+\(\) \{/ { fn = $1; loc = " " }
    /^\ttypeset / { $1 = ""; loc = loc $0 " " }
    /^\t+for [A-Za-z_]+( in|;|$)/ { v = $2; sub(/;$/, "", v)
	if (fn != "" && loc !~ (" " v "( |=)")) print NR ": " fn " " v }' $N)
[ -z "$out" ] && pass "each loop variable is local to its function" ||
    fail "loop variables that are not local: $out"

print "== help, version and the manual (2.5.0, as dhcptool)"
out=$($N -h); st=$?
[ $st = 0 ] && expect "netboot -h exits 0, and shows the help" 'Run "netboot COMMAND -h"' "$out" ||
    fail "netboot -h: exit $st: $out"
expect "netboot -h: -f, the dhcpd.conf" "-f file     the dhcpd.conf" "$out"
expect "netboot -h: -v, the detail" "-v          show the detail of each step" "$out"
# Every command: the everyday ones and the maintenance ones
cmdlist=$($N -h all | awk '/^  [a-z]/ { print $1 }')
for c in $cmdlist; do
	h=$($N $c -h); st=$?
	[ $st = 0 ] && [ "$(print -r -- "$h" | sed -n 1p | awk '{ print $1, $2, $3 }')" = "usage: netboot $c" ] &&
	    pass "netboot $c -h" || fail "netboot $c -h: exit $st: $h"
	print -r -- "$h" | grep -q '^  -h          show this help$' || fail "netboot $c -h has no -h line"
done
refuse "an unknown command" 'no command "nosuch"' $N nosuch
refuse "a wrong option of a command shows that command's usage" "usage: netboot remove" $N forget -q x
# 4.0.0: netboot -V is the first release that CHANGELOG.md names
cv=$(sed -n 's/^## \([0-9][0-9.]*\) .*/\1/p' $R/CHANGELOG.md | sed -n 1p)
[ "$($N -V)" = "netboot $cv" ] && pass "netboot -V is the release in CHANGELOG.md: netboot $cv" ||
    fail "netboot -V is \"$($N -V)\", CHANGELOG.md has $cv"
M=$R/netboot.8
mandoc -Tlint -Wwarning $M > $T/lint 2>&1 && pass "mandoc -Tlint netboot.8" ||
    fail "mandoc -Tlint netboot.8: $(cat $T/lint)"
ss=$(sed -n 's/^\.Ss //p' $M | sort)
[ "$ss" = "$(print -r -- "$cmdlist" | sort)" ] && pass "the manual has a section for each command, and no other" ||
    fail "the manual's sections ($(print $ss)) are not the commands ($(print $cmdlist))"
# Each option of a command's help is in its section of the manual
for c in $cmdlist; do
	for o in $($N $c -h | sed -n 's/^  \(-[a-zA-Z]\) .*/\1/p' | grep -v -- -h); do
		sed -n "/^\.Ss $c\$/,/^\.S[sh] /p" $M | grep -qE "^\.Op Fl ([a-zA-Z]*${o#-}|${o#-}( |$))|^\.It Fl ${o#-}( |$)" ||
		    fail "the manual's $c has no option $o"
	done
done
pass "each option of each command's help is in the manual"
out=$($N -r $ROOT -f $T/dhcpd.conf -n forget -r pilot 2>&1)
expect "-f is the dhcpd.conf, as -c" "remove it from $T/dhcpd.conf" "$out"

print "== verify (throwaway keys; downloads from a stand-in curl)"
# A copy of the share folder whose vendor keys are a throwaway OpenPGP key,
# and a signify key for OpenBSD; the vendors' files are made and signed
# here. The stand-in curl serves $VSRC/NAME for any URL that ends in NAME.
VS=$T/vshare VR=$T/vroot K=$T/vkeys VSRC=$T/vsrc
mkdir -p $VS $K $T/vbin $T/vsite
cp -R $R/share/. $VS/
cp -R $T/nbsite/. $T/vsite/
sqk() {	# sqk NAME: a key NAME.key and its certificate NAME.cert in $K
	sq --home=none key generate --own-key --without-password \
	    --userid "<$1@example.org>" --output $K/$1.key --rev-cert $K/$1.rev >/dev/null 2>&1 &&
	sq --home=none key delete --cert-file=$K/$1.key --output=$K/$1.cert >/dev/null 2>&1
}
sqk vendor && sqk other && pass "verify: throwaway keys made with sq" || fail "sq key generate failed"
VF=$(sq --home=none inspect $K/vendor.cert | sed -n 's/^ *Fingerprint: //p')
for os in ubuntu oel9 alpine freebsd proxmox openwrt; do cp $K/vendor.cert $VS/keys/vendor/$os.asc; done
signify -G -n -p $K/openbsd-80-base.pub -s $K/openbsd-80-base.sec
UBS=$(print ubuntu | sha256) OES=$(print oracle | sha256) FBS=$(print freebsd | sha256)
PVS=$(print proxmox | sha256)
# 3.8.0: OpenWrt's two images, small gzip files with the vendor's names
OWB=openwrt-25.12.6-x86-64-generic-squashfs-combined.img.gz
OWU=openwrt-25.12.6-x86-64-generic-squashfs-combined-efi.img.gz
OWP=openwrt/releases/25.12.6/targets/x86/64
mkdir -p $T/vgood/$OWP
print "bios image" | gzip -c > $T/vgood/$OWB
print "uefi image" | gzip -c > $T/vgood/$OWU
mkdir -p $VR/dl/iso $VR/dl/openbsd/8.0/amd64
print "netboot image" > $VR/dl/iso/alpine-nb-test.tar.gz
print "extended image" > $VR/dl/iso/alpine-ext-test.iso
cat >> $VS/versions.conf <<EOF
NB_OPENBSD_ARCH=amd64
NB_UBUNTU_SIGNER=$VF
NB_OEL_SIGNER=$VF
NB_ALPINE_SIGNER=$VF
NB_FREEBSD_SIGNER=$VF
NB_PROXMOX_SIGNER=$VF
NB_PROXMOX_MIRROR=https://vendor.test/proxmox/iso
NB_OPENWRT_SIGNER=$VF
NB_OPENWRT_RELEASES=https://vendor.test/openwrt/releases
EOF
# 3.0.0: each version is a record, OS-VERSION.conf: the test share's own
rm $VS/versions.d/*.conf
cat > $VS/versions.d/openbsd-8.0.conf <<EOF
NB_OPENBSD_VERSION=8.0
NB_OPENBSD_URL=https://vendor.test/openbsd/8.0/amd64
EOF
cat > $VS/versions.d/ubuntu-26.04.1.conf <<EOF
NB_UBUNTU_VERSION=26.04.1
NB_UBUNTU_ISO=ubuntu-test.iso
NB_UBUNTU_URL=https://vendor.test/ubuntu/ubuntu-test.iso
NB_UBUNTU_SHA256=$UBS
NB_UBUNTU_SUMS_URL=https://vendor.test/ubuntu/SHA256SUMS
NB_UBUNTU_SUMS_SIG_URL=https://vendor.test/ubuntu/SHA256SUMS.gpg
EOF
cat > $VS/versions.d/oel9-9.4.conf <<EOF
NB_OEL_VERSION=9.4
NB_OEL_ISO=oel-test.iso
NB_OEL_URL=https://vendor.test/oracle/oel-test.iso
NB_OEL_SHA256=$OES
NB_OEL_CHECKSUM_URL=https://vendor.test/oracle/oel-test.checksum
EOF
cat > $VS/versions.d/alpine-3.25.0.conf <<EOF
NB_ALPINE_VERSION=3.25.0
NB_ALPINE_NETBOOT=alpine-nb-test.tar.gz
NB_ALPINE_NETBOOT_URL=https://vendor.test/alpine/v3.25/releases/x86_64/alpine-nb-test.tar.gz
NB_ALPINE_NETBOOT_SHA256=$(sha256 -q $VR/dl/iso/alpine-nb-test.tar.gz)
NB_ALPINE_EXTENDED=alpine-ext-test.iso
NB_ALPINE_EXTENDED_URL=https://vendor.test/alpine/v3.25/releases/x86_64/alpine-ext-test.iso
NB_ALPINE_EXTENDED_SHA256=$(sha256 -q $VR/dl/iso/alpine-ext-test.iso)
EOF
cat > $VS/versions.d/freebsd-15.1.conf <<EOF
NB_FREEBSD_VERSION=15.1
NB_FREEBSD_ISO=freebsd-test.iso
NB_FREEBSD_URL=https://vendor.test/freebsd/freebsd-test.iso
NB_FREEBSD_SHA256=$FBS
NB_FREEBSD_ANNOUNCE_URL=https://vendor.test/freebsd/15.1R/announce.asc
NB_FREEBSD_DISTS_URL=https://vendor.test/freebsd/dists
EOF
cat > $VS/versions.d/proxmox-9.3.conf <<EOF
NB_PROXMOX_VERSION=9.3
NB_PROXMOX_ISO=proxmox-test.iso
NB_PROXMOX_URL=https://vendor.test/proxmox/iso/proxmox-test.iso
NB_PROXMOX_SHA256=$PVS
NB_PROXMOX_SUMS_URL=https://vendor.test/proxmox/iso/SHA256SUMS
EOF
cat > $VS/versions.d/openwrt-25.12.6.conf <<EOF
NB_OPENWRT_VERSION=25.12.6
NB_OPENWRT_BIOS=$OWB
NB_OPENWRT_BIOS_URL=https://vendor.test/$OWP/$OWB
NB_OPENWRT_BIOS_SHA256=$(sha256 -q $T/vgood/$OWB)
NB_OPENWRT_UEFI=$OWU
NB_OPENWRT_UEFI_URL=https://vendor.test/$OWP/$OWU
NB_OPENWRT_UEFI_SHA256=$(sha256 -q $T/vgood/$OWU)
NB_OPENWRT_SUMS_URL=https://vendor.test/$OWP/sha256sums
EOF
# The vendors' files, signed by KEY (sq does not write over a file)
sqsign() {	# sqsign KEY FILE SIG: a detached signature
	rm -f "$3"; sq --home=none sign --signer-file $K/$1.key --signature-file "$3" "$2" >/dev/null 2>&1
}
sqclear() {	# sqclear KEY FILE OUT: a clearsigned copy
	rm -f "$3"; sq --home=none sign --signer-file $K/$1.key --cleartext --output "$3" "$2" >/dev/null 2>&1
}
mkdir -p $T/vgood
printf '%s *ubuntu-test.iso\n%s *ubuntu-other.iso\n' $UBS "$(print other | sha256)" > $T/vgood/SHA256SUMS
sqsign vendor $T/vgood/SHA256SUMS $T/vgood/SHA256SUMS.gpg
printf '%s  oel-test.iso\n' $OES > $T/oel.plain
sqclear vendor $T/oel.plain $T/vgood/oel-test.checksum
sqsign vendor $VR/dl/iso/alpine-nb-test.tar.gz $T/vgood/alpine-nb-test.tar.gz.asc
sqsign vendor $VR/dl/iso/alpine-ext-test.iso $T/vgood/alpine-ext-test.iso.asc
# 3.3.0: FreeBSD's announcement is announce.asc for each release: the
# stand-in curl serves it by its path (freebsd/15.1R/announce.asc)
mkdir -p $T/vgood/freebsd/15.1R
print "SHA256 (freebsd-test.iso) = $FBS" > $T/fb.plain
sqclear vendor $T/fb.plain $T/vgood/freebsd/15.1R/announce.asc
print "base set fb" > $T/vgood/base.txz
# 3.6.0: Proxmox's SHA256SUMS, with its .asc; by its path, as Ubuntu's
# file has the same name
mkdir -p $T/vgood/proxmox/iso
printf '%s  proxmox-test.iso\n%s  proxmox-other.iso\n' $PVS "$(print other | sha256)" > $T/vgood/proxmox/iso/SHA256SUMS
sqsign vendor $T/vgood/proxmox/iso/SHA256SUMS $T/vgood/proxmox/iso/SHA256SUMS.asc
# 3.8.0: OpenWrt's sha256sums, "SHA256 *NAME", with its .asc, by its path
for f in $OWB $OWU; do print "$(sha256 -q $T/vgood/$f) *$f"; done > $T/vgood/$OWP/sha256sums
print "$(print other | sha256) *openwrt-25.12.6-x86-64-rootfs.tar.gz" >> $T/vgood/$OWP/sha256sums
sqsign vendor $T/vgood/$OWP/sha256sums $T/vgood/$OWP/sha256sums.asc
print "kernel fb" > $T/vgood/kernel.txz
O=$VR/dl/openbsd/8.0/amd64
print "kernel" > $O/bsd.rd
print "base set" > $O/base80.tgz
(cd $O && sha256 bsd.rd base80.tgz > SHA256 && print "SHA256 (install80.iso) = $(print iso | sha256)" >> SHA256 &&
    signify -S -e -s $K/openbsd-80-base.sec -m SHA256 -x SHA256.sig && rm SHA256)
# It serves $VSRC/NAME for a URL that ends in NAME, and $VSRC/DIR.index for
# one that ends in DIR/ (a listing); with -I, the size of that file. A file
# $VSRC/PATH, for https://vendor.test/PATH, comes first (3.3.0: FreeBSD's
# announcements have one name)
cat > $T/vbin/curl <<'EOF'
#!/bin/sh
head=0 out=""
while [ $# -gt 0 ]; do
	case $1 in
	-o) out=$2; shift 2 ;;
	--retry) shift 2 ;;
	-*I*) head=1; shift ;;
	-*) shift ;;
	*) url=$1; shift ;;
	esac
done
echo "$url" >> "$VCURL_LOG"
[ -z "${VCURL_SLEEP:-}" ] || sleep "$VCURL_SLEEP"
# 4.1.0: a full file system for the file VCURL_FULL: curl's exit 23
case $url in */"${VCURL_FULL:-//}") exit 23 ;; esac
name=${url##*/}
if [ -f "$VSRC/${url#*://*/}" ]; then
	name=${url#*://*/}
elif [ -z "$name" ]; then
	u=${url%/}
	name=${u##*/}.index
fi
[ -f "$VSRC/$name" ] || exit 22
if [ $head = 1 ]; then
	echo "HTTP/1.1 200 OK"
	echo "Content-Length: $(wc -c < "$VSRC/$name" | tr -d ' ')"
	exit 0
fi
cp "$VSRC/$name" "$out"
EOF
chmod 755 $T/vbin/curl
export VSRC VCURL_LOG=$T/vcurl.log
vfresh() { rm -rf $VSRC && cp -R $T/vgood $VSRC; }
VN() {	# VN ARGS: netboot ARGS on the test share and root
	env NB_SHARE=$VS NB_CONF=$T/vsite/netboot.conf NB_SIGNIFY_KEYS=$K \
	    NB_SQ=${VSQ:-sq} NB_DF=${VDF:-df} PATH=$T/vbin:$PATH $N -r $VR "$@" 2>&1
}
# Without sq. Only in $(...), so that VSQ is not kept
VNnosq() { VSQ=/nonexistent/sq; VN "$@"; }
ntmp() { ls -d /tmp/netboot-verify.* 2>/dev/null | wc -l | tr -d ' '; }
before=$(ntmp)
vfresh
out=$(VN verify); st=$?
[ $st = 0 ] && expect "verify: all good" "verify: 9 verified, 0 failed" "$out" ||
    fail "verify, all good: exit $st: $out"
expect "verify: Ubuntu by its signed SHA256SUMS" "verified:   ubuntu-test.iso (SHA256SUMS, signed by $VF)" "$out"
expect "verify: Oracle by its clearsigned file" "verified:   oel-test.iso (oel-test.checksum" "$out"
expect "verify: each Alpine image" "verified:   alpine-ext-test.iso (alpine-ext-test.iso.asc" "$out"
expect "verify: FreeBSD by its signed announcement" "verified:   freebsd-test.iso (announce.asc, signed by $VF)" "$out"
expect "verify: Proxmox VE by its signed SHA256SUMS" "verified:   proxmox-test.iso (SHA256SUMS, signed by $VF)" "$out"
expect "verify: each OpenWrt image by its signed sha256sums" "verified:   $OWU (sha256sums, signed by $VF)" "$out"
expect "verify: OpenBSD with signify, without the disk image" "verified:   2 OpenBSD files" "$out"
expect "verify: iPXE has no vendor signature" "pinned:     undionly.kpxe, snponly.efi" "$out"
[ "$(ntmp)" = "$before" ] && pass "verify: no temporary folder is left" ||
    fail "verify left a /tmp/netboot-verify folder"
out=$(VN verify ubuntu); st=$?
[ $st = 0 ] && expect "verify ubuntu: only Ubuntu" "verify: 1 verified, 0 failed" "$out" ||
    fail "verify ubuntu: exit $st: $out"
case $out in *iPXE*|*OpenBSD*) fail "verify ubuntu checked more: $out" ;; *) pass "verify ubuntu: no other OS" ;; esac
: > $VCURL_LOG
out=$(VN -n verify)
expect "verify -n: says what it would download" "download https://vendor.test/oracle/oel-test.checksum" "$out"
[ ! -s $VCURL_LOG ] && pass "verify -n downloads nothing" || fail "verify -n downloaded: $(cat $VCURL_LOG)"
refuse "verify: an OS it does not know" "nosuch is not one of" VN verify nosuch
# 2.10.1: stopped (Ctrl-C, kill), netboot still removes its temporary
# folder: ksh runs no EXIT trap on a signal that has no trap (init left
# /tmp/netboot-init.* on this server)
vfresh
before=$(ntmp)
env NB_SHARE=$VS NB_SIGNIFY_KEYS=$K NB_SQ=sq PATH=$T/vbin:$PATH VCURL_SLEEP=3 \
    $N -r $VR verify ubuntu > /dev/null 2>&1 &
pid=$!
sleep 1
[ "$(ntmp)" -gt "$before" ] && pass "verify: its temporary folder is there while it runs" ||
    fail "verify made no temporary folder"
kill -TERM $pid
wait $pid
[ "$(ntmp)" = "$before" ] && pass "verify: stopped, it still removes its temporary folder" ||
    fail "verify, stopped, left $(ls -d /tmp/netboot-verify.* 2>/dev/null | tr '\n' ' ')"

vcase() {	# vcase NAME TEXT: verify fails, and says TEXT
	typeset out st
	out=$(VN verify); st=$?
	[ $st = 1 ] && expect "verify: $1" "$2" "$out" || fail "verify, $1: exit $st: $out"
	vfresh
}
sed 's/ubuntu-other/ubuntu-OTHER/' $T/vgood/SHA256SUMS > $VSRC/SHA256SUMS
vcase "a changed SHA256SUMS fails" "FAILED:     ubuntu-test.iso: SHA256SUMS has no good signature"
sqsign other $VSRC/SHA256SUMS $VSRC/SHA256SUMS.gpg
vcase "SHA256SUMS signed by another key fails" "SHA256SUMS has no good signature by $VF"
print "$(print other | sha256) *ubuntu-test.iso" > $VSRC/SHA256SUMS
sqsign vendor $VSRC/SHA256SUMS $VSRC/SHA256SUMS.gpg
vcase "a pin that the signed file lacks fails" "its SHA256 in versions.conf is not in the signed SHA256SUMS"
rm $VSRC/SHA256SUMS.gpg
vcase "a download that fails" "cannot download https://vendor.test/ubuntu/SHA256SUMS.gpg"
# 39C3 (2025): sq passes a clearsigned file with lines outside the signed
# part. The pin is only there: it must not count.
print "$(print nothing | sha256)  oel-test.iso" > $T/oel.other
sqclear vendor $T/oel.other $T/oel.signed
{ print "$OES  oel-test.iso"; cat $T/oel.signed; print "$OES  oel-test.iso"; } > $VSRC/oel-test.checksum
sq --home=none verify --signer-file $K/vendor.cert --cleartext --output /dev/stdout $VSRC/oel-test.checksum >/dev/null 2>&1 &&
    pass "sq passes a clearsigned file with lines outside it" || fail "sq refused the clearsigned file with extra lines"
vcase "a pin outside the signed text does not count" \
    "its SHA256 in versions.conf is not in the signed text of oel-test.checksum"
sqclear other $T/oel.plain $VSRC/oel-test.checksum
vcase "Oracle's file signed by another key fails" "oel-test.checksum has no good signature by $VF"
# 2.9.3: Oracle renamed U9's file from .checksums to .checksum, and init
# failed on this server (2026-12-03). verify tries the other name; the signature
# and the pin still decide
mv $VSRC/oel-test.checksum $VSRC/oel-test.checksums
out=$(VN verify oel9); st=$?
[ $st = 0 ] && expect "verify: Oracle's file under the other name" "verified:   oel-test.iso (oel-test.checksums" "$out" ||
    fail "verify, Oracle's file renamed: exit $st: $out"
expect "verify: says that Oracle's file has another name" "(Oracle's file is now oel-test.checksums: versions.conf names oel-test.checksum)" "$out"
sqclear other $T/oel.plain $VSRC/oel-test.checksums
vcase "Oracle's file under the other name, signed by another key" "oel-test.checksums has no good signature by $VF"
rm $VSRC/oel-test.checksum
vcase "Oracle's file under neither name" "cannot download https://vendor.test/oracle/oel-test.checksum, nor oel-test.checksums"
sqclear other $T/fb.plain $VSRC/freebsd/15.1R/announce.asc
vcase "FreeBSD's announcement signed by another key" "announce.asc has no good signature by $VF"
print "SHA256 (freebsd-test.iso) = $(print other | sha256)" > $T/fb.other
sqclear vendor $T/fb.other $VSRC/freebsd/15.1R/announce.asc
vcase "a FreeBSD pin that the announcement lacks" \
    "freebsd-test.iso: its SHA256 in versions.conf is not in the signed text of announce.asc"
# Only the signed text counts, as with Oracle: the pin is only outside it
sqclear vendor $T/fb.other $T/fb.signed
{ print "SHA256 (freebsd-test.iso) = $FBS"; cat $T/fb.signed; } > $VSRC/freebsd/15.1R/announce.asc
vcase "a FreeBSD pin outside the signed text does not count" \
    "freebsd-test.iso: its SHA256 in versions.conf is not in the signed text of announce.asc"
sqsign other $VSRC/proxmox/iso/SHA256SUMS $VSRC/proxmox/iso/SHA256SUMS.asc
vcase "Proxmox's SHA256SUMS signed by another key" "proxmox-test.iso: SHA256SUMS has no good signature by $VF"
print "$(print other | sha256)  proxmox-test.iso" > $VSRC/proxmox/iso/SHA256SUMS
sqsign vendor $VSRC/proxmox/iso/SHA256SUMS $VSRC/proxmox/iso/SHA256SUMS.asc
vcase "a Proxmox VE pin that the signed file lacks" "proxmox-test.iso: its SHA256 in versions.conf is not in SHA256SUMS"
# 3.8.0: OpenWrt's sha256sums.asc (not its usign .sig)
sqsign other $VSRC/$OWP/sha256sums $VSRC/$OWP/sha256sums.asc
vcase "OpenWrt's sha256sums signed by another key" "OpenWrt images: sha256sums has no good signature by $VF"
print "$(print other | sha256) *$OWB" > $VSRC/$OWP/sha256sums
sqsign vendor $VSRC/$OWP/sha256sums $VSRC/$OWP/sha256sums.asc
vcase "an OpenWrt pin that the signed file lacks" "$OWB: its SHA256 in versions.conf is not in sha256sums"

print "== obtain: the signature first, one line (Phase 14, 2.10.0)"
# On the server (2026-12-03), init found the bad Oracle signature only after
# 22.8 GB of downloads, listed each OS twice, and kept Oracle's DVD beside
# its files. obtain needs root to mount the ISOs, so its functions run
# alone here, with a stand-in for the mount.
fns() {	# fns NAME...: the functions NAME of netboot (3.2.0: its OS files too)
	typeset f
	for f; do
		awk -v f="$f() {" 'index($0, f) == 1 { on = 1
			if ($0 ~ /}[ \t]*$/ && $0 !~ /\{[ \t]*$/) { print; exit } }
		    on { print } on && /^}/ { exit }' $N $R/share/os/*.sh
	done
}
OBF=$(fns obtain os_have has get fetched mark vkey vget sqv pinned vok vbad heading os_prefix \
    os_title gb rate on_stop progress_on dur draw_loop stage remote_size render fetch_tmp_gone)
case $OBF in *"os_have() {"*"on_stop() {"*) pass "found obtain and its functions in netboot" ;;
*) fail "obtain or a function it uses is not in netboot" ;; esac
case $OBF in *"fetch_tmp_gone() {"*) pass "found fetch_tmp_gone in netboot" ;; *) fail "no fetch_tmp_gone in netboot" ;; esac
# 3.8.1: os add openwrt said "0.0 GB to download, 0.0 GB on disk" for its
# 25 MB. Under 0.1 GB: MB, rounded up, so a size that is not 0 is not 0
for c in 0:"0 MB" 1:"1 MB" 1000000:"1 MB" 24801856:"25 MB" 99999999:"100 MB" \
    100000000:"0.1 GB" 4080486400:"4.1 GB"; do
	got=$(eval "$(fns gb)"; gb "${c%%:*}")
	[ "$got" = "${c#*:}" ] && pass "gb ${c%%:*}: ${c#*:}" || fail "gb ${c%%:*}: \"$got\", not ${c#*:}"
done
# 3.2.0: each OS is a file, share/os/OS.sh, with each function that
# HOOKS names; netboot calls no other OS_ function
HK=$(sed -n '/^HOOKS="/,/"$/p' $N | tr -d '"\\' | sed 's/^HOOKS=//')
OSL=$(sed -n 's/^OSES="\([^"]*\)".*/\1/p' $N)
miss=""
for o in $OSL; do
	[ -f $R/share/os/$o.sh ] || { miss="$miss os/$o.sh"; continue; }
	for h in $HK; do
		grep -q "^${o}_$h() {" $R/share/os/$o.sh || miss="$miss ${o}_$h"
	done
done
[ -n "$HK" ] && [ -n "$OSL" ] && [ -z "$miss" ] && pass "each OS file has each function of HOOKS" ||
    fail "the OS files lack:${miss:- (no HOOKS or OSES in netboot)}"
miss=""
for h in $(cat $N $R/share/os/*.sh | grep -oE '\$\{(os|o|1|v)\}_[a-z_]+' | sed 's/.*}_//' | sort -u); do
	case " $(print $HK) " in *" $h "*) ;; *) miss="$miss $h" ;; esac
done
[ -z "$miss" ] && pass "netboot calls only the OS functions of HOOKS" || fail "not in HOOKS:$miss"
OB=$T/obtain
obrun() {	# obrun OS: obtain OS into $OB/dl, the ISO mount a stand-in
	( set -a; . $VS/versions.conf; for f in $VS/versions.d/*.conf; do . $f; done; set +a
	  ROOT=$OB DL=$OB/dl SHARE=$VS SQ=sq SIGNIFY_KEYS=$K VT=$OB/vt NO_HEADING=0 VERBOSE=${OBV:-0}
	  NB_UBUNTU_URL=https://vendor.test/ubuntu/ubuntu-test.iso
	  NB_OEL_URL=https://vendor.test/oracle/oel-test.iso
	  say() { print -r -- "$*"; }
	  die() { print -u2 -r -- "netboot: $*"; exit 1; }
	  eval "$OBF"
	  OSES=$OSL
	  for f in $VS/os/*.sh; do . $f; done
	  iso_copy() {
		case $1 in
		*/freebsd-test.iso) cp -R $T/fbtree/. "$2/" ;;
		*/proxmox-test.iso) cp -R $T/pvetree/. "$2/" ;;
		*) mkdir -p "$2" && print "from $1" > "$2/copied" ;;
		esac
	  }
	  iso_release() { :; }
	  PATH=$T/vbin:$PATH
	  mkdir -p $OB/dl/iso $OB/vt
	  obtain "$@" ) 2>&1
}
obfresh() { rm -rf $OB; vfresh; print ubuntu > $VSRC/ubuntu-test.iso; print oracle > $VSRC/oel-test.iso
	print freebsd > $VSRC/freebsd-test.iso; print proxmox > $VSRC/proxmox-test.iso
	cp $O/SHA256.sig $O/bsd.rd $O/base80.tgz $VSRC/; print index > $VSRC/index.txt; : > $VCURL_LOG; }
# A bad signature stops it before the image is downloaded
obfresh
sqsign other $VSRC/SHA256SUMS $VSRC/SHA256SUMS.gpg
out=$(obrun ubuntu); st=$?
[ $st = 1 ] && expect "obtain: a bad Ubuntu signature fails" "FAILED" "$out" || fail "obtain, bad Ubuntu signature: exit $st: $out"
expect "obtain: says why" "SHA256SUMS has no good signature by $VF" "$out"
grep -q ubuntu-test.iso $VCURL_LOG && fail "obtain downloaded the Ubuntu ISO before its signature: $(cat $VCURL_LOG)" ||
    pass "obtain: no Ubuntu ISO download before a good signature"
obfresh
sqclear other $T/oel.plain $VSRC/oel-test.checksum
out=$(obrun oel9); st=$?
[ $st = 1 ] && expect "obtain: a bad Oracle signature fails" "oel-test.checksum has no good signature" "$out" ||
    fail "obtain, bad Oracle signature: exit $st: $out"
grep -q oel-test.iso $VCURL_LOG && fail "obtain downloaded Oracle's DVD before its signature: $(cat $VCURL_LOG)" ||
    pass "obtain: no Oracle DVD download before a good signature"
# Good: one line each, which says what it does while it does it (2.10.1:
# the user asked what "ISO, signed by Ubuntu  3.0 GB" meant)
obfresh
out=$(obrun ubuntu); st=$?
[ $st = 0 ] && print -r -- "$out" | grep -qE "^  Ubuntu [0-9.]+: downloading and checking, please wait\.\.\. done\.\$" &&
    pass "obtain: Ubuntu on one line" || fail "obtain ubuntu: exit $st: $out"
[ "$(print -r -- "$out" | wc -l | tr -d ' ')" = 1 ] && pass "obtain: only that line" || fail "obtain ubuntu: more than one line: $out"
[ -f $OB/dl/iso/ubuntu-test.iso ] && pass "obtain: Ubuntu's ISO stays (the installer loads it)" || fail "obtain: no Ubuntu ISO"
out=$(obrun oel9); st=$?
[ $st = 0 ] && expect "obtain: Oracle on one line" "Oracle Linux 9.4: downloading and checking, please wait... done." "$out" ||
    fail "obtain oel9: exit $st: $out"
[ ! -e $OB/dl/iso/oel-test.iso ] && [ -f $OB/dl/oel9/9.4/copied ] && [ -f $OB/dl/oel9/9.4/.fetched ] &&
    pass "obtain: Oracle's DVD goes once its files are copied out" || fail "obtain: $(ls -R $OB/dl)"
out=$(obrun oel9); st=$?
[ $st = 0 ] && expect "obtain: a second time, downloaded before" \
    "Oracle Linux 9.4: downloaded before; checking, please wait... done." "$out" || fail "obtain oel9 again: exit $st: $out"
# A DVD left from before 2.10.0 goes too
print oracle > $OB/dl/iso/oel-test.iso
out=$(obrun oel9)
[ ! -e $OB/dl/iso/oel-test.iso ] && pass "obtain: a DVD from before goes" || fail "obtain kept an old DVD: $out"
out=$(obrun openbsd); st=$?
[ $st = 0 ] && expect "obtain: OpenBSD on one line" "OpenBSD 8.0: downloading and checking, please wait... done." "$out" ||
    fail "obtain openbsd: exit $st: $out"
# 3.3.0: FreeBSD. The bootonly ISO's tree (a stand-in: the label in
# etc/fstab, the MANIFEST, the loader's files) becomes netboot's install
# image, made with makefs here too
FT=$T/fbtree
mkdir -p $FT/etc $FT/usr/freebsd-dist $FT/boot
print "/dev/iso9660/15_1_TEST / cd9660 ro 0 0" > $FT/etc/fstab
printf 'base.txz\t%s\t10\tbase\t"Base system"\ton\nkernel.txz\t%s\t2\tkernel\t"Kernel"\ton\n' \
    $(sha256 -q $T/vgood/base.txz) $(sha256 -q $T/vgood/kernel.txz) > $FT/usr/freebsd-dist/MANIFEST
dd if=/dev/zero of=$FT/boot/cdboot bs=2048 count=1 2>/dev/null
print "the UEFI loader" > $FT/boot/loader.efi
print 'autoboot_delay="2"' > $FT/boot/loader.conf
obfresh
sqclear other $T/fb.plain $VSRC/freebsd/15.1R/announce.asc
out=$(obrun freebsd); st=$?
[ $st = 1 ] && expect "obtain: a bad FreeBSD signature fails" "announce.asc has no good signature by $VF" "$out" ||
    fail "obtain, bad FreeBSD signature: exit $st: $out"
grep -q freebsd-test.iso $VCURL_LOG && fail "obtain downloaded FreeBSD's ISO before its signature: $(cat $VCURL_LOG)" ||
    pass "obtain: no FreeBSD ISO download before a good signature"
obfresh
out=$(obrun freebsd); st=$?
[ $st = 0 ] && expect "obtain: FreeBSD on one line" "FreeBSD 15.1: downloading and checking, please wait... done." "$out" ||
    fail "obtain freebsd: exit $st: $out"
FD=$OB/dl/freebsd/15.1
[ -f $FD/install.iso ] && [ -f $FD/.fetched ] && cmp -s $FD/dists/base.txz $T/vgood/base.txz &&
    cmp -s $FD/dists/kernel.txz $T/vgood/kernel.txz && cmp -s $FD/dists/MANIFEST $FT/usr/freebsd-dist/MANIFEST &&
    pass "obtain: FreeBSD's image, its MANIFEST and the dist sets" || fail "obtain freebsd: $(ls -lR $OB/dl)"
[ ! -e $OB/dl/iso/freebsd-test.iso ] && pass "obtain: FreeBSD's ISO goes once the image is made" ||
    fail "obtain kept FreeBSD's ISO"
# The image: bootable (El Torito), labelled, with the loader's lines and
# the inner image's installerconfig (cd9660 stores files as they are)
FI=$FD/install.iso
grep -aq "EL TORITO SPECIFICATION" $FI && pass "the FreeBSD image boots from a CD (El Torito)" ||
    fail "the FreeBSD image has no El Torito record"
grep -aq "NETBOOT_15_1_TEST" $FI && pass "the FreeBSD image has its label" || fail "the FreeBSD image has no label NETBOOT_15_1_TEST"
grep -aq 'vfs.root.mountfrom="cd9660:/dev/iso9660/15_1_TEST"' $FI && grep -aq 'mfsroot_name="/install.img"' $FI &&
    pass "the FreeBSD image: the loader loads the inner image as the root" ||
    fail "the FreeBSD image has not the loader's lines"
grep -aq "exec bsdinstall script /tmp/netboot.installerconfig" $FI &&
    pass "the FreeBSD image: the inner image has netboot's installerconfig" ||
    fail "the FreeBSD image has no installerconfig"
[ -z "$(ls -d $OB/dl/tmp.* 2>/dev/null)" ] && pass "obtain freebsd: no temporary folder is left" ||
    fail "obtain freebsd left $(ls -d $OB/dl/tmp.*)"
out=$(obrun freebsd); st=$?
[ $st = 0 ] && expect "obtain: FreeBSD a second time, downloaded before" \
    "FreeBSD 15.1: downloaded before; checking, please wait... done." "$out" || fail "obtain freebsd again: exit $st: $out"
# A dist set that is not the one in the MANIFEST stops it
obfresh
print "changed" >> $VSRC/base.txz
out=$(obrun freebsd); st=$?
[ $st = 1 ] && expect "obtain: a FreeBSD dist set that is not in the MANIFEST fails" "base.txz: wrong SHA256" "$out" ||
    fail "obtain freebsd, changed base.txz: exit $st: $out"
# 3.5.0: a fetch that stops in its working folder removes it (Ctrl-C in
# os add freebsd left 584 MB in dl on this server)
[ -z "$(ls -d $OB/dl/tmp.* 2>/dev/null)" ] && pass "obtain freebsd: a failed fetch leaves no working folder" ||
    fail "obtain freebsd failed, and left $(ls -d $OB/dl/tmp.*)"
[ ! -e $OB/dl/freebsd/15.1/.fetched ] && pass "obtain: FreeBSD is not marked as fetched after a failure" ||
    fail "obtain marked FreeBSD as fetched after a failure"
# 3.6.0: Proxmox VE. The ISO's kernel and initrd as they are, and the
# rest of it, the tree that each folder's ISO is made of
PT=$T/pvetree
mkdir -p $PT/boot
print "the kernel" > $PT/boot/linux26
print "the initrd" > $PT/boot/initrd.img
print "the CD's info" > $PT/.cd-info
print "the installer" > $PT/pve-installer.squashfs
obfresh
sqsign other $VSRC/proxmox/iso/SHA256SUMS $VSRC/proxmox/iso/SHA256SUMS.asc
out=$(obrun proxmox); st=$?
[ $st = 1 ] && expect "obtain: a bad Proxmox VE signature fails" "SHA256SUMS has no good signature by $VF" "$out" ||
    fail "obtain, bad Proxmox VE signature: exit $st: $out"
grep -q proxmox-test.iso $VCURL_LOG && fail "obtain downloaded Proxmox's ISO before its signature: $(cat $VCURL_LOG)" ||
    pass "obtain: no Proxmox VE ISO download before a good signature"
obfresh
out=$(obrun proxmox); st=$?
[ $st = 0 ] && expect "obtain: Proxmox VE on one line" "Proxmox VE 9.3: downloading and checking, please wait... done." "$out" ||
    fail "obtain proxmox: exit $st: $out"
PD=$OB/dl/proxmox/9.3
[ "$(cat $PD/boot/vmlinuz 2>&1)" = "the kernel" ] && [ "$(cat $PD/boot/initrd.img 2>&1)" = "the initrd" ] &&
    pass "obtain: Proxmox VE's kernel (linux26) and initrd" || fail "obtain proxmox: $(ls -laR $PD)"
[ -f $PD/tree/pve-installer.squashfs ] && [ -f $PD/tree/.cd-info ] && [ ! -e $PD/tree/boot ] &&
    pass "obtain: Proxmox VE's tree, without boot/" || fail "obtain proxmox, the tree: $(ls -laR $PD/tree)"
[ -f $PD/.fetched ] && [ ! -e $OB/dl/iso/proxmox-test.iso ] &&
    pass "obtain: Proxmox VE marked, and its ISO goes" || fail "obtain proxmox: $(ls -la $PD $OB/dl/iso)"
out=$(obrun proxmox); st=$?
[ $st = 0 ] && expect "obtain: Proxmox VE a second time, downloaded before" \
    "Proxmox VE 9.3: downloaded before; checking, please wait... done." "$out" || fail "obtain proxmox again: exit $st: $out"
# An ISO that is not Proxmox's installer: no folder, no working folder
obfresh
rm $PT/pve-installer.squashfs
out=$(obrun proxmox); st=$?
[ $st = 1 ] && expect "obtain: an ISO that is not Proxmox VE's installer" "is not a Proxmox VE installer ISO" "$out" ||
    fail "obtain proxmox, not an installer: exit $st: $out"
[ ! -e $OB/dl/proxmox/9.3 ] && [ -z "$(ls -d $OB/dl/tmp.* 2>/dev/null)" ] &&
    pass "obtain proxmox: a failure leaves no folder" || fail "obtain proxmox failed, and left: $(ls $OB/dl $OB/dl/proxmox 2>&1)"
print "the installer" > $PT/pve-installer.squashfs
# A failed download: FAILED, and why
obfresh
rm $VSRC/oel-test.iso
out=$(obrun oel9); st=$?
[ $st = 1 ] && expect "obtain: a failed download says why" "cannot download https://vendor.test/oracle/oel-test.iso" "$out" ||
    fail "obtain, no DVD: exit $st: $out"
# 4.1.0: a download that cannot be written (a full /var, on a new server)
# said "cannot download"
obfresh
export VCURL_FULL=oel-test.iso
out=$(obrun oel9); st=$?
unset VCURL_FULL
[ $st = 1 ] && expect "obtain: a full file system says so" "cannot write oel-test.iso: is " "$out" ||
    fail "obtain, full file system: exit $st: $out"
case $out in *"cannot download https://vendor.test/oracle/oel-test.iso"*)
	fail "obtain, full file system: says cannot download: $out" ;;
*) pass "obtain: a full file system is not \"cannot download\"" ;; esac
# 2.11.0 (Phase 15.2): on a terminal, the line changes in place while it
# runs: the step, and the download's size. NB_PROGRESS=1 draws it without a
# terminal; the stand-in curl waits 2 s for each file (VCURL_SLEEP).
cr=$(printf '\r')
obfresh
out=$(obrun ubuntu)
case $out in *"$cr"*) fail "obtain: a line that changes in place, with no terminal" ;;
*) pass "obtain: no line that changes in place in a log" ;; esac
obfresh
out=$(export NB_PROGRESS=1 NB_PROGRESS_SECONDS=1 VCURL_SLEEP=2; obrun ubuntu); st=$?
[ $st = 0 ] && case $out in *"$cr"*) pass "obtain: the line changes in place" ;;
*) fail "obtain: no line that changes in place: $out" ;; esac || fail "obtain with progress: exit $st: $out"
expect "obtain: the signature first" "Ubuntu $NB_UBUNTU_VERSION: checking the signature..." "$out"
expect "obtain: then the download" "Ubuntu $NB_UBUNTU_VERSION: downloading " "$out"
# (3.8.1: under 0.1 GB, in MB)
expect "obtain: at the end, what was downloaded, and how long" "Ubuntu $NB_UBUNTU_VERSION: done: 1 MB downloaded and checked in " "$out"
[ -z "$(print -r -- "$out" | tr "$cr" '\n' | awk 'length > 80')" ] && pass "obtain: each state fits in 80 columns" ||
    fail "obtain: a state over 80 columns: $out"
# A download that a stopped run left: it goes on, and the line says so
obfresh
mkdir -p $OB/dl/iso
print ubu > $OB/dl/iso/ubuntu-test.iso.part
out=$(export NB_PROGRESS=1 NB_PROGRESS_SECONDS=1 VCURL_SLEEP=2; obrun ubuntu)
expect "obtain: a download from a stopped run goes on" "Ubuntu $NB_UBUNTU_VERSION: resumed: " "$out"
# Again: downloaded before
out=$(export NB_PROGRESS=1 NB_PROGRESS_SECONDS=1; obrun ubuntu)
expect "obtain: downloaded before" "Ubuntu $NB_UBUNTU_VERSION: done: downloaded before, checked in " "$out"
# -v: the detail of each step
obfresh
out=$(export OBV=1; obrun ubuntu)
expect "obtain -v: the detail of each step" "    |   download:   https://vendor.test/ubuntu/ubuntu-test.iso" "$out"
rm -rf $OB
vfresh
print "changed" >> $VR/dl/iso/alpine-ext-test.iso
vcase "an Alpine image that is not the pinned one" "alpine-ext-test.iso: its SHA256 is not the one in versions.conf"
print "extended image" > $VR/dl/iso/alpine-ext-test.iso
sqsign other $VR/dl/iso/alpine-nb-test.tar.gz $VSRC/alpine-nb-test.tar.gz.asc
vcase "an Alpine image signed by another key" "alpine-nb-test.tar.gz: no good signature by $VF"
mv $VR/dl/iso/alpine-nb-test.tar.gz $T/nb.keep
vcase "an Alpine image that is not fetched" "alpine-nb-test.tar.gz: not in $VR/dl/iso (Alpine signs the image: fetch it first)"
mv $T/nb.keep $VR/dl/iso/alpine-nb-test.tar.gz
print "changed" >> $O/base80.tgz
vcase "a changed OpenBSD set" "OpenBSD sets: signify -C with $K/openbsd-80-base.pub failed"
print "base set" > $O/base80.tgz
cat $K/vendor.cert $K/other.cert > $VS/keys/vendor/ubuntu.asc
vcase "a key file with a second key" "keys/vendor/ubuntu.asc must hold only the key $VF"
cp $K/other.cert $VS/keys/vendor/ubuntu.asc
vcase "a key file with another key" "keys/vendor/ubuntu.asc must hold only the key $VF"
rm $VS/keys/vendor/ubuntu.asc
vcase "no key file" "no key file $VS/keys/vendor/ubuntu.asc"
cp $K/vendor.cert $VS/keys/vendor/ubuntu.asc
refuse "verify without sq" "verify needs sq: doas pkg_add sequoia-sq" VNnosq verify
out=$(VNnosq verify openbsd); st=$?
[ $st = 0 ] && expect "verify openbsd needs no sq" "verify: 1 verified, 0 failed" "$out" ||
    fail "verify openbsd without sq: exit $st: $out"
[ "$(ntmp)" = "$before" ] && pass "verify: no temporary folder is left after failures" ||
    fail "verify left a /tmp/netboot-verify folder after failures"

print "== update and import -n (2.6.0; a stand-in vendor site, throwaway keys)"
cat >> $VS/versions.conf <<EOF
NB_UBUNTU_RELEASES=https://vendor.test/ubuntu
NB_OEL_CHECKSUMS=https://vendor.test/oracle/checksum/
NB_OEL_ISOS=https://vendor.test/oracle/isos
NB_OPENBSD_MIRROR=https://vendor.test/openbsd
NB_ALPINE_RELEASES=https://vendor.test/alpine
NB_FREEBSD_RELEASES=https://vendor.test/freebsd
NB_FREEBSD_MIRROR=https://vendor.test/freebsd/mirror
EOF
# 3.0.0: what netboot serves is ROOT/serve; here only its records and
# .netboot-env (update -n and os add -n change nothing)
vserve() {	# vserve: $VR/serve, with the test share's records
	rm -rf $VR/serve
	mkdir -p $VR/serve/versions && cp $VS/versions.d/*.conf $VR/serve/versions/ &&
	    print env=production > $VR/serve/.netboot-env
}
vserve
rm -rf $VSRC && mkdir -p $VSRC
# Ubuntu: SHA256SUMS of the series, signed; 26.04.10 is newer than 26.04.9
print "ubuntu 26.04.2 image" > $T/u2.iso
{
	for v in 26.04.1 26.04.9 26.04.10; do
		print "$(print $v | sha256) *ubuntu-$v-live-server-amd64.iso"
	done
	print "$(sha256 -q $T/u2.iso) *ubuntu-26.04.2-live-server-amd64.iso"
	print "$(print desktop | sha256) *ubuntu-26.04.11-desktop-amd64.iso"
} > $VSRC/SHA256SUMS
sqsign vendor $VSRC/SHA256SUMS $VSRC/SHA256SUMS.gpg
out=$(VN update -n ubuntu); st=$?
[ $st = 0 ] && expect "update -n ubuntu: the newest point release" "Ubuntu 26.04.10 is out. netboot serves 26.04.1." "$out" ||
    fail "update -n ubuntu: exit $st: $out"
expect "update -n: says what it would do" "would download and check it, and serve it in place of 26.04.1" "$out"
# 2.6.1: one line for each step, under one heading
expect "update -n: the signature, checked" "  signature:  good: SHA256SUMS, signed by $VF" "$out"
expect "update -n: what it needs" "  needs:      " "$out"
out=$(VN update -n ubuntu 26.04.2 2>&1)
expect "update -n ubuntu VERSION: that version" "Ubuntu 26.04.2 is out. netboot serves 26.04.1." "$out"
refuse "update: a version that the vendor does not have" "Ubuntu 26.04.7: not in" VN update -n ubuntu 26.04.7
sqsign other $VSRC/SHA256SUMS $VSRC/SHA256SUMS.gpg
refuse "update: a signature by another key stops it" "SHA256SUMS has no good signature" VN update -n ubuntu
[ "$(ls $VR/serve/versions)" = "$(ls $VS/versions.d)" ] && [ ! -e $VR/serve/versions.old ] &&
    pass "update: nothing recorded after a bad signature" ||
    fail "update recorded after a bad signature: $(ls -R $VR/serve)"
sqsign vendor $VSRC/SHA256SUMS $VSRC/SHA256SUMS.gpg
# import: the vendor's name gives the OS and version; the SHA256 must be
# the signed one
cp $T/u2.iso $T/ubuntu-26.04.2-live-server-amd64.iso
out=$(VN import -n $T/ubuntu-26.04.2-live-server-amd64.iso 2>&1); st=$?
[ $st = 0 ] && expect "import -n: the ISO is the vendor's" "is the vendor's file (SHA256)" "$out" ||
    fail "import -n: exit $st: $out"
expect "import -n: the version from the name" "ubuntu-26.04.2-live-server-amd64.iso: Ubuntu 26.04.2" "$out"
expect "import -n: then as update" "would put ubuntu-26.04.2-live-server-amd64.iso into $VR/dl/iso, and go on as update" "$out"
print "changed" >> $T/ubuntu-26.04.2-live-server-amd64.iso
refuse "import: a file that is not the vendor's" "is not the vendor's ubuntu-26.04.2-live-server-amd64.iso" \
    VN import -n $T/ubuntu-26.04.2-live-server-amd64.iso
refuse "import: a name it does not know" "import knows the vendors' names" VN import -n /etc/hosts
# Oracle: the newest update from the listing; the name changed at 9.9
print '<a href="OracleLinux-R9-U4-Server-x86_64.checksum">x</a>
<a href="OracleLinux-R9-U9-Server-x86_64.checksums">x</a>
<a href="OracleLinux-R8-U10-Server-x86_64.checksum">x</a>' > $VSRC/checksum.index
print "$(print oracle99 | sha256)  OracleLinux-R9-U9-x86_64-dvd.iso" > $T/o99.plain
sqclear vendor $T/o99.plain $VSRC/OracleLinux-R9-U9-Server-x86_64.checksums
out=$(VN update -n oel9 2>&1); st=$?
[ $st = 0 ] && expect "update -n oel9: the newest update, from .checksums" "Oracle Linux 9.9 is out. netboot serves 9.4." "$out" ||
    fail "update -n oel9: exit $st: $out"
# 3.0.0: update stays within a release; a new one comes with os add
refuse "update: a release that netboot does not serve" "netboot serves no Oracle Linux 10" VN update -n oel9 10.0
refuse "os add: Oracle Linux 10 is another family" "Oracle Linux 10 is another family" VN os add -n oel9 10.0
# Alpine: latest-releases.yaml (not signed)
print -- "---
-
  version: 3.25.1
  flavor: alpine-netboot
  file: alpine-netboot-3.25.1-x86_64.tar.gz
  sha256: $(print nb | sha256)
  size: 1000
-
  version: 3.25.1
  flavor: alpine-extended
  file: alpine-extended-3.25.1-x86_64.iso
  sha256: $(print ext | sha256)
  size: 2000" > $VSRC/latest-releases.yaml
out=$(VN update -n alpine 2>&1); st=$?
[ $st = 0 ] && expect "update -n alpine: the newest of its branch" "Alpine 3.25.1 is out. netboot serves 3.25.0." "$out" ||
    fail "update -n alpine: exit $st: $out"
refuse "update alpine: only the newest of a branch" "the newest of v3.25 is 3.25.1" VN update -n alpine 3.25.0
# FreeBSD (3.3.0): the signed announcement of each minor release; 15.2
# is out, 16.0 is not
for v in 15.1 15.2; do
	mkdir -p $VSRC/freebsd/${v}R
	print "SHA256 (FreeBSD-$v-RELEASE-amd64-bootonly.iso) = $(print fb$v | sha256)" > $T/fb$v.plain
	sqclear vendor $T/fb$v.plain $VSRC/freebsd/${v}R/announce.asc
done
print fb15.2 > $VSRC/FreeBSD-15.2-RELEASE-amd64-bootonly.iso
out=$(VN update -n freebsd 2>&1); st=$?
[ $st = 0 ] && expect "update -n freebsd: the newest minor release" "FreeBSD 15.2 is out. netboot serves 15.1." "$out" ||
    fail "update -n freebsd: exit $st: $out"
expect "update -n freebsd: the signature" "  signature:  good: announce.asc, signed by $VF" "$out"
refuse "update freebsd: a version that is not out" "FreeBSD 15.7: cannot download" VN update -n freebsd 15.7
refuse "update freebsd: 16 is another release" "netboot serves no FreeBSD 16" VN update -n freebsd 16.0
refuse "os add freebsd: 16.0 is not out" "FreeBSD 16.0: cannot download" VN os add -n freebsd 16.0
refuse "os add freebsd: a version that is not MAJOR.MINOR" "a version is MAJOR.MINOR" VN os add -n freebsd 16
sqclear other $T/fb15.2.plain $VSRC/freebsd/15.2R/announce.asc
refuse "update freebsd: an announcement signed by another key" "announce.asc has no good signature by $VF" \
    VN update -n freebsd
sqclear vendor $T/fb15.2.plain $VSRC/freebsd/15.2R/announce.asc
cp $VSRC/FreeBSD-15.2-RELEASE-amd64-bootonly.iso $T/
out=$(VN import -n $T/FreeBSD-15.2-RELEASE-amd64-bootonly.iso 2>&1); st=$?
[ $st = 0 ] && expect "import -n: FreeBSD's ISO, by its name" "FreeBSD-15.2-RELEASE-amd64-bootonly.iso: FreeBSD 15.2" "$out" ||
    fail "import -n freebsd: exit $st: $out"
expect "import -n: FreeBSD's ISO is the vendor's" "is the vendor's file (SHA256)" "$out"
# Proxmox VE (3.6.0): the mirror's listing and the signed SHA256SUMS. A
# respin (9.4-2) is the same version, and the newest of it counts; 9.10
# is newer than 9.4
mkdir -p $VSRC/proxmox/iso
print '<a href="proxmox-ve_9.3-1.iso">proxmox-ve_9.3-1.iso</a>
<a href="proxmox-ve_9.4-1.iso">x</a> <a href="proxmox-ve_9.4-2.iso">x</a>
<a href="proxmox-ve_9.1-1.iso">x</a> <a href="proxmox-ve_9.3-2.iso">x</a>
<a href="proxmox-ve_8.4-1.iso">x</a> <a href="SHA256SUMS">x</a>' > $VSRC/iso.index
for i in 9.3-1 9.3-2 9.4-1 9.4-2 9.1-1 8.4-1; do print "pve $i" > $VSRC/proxmox-ve_$i.iso; done
for i in 9.3-1 9.3-2 9.4-1 9.4-2 9.1-1 8.4-1; do print "$(sha256 -q $VSRC/proxmox-ve_$i.iso)  proxmox-ve_$i.iso"; done \
    > $VSRC/proxmox/iso/SHA256SUMS
sqsign vendor $VSRC/proxmox/iso/SHA256SUMS $VSRC/proxmox/iso/SHA256SUMS.asc
print proxmox > $VSRC/proxmox-test.iso
# 3.6.3: each Proxmox VE version is a release of its own (the user chose
# it): 9.1 comes beside 9.3 (os add refused it as "of the release 9"), and
# update has no point releases to look for
out=$(VN os add -n proxmox 9.1 2>&1); st=$?
[ $st = 0 ] && expect "os add -n proxmox 9.1: an older version, beside 9.3" "Proxmox VE 9.1, beside 9.3" "$out" ||
    fail "os add -n proxmox 9.1: exit $st: $out"
out=$(VN os add -n proxmox 9.4 2>&1); st=$?
[ $st = 0 ] && expect "os add -n proxmox 9.4: a newer version, beside 9.3" "Proxmox VE 9.4, beside 9.3" "$out" ||
    fail "os add -n proxmox 9.4: exit $st: $out"
expect "os add -n proxmox: the signature" "  signature:  good: SHA256SUMS, signed by $VF" "$out"
refuse "os add proxmox: a version that netboot serves" "netboot serves Proxmox VE 9.3 already" VN os add -n proxmox 9.3
refuse "update proxmox: no point releases" "Proxmox VE has no point releases here" VN update -n proxmox
refuse "update proxmox VERSION: no point releases" "doas netboot os add proxmox VERSION" VN update -n proxmox 9.4
print '<a href="proxmox-ve_9.10-1.iso">x</a>' >> $VSRC/iso.index
print "pve 9.10-1" > $VSRC/proxmox-ve_9.10-1.iso
print "$(sha256 -q $VSRC/proxmox-ve_9.10-1.iso)  proxmox-ve_9.10-1.iso" >> $VSRC/proxmox/iso/SHA256SUMS
sqsign vendor $VSRC/proxmox/iso/SHA256SUMS $VSRC/proxmox/iso/SHA256SUMS.asc
expect "os add -n proxmox 9.10: newer than 9.4" "Proxmox VE 9.10, beside 9.3" "$(VN os add -n proxmox 9.10 2>&1)"
refuse "os add proxmox: a version that is not out" "Proxmox VE 9.7: no ISO in https://vendor.test/proxmox/iso/" \
    VN os add -n proxmox 9.7
refuse "os add proxmox: 10.0 is not out" "Proxmox VE 10.0: no ISO" VN os add -n proxmox 10.0
refuse "os add proxmox: a version that is not MAJOR.MINOR" "a version is MAJOR.MINOR" VN os add -n proxmox 10.x
sqsign other $VSRC/proxmox/iso/SHA256SUMS $VSRC/proxmox/iso/SHA256SUMS.asc
refuse "os add proxmox: SHA256SUMS signed by another key" "SHA256SUMS has no good signature by $VF" \
    VN os add -n proxmox 9.4
sqsign vendor $VSRC/proxmox/iso/SHA256SUMS $VSRC/proxmox/iso/SHA256SUMS.asc
# 3.6.3: 9.4 is a release of its own: os add takes it, not import. A
# respin of the version that netboot serves (9.3-2) is checked, and is
# not newer
cp $VSRC/proxmox-ve_9.4-2.iso $VSRC/proxmox-ve_9.3-2.iso $T/
refuse "import proxmox: 9.4 is a new release" "a new release comes beside the others with doas netboot os add proxmox 9.4" \
    VN import -n $T/proxmox-ve_9.4-2.iso
out=$(VN import -n $T/proxmox-ve_9.3-2.iso 2>&1); st=$?
[ $st = 0 ] && expect "import -n: Proxmox VE's ISO, by its name" "proxmox-ve_9.3-2.iso: Proxmox VE 9.3" "$out" ||
    fail "import -n proxmox: exit $st: $out"
expect "import -n: Proxmox VE's ISO is the vendor's" "is the vendor's file (SHA256)" "$out"
expect "import -n: a respin of the version served is not newer" "9.3 is not newer: nothing to do" "$out"
# OpenWrt (3.8.0): the releases listing (no release candidates), and each
# release's sha256sums, signed in sha256sums.asc. 25.12.10 is newer than
# 25.12.7; 26.1 has only a release candidate
owrel() {	# owrel VERSION [big]: its two images (big: 3 MB of random
	# bytes each) and its signed sha256sums
	typeset d=$VSRC/openwrt/releases/$1/targets/x86/64 i
	mkdir -p $d
	for i in combined combined-efi; do
		if [ "${2:-}" = big ]; then
			dd if=/dev/urandom bs=1000000 count=3 2>/dev/null
		else
			print "openwrt $1 $i"
		fi | gzip -c > $VSRC/openwrt-$1-x86-64-generic-squashfs-$i.img.gz
		print "$(sha256 -q $VSRC/openwrt-$1-x86-64-generic-squashfs-$i.img.gz) *openwrt-$1-x86-64-generic-squashfs-$i.img.gz"
	done > $d/sha256sums
	print "$(print rootfs | sha256) *openwrt-$1-x86-64-rootfs.tar.gz" >> $d/sha256sums
	sqsign vendor $d/sha256sums $d/sha256sums.asc
}
owrel 24.10.5 big
for v in 25.12.7 25.12.10; do owrel $v; done
print '<a href="../">../</a> <a href="24.10.5/">24.10.5/</a> <a href="25.12.6/">25.12.6/</a>
<a href="25.12.7/">25.12.7/</a> <a href="25.12.10/">25.12.10/</a> <a href="26.1.0-rc1/">26.1.0-rc1/</a>
<a href="faillogs/">faillogs/</a>' > $VSRC/releases.index
out=$(VN update -n openwrt 2>&1); st=$?
[ $st = 0 ] && expect "update -n openwrt: the newest of its series" "OpenWrt 25.12.10 is out. netboot serves 25.12.6." "$out" ||
    fail "update -n openwrt: exit $st: $out"
expect "update -n openwrt: the signature" "  signature:  good: sha256sums, signed by $VF" "$out"
out=$(VN update -n openwrt 25.12.7 2>&1)
expect "update -n openwrt VERSION: that version" "OpenWrt 25.12.7 is out. netboot serves 25.12.6." "$out"
refuse "update openwrt: a version that is not out" "OpenWrt 25.12.8: not in https://vendor.test/openwrt/releases/" \
    VN update -n openwrt 25.12.8
refuse "os add openwrt: a version that is not a version" "OpenWrt snapshot: a version is like 25.12.6" \
    VN os add -n openwrt snapshot
out=$(VN os add -n openwrt 24.10 2>&1); st=$?
[ $st = 0 ] && expect "os add -n openwrt 24.10: the newest of that series, beside 25.12.6" "OpenWrt 24.10.5, beside 25.12.6" "$out" ||
    fail "os add -n openwrt 24.10: exit $st: $out"
# 3.8.1: the images are linked into their version's folder: on disk once
# (3.8.0 said 50 MB on disk for 25 MB). Each image is 3 MB and a little
expect "os add -n openwrt: the images, on disk once" "  needs:      7 MB to download, 7 MB on disk" "$out"
refuse "os add openwrt: a release candidate does not count" "OpenWrt 26.1: not in" VN os add -n openwrt 26.1
sqsign other $VSRC/openwrt/releases/25.12.10/targets/x86/64/sha256sums $VSRC/openwrt/releases/25.12.10/targets/x86/64/sha256sums.asc
refuse "update openwrt: sha256sums signed by another key" "OpenWrt 25.12.10: sha256sums has no good signature by $VF" \
    VN update -n openwrt
owrel 25.12.10
cp $VSRC/openwrt-25.12.10-x86-64-generic-squashfs-combined-efi.img.gz $T/
out=$(VN import -n $T/openwrt-25.12.10-x86-64-generic-squashfs-combined-efi.img.gz 2>&1); st=$?
[ $st = 0 ] && expect "import -n: OpenWrt's image, by its name" \
    "openwrt-25.12.10-x86-64-generic-squashfs-combined-efi.img.gz: OpenWrt 25.12.10" "$out" ||
    fail "import -n openwrt: exit $st: $out"
expect "import -n: OpenWrt's image is the vendor's" "is the vendor's file (SHA256)" "$out"
# OpenBSD: no point releases (3.0.0); its next release comes with os add,
# when its SHA256.sig is there
refuse "update openbsd: it has no point releases" "OpenBSD has no point releases" VN update -n openbsd
refuse "os add -n openbsd 8.1: not out" "OpenBSD 8.1 is not out" VN os add -n openbsd 8.1
print "SHA256 (bsd.rd) = $(print k | sha256)" > $T/SHA256.81
signify -G -n -p $K/openbsd-81-base.pub -s $K/openbsd-81-base.sec
signify -S -e -s $K/openbsd-81-base.sec -m $T/SHA256.81 -x $VSRC/SHA256.sig
out=$(VN os add -n openbsd 8.1 2>&1); st=$?
[ $st = 0 ] && expect "os add -n openbsd 8.1: signed, beside 8.0" "OpenBSD 8.1, beside 8.0" "$out" ||
    fail "os add -n openbsd 8.1: exit $st: $out"
expect "os add -n openbsd: the signature" "  signature:  good: SHA256.sig, signify with openbsd-81-base.pub" "$out"
expect "os add -n: what it would do" "would download and check it, and serve it" "$out"
refuse "os add openbsd: a release that netboot serves" "netboot serves OpenBSD 8.0 already" VN os add -n openbsd 8.0
mv $K/openbsd-81-base.pub $K/k81.keep
refuse "os add openbsd: no signify key for the release" "upgrade the server first" VN os add -n openbsd 8.1
mv $K/k81.keep $K/openbsd-81-base.pub
refuse "update: an OS it does not know" "nosuch is not one of" VN update -n nosuch
refuse "update needs root, unless -n" "run it as root" VN update ubuntu
# 2.12.0 (Phase 15.4): update with no OS looks for a newer version of each
# OS that netboot serves, and keeps what it found for the home screen
mv $VR/serve $VR/serve.away
out=$(VN update); st=$?
[ $st = 0 ] && expect "update, nothing served: nothing to look for" "netboot serves nothing yet" "$out" ||
    fail "update with no OS and nothing served: exit $st: $out"
mv $VR/serve.away $VR/serve
UF=$VR/updates
lrow() { printf '  %-13s %-12s %s\n' "$@"; }	# lrow OS VERSIONS TEXT: a row of update's table
out=$(VN update); st=$?
keep "$out"
[ $st = 0 ] && expect "update: Ubuntu's newest" "$(lrow Ubuntu 26.04.1 '26.04.10 is out')" "$out" ||
    fail "update with no OS: exit $st: $out"
expect "update: Oracle's newest" "$(lrow 'Oracle Linux' 9.4 '9.9 is out')" "$out"
expect "update: Alpine's newest" "$(lrow Alpine 3.25.0 '3.25.1 is out')" "$out"
expect "update: OpenBSD's next release" "$(lrow OpenBSD 8.0 '8.1 is out, a new release')" "$out"
expect "update: FreeBSD's newest" "$(lrow FreeBSD 15.1 '15.2 is out')" "$out"
expect "update: Proxmox VE's newest, a new release (3.6.3)" "$(lrow 'Proxmox VE' 9.3 '9.10 is out, a new release')" "$out"
expect "update: what to do next" "Next: doas netboot os add openbsd 8.1" "$out"
[ "$(sed -n 's/^release_openbsd=//p' $UF) $(sed -n 's/^point_ubuntu=//p' $UF) $(sed -n 's/^point_oel9=//p' $UF) $(sed -n 's/^point_alpine=//p' $UF) $(sed -n 's/^point_freebsd=//p' $UF)" = \
    "8.1 26.04.10 9.9 3.25.1 15.2" ] && pass "update: what it found is kept for the home screen" ||
    fail "update: $UF: $(cat $UF 2>&1)"
grep -qx 'checked_epoch=[0-9][0-9]*' $UF && [ "$(stat -f %Lp $UF)" = 644 ] &&
    pass "update: with the time, for everyone to read" || fail "update: $UF: $(ls -l $UF; cat $UF)"
rm $UF
out=$(VN update -n)
expect "update -n: looks too" "8.1 is out" "$out"
[ ! -e $UF ] && pass "update -n keeps nothing" || fail "update -n wrote $UF"
# A look that fails says why, and the others go on
sqsign other $VSRC/SHA256SUMS $VSRC/SHA256SUMS.gpg
out=$(VN update); st=$?
[ $st = 1 ] && expect "update: a look that fails says why" \
    "$(lrow Ubuntu 26.04.1 "could not look: SHA256SUMS has no good signature by $VF")" "$out" ||
    fail "update with no OS, bad signature: exit $st: $out"
expect "update: the others are looked at" "$(lrow Alpine 3.25.0 '3.25.1 is out')" "$out"
expect "update: the failure is kept" "failed_ubuntu=SHA256SUMS has no good signature by $VF" "$(cat $UF)"
grep -q '^point_ubuntu=' $UF && fail "update kept a version for Ubuntu after a bad signature" ||
    pass "update: no version kept after a bad signature"
sqsign vendor $VSRC/SHA256SUMS $VSRC/SHA256SUMS.gpg
rm $UF

print "== init -n (Phase 11, 2.7.0): a new server"
# 4.1.0: init -n checks the room too. A stand-in df, with DF_FREE KB free
# (96.9 GB by default), so that the room of the test machine does not
# count; it fails for a folder that is not there, as df does.
cat > $T/df-room <<'EOF'
#!/bin/sh
for a; do :; done
[ -d "$a" ] || { echo "df: $a: No such file or directory" >&2; exit 1; }
echo "Filesystem  1024-blocks       Used   Available Capacity Mounted on"
echo "/dev/sd0e        831488      48000   ${DF_FREE:-94608828}     6%    /var"
EOF
chmod 755 $T/df-room
VDF=$T/df-room
# A root with no serve folder, and the user's ISO store with Alpine's image
IR=$T/initroot
mkdir -p $IR $T/isos
print "NB_ISO_IMAGES=$T/isos" >> $T/vsite/netboot.conf
print "extended image" > $T/isos/alpine-ext-test.iso
out=$(VN -r $IR init -n -y 2>&1); st=$?
keep "$out"
[ $st = 0 ] && expect "init -n -y: each version, by default" "Your choices:" "$out" ||
    fail "init -n -y: exit $st: $out"
case $out in *"not served"*) fail "init -n -y: an OS is not chosen: $out" ;; *) pass "init -n -y: no OS left out" ;; esac
expect "init: what netboot needs" "ok:         sq" "$out"
print -r -- "$out" | grep -qE "^  Ubuntu $NB_UBUNTU_VERSION +[0-9.]+ [GM]B +[0-9.]+ [GM]B\$" &&
    pass "init: the repository's version of each, with its sizes" || fail "init: no row for Ubuntu: $out"
expect "init: the table's head" "  VERSION             DOWNLOAD   ON DISK" "$out"
expect "init: an ISO image that is in the store" "found in $T/isos: no download" "$out"
expect "init -n: what it would do" "would download and check them, make the folder that netboot serves and" "$out"
[ ! -e $IR/serve ] && pass "init -n changes nothing" || fail "init -n made $IR/serve"
# 3.0.0: a question for each version. The answers: OpenBSD y, Ubuntu n,
# Oracle Linux n, Alpine y
out=$(printf 'y\nn\nn\ny\n' | VN -r $IR init -n 2>&1)
expect "init: the question names the version" "Serve Ubuntu $NB_UBUNTU_VERSION? (y/n) [y]: " "$out"
expect "init: the OSes chosen" "    Ubuntu         not served" "$out"
expect "init: and not chosen" "    Oracle Linux   not served" "$out"
print -r -- "$out" | grep -qE '^    Alpine         [0-9.]+$' && pass "init: Alpine chosen" ||
    fail "init: no Alpine in the choices: $out"
# 2.10.1: an answer that is not y or n is asked again (it was a no)
out=$(printf 'maybe\ny\nn\nn\nn\n' | VN -r $IR init -n 2>&1)
expect "init: an answer that is not y or n" "\"maybe\" is not y or n. Try again." "$out"
print -r -- "$out" | grep -qE '^    OpenBSD        [0-9.]+$' && pass "init: then the answer counts" ||
    fail "init: after a wrong answer: $out"
# 2.10.1: every size first, then the questions: the table comes before the
# first question (the server: an answer typed during a lookup went to the next
# question)
print -r -- "$out" | awk '/Alpine [0-9.]+ +[0-9.]+ [GM]B/ { t = NR } /Serve OpenBSD/ && !q { q = NR }
    END { exit !(t && q && t < q) }' && pass "init: the sizes before the first question" ||
    fail "init: a question before the sizes: $out"
out=$(printf 'n\nn\nn\nn\n' | VN -r $IR init -n 2>&1); st=$?
[ $st = 1 ] && expect "init: no version chosen" "no version chosen" "$out" || fail "init, none: exit $st: $out"
# 3.0.0: each version that the repository lists is offered, newest first
sed 's/26\.04\.1/24.04.4/g' $VS/versions.d/ubuntu-26.04.1.conf > $VS/versions.d/ubuntu-24.04.4.conf
out=$(printf 'n\ny\ny\nn\nn\n' | VN -r $IR init -n 2>&1)
expect "init: a question for each version" "Serve Ubuntu 24.04.4? (y/n) [y]: " "$out"
print -r -- "$out" | grep -qE '^  Ubuntu 24\.04\.4 +[0-9.]+ [GM]B +[0-9.]+ [GM]B$' && pass "init: each version's sizes" ||
    fail "init: no row for Ubuntu 24.04.4: $out"
expect "init: both versions in the choices" "    Ubuntu         26.04.1, 24.04.4" "$out"
rm $VS/versions.d/ubuntu-24.04.4.conf
refuse "init: what is missing stops it" "missing:    sq: doas pkg_add sequoia-sq" VNnosq -r $IR init -n -y
mkdir -p $IR/serve
refuse "init: a serve folder stops it" "init is for a new server" VN -r $IR init -n -y
refuse "init: says how to start again (2.9.2)" "To start again: doas netboot reset (part 5), then doas netboot init" \
    VN -r $IR init -n -y
rmdir $IR/serve
print "# netboot host records" > $T/init.save
out=$(VN -r $IR init -n -y -s $T/init.save 2>&1)
expect "init -s: restores first" "would restore the host records" "$out"
expect "init -s: the restore is step 2" "2. The host records and versions from $T/init.save" "$out"
expect "init -s: then step 3" "3. The versions to serve" "$out"
refuse "init -s: a file that is not there" "no file $T/nosuch" VN -r $IR init -n -y -s $T/nosuch
# Phase 14 (2.10.0): the steps without a gap (the server: 1, then 3); an OS in
# dl already is "already downloaded"; Oracle's DVD goes once its files are
# copied out, so less is kept than is downloaded
oiso=$(sed -n 's/^NB_OEL_URL=//p' $VS/versions.d/oel9-9.4.conf)
oiso=${oiso##*/}
dd if=/dev/zero of=$VSRC/$oiso bs=1m count=3 2>/dev/null
out=$(VN -r $IR init -n -y 2>&1)
expect "init: the steps without a gap" "2. The versions to serve" "$out"
case $out in *"3. The versions"*) fail "init: the versions are step 3 without -s: $out" ;; *) pass "init: no step 2 without -s" ;; esac
print -r -- "$out" | grep -qE "^  Oracle Linux 9\.4 +[0-9]+ MB +[0-9]+ MB  needs [0-9]+ MB free to unpack it\$" &&
    pass "init: Oracle's DVD is not kept, and the room it needs on the way" || fail "init: Oracle's row: $out"
print -r -- "$out" | grep -qE "^  To download: [0-9.]+ [GM]B\. On disk: [0-9.]+ [GM]B more, with [0-9.]+ [GM]B free\.\$" &&
    pass "init: the total, with what stays on disk" || fail "init: no total line: $out"
rm $VSRC/$oiso
mkdir -p $IR/dl/oel9/9.4
print "$OES" > $IR/dl/oel9/9.4/.fetched
out=$(VN -r $IR init -n -y 2>&1)
print -r -- "$out" | grep -qE "^  Oracle Linux 9\.4 +- +-  already downloaded\$" &&
    pass "init: an OS that is in dl already" || fail "init: Oracle's row, downloaded: $out"
# OpenBSD n, Ubuntu n, Oracle Linux y, Alpine n, FreeBSD n (3.3.1: its
# dist sets count, and the default y downloads them), Proxmox VE n (3.6.0),
# OpenWrt n (3.8.0)
out=$(print 'n\nn\ny\nn\nn\nn\nn' | VN -r $IR init -n 2>&1)
expect "init: only OSes that are here: nothing to download" "  Nothing to download." "$out"
rm -r $IR/dl
# 3.8.0: OpenWrt without Alpine, its carrier: the last question is OpenWrt's
initow() { printf 'n\nn\nn\nn\nn\nn\ny\n' | VN -r $IR init -n; }
refuse "init: OpenWrt without Alpine" \
    "OpenWrt installs from Alpine's netboot files: serve Alpine too, or not OpenWrt. Nothing changed" initow
out=$(printf 'n\nn\nn\ny\nn\nn\ny\n' | VN -r $IR init -n 2>&1); st=$?
[ $st = 0 ] && print -r -- "$out" | grep -qE '^    OpenWrt        [0-9.]+$' &&
    pass "init: OpenWrt with Alpine" || fail "init: OpenWrt with Alpine: exit $st: $out"

print "== init on a new server (4.1.0, a test of the guide)"
# No folder of NB_ROOT yet: init measured nothing, so it did not check the
# room, and filled /var. Now: the folder above it.
mkdir -p $T/newsrv
VNdf() { (export DF_FREE; VN "$@"); }
DF_FREE=783488
refuse "init: too little room on a new server stops it" "not enough space for $T/newsrv/netboot" \
    VNdf -r $T/newsrv/netboot init -n -y
refuse "init: says what to do when there is too little room" "or set NB_ROOT in $T/vsite/netboot.conf" \
    VNdf -r $T/newsrv/netboot init -n -y
[ ! -e $T/newsrv/netboot ] && pass "init: too little room changes nothing" || fail "init, too little room, made $T/newsrv/netboot"
DF_FREE=94608828
out=$(VNdf -r $T/newsrv/netboot init -n -y); st=$?
[ $st = 0 ] && expect "init: the room of the folder above NB_ROOT" "with 96.9 GB free." "$out" ||
    fail "init on a new server, room: exit $st: $out"
unset DF_FREE
# init_end: init needs root, so its end runs alone here, with stand-ins
IEF=$(fns init_end)
case $IEF in *"init_end() {"*) pass "found init_end in netboot" ;; *) fail "no init_end in netboot" ;; esac
cat > $T/rcctl-ie <<'EOF'
#!/bin/sh
# IE_ENABLED: the enabled services; IE_DIES: one that stops when it starts
case $1 in
check) [ -f "$IE_DIR/$2" ] ;;
get) case " $IE_ENABLED " in *" $2 "*) exit 0 ;; esac; exit 1 ;;
start|restart) echo "$1 $2" >> "$IE_DIR/log"
	case " $IE_DIES " in *" $2 "*) rm -f "$IE_DIR/$2" ;; *) : > "$IE_DIR/$2" ;; esac ;;
esac
EOF
cat > $T/dhcptool-ie <<'EOF'
#!/bin/sh
[ "$1 $2" = "export hosts" ] && printf '%s' "$IE_HOSTS"
EOF
chmod 755 $T/rcctl-ie $T/dhcptool-ie
ierun() {	# ierun SFILE: init_end, with the stand-ins
	( RCCTL=$T/rcctl-ie DHCPTOOL=$T/dhcptool-ie IE_DIR=$T/ie
	  export IE_DIR IE_ENABLED="${IE_ENABLED:-tftpd httpd slowcgi}" IE_DIES="${IE_DIES:-}" IE_HOSTS="${IE_HOSTS:-}"
	  say() { print -r -- "$*"; }
	  step() { say "5. $*"; }
	  served_text() { print "netboot now serves: OpenBSD 8.0"; }
	  check_server() { [ -z "${IE_FAIL:-}" ] || { print "FAIL  httpd does not run"; return 1; }; }
	  eval "$IEF"
	  init_end "$1" ) 2>&1
}
rm -rf $T/ie && mkdir $T/ie
out=$(ierun ""); st=$?
[ $st = 0 ] && expect "init: starts slowcgi too" "  started:    slowcgi" "$out" || fail "init_end: exit $st: $out"
expect "init: started, as before" "  started:    httpd" "$out"
expect "init: set up, when the check passes" "Netboot is set up. What is left:" "$out"
case $out in *unboundtool*) fail "init: the unbound step with no hosts in dhcpd.conf: $out" ;;
*) pass "init: no unbound step when dhcpd.conf has no hosts" ;; esac
expect "init: then add" "  - make each host netboot: doas netboot add" "$out"
# Running: restarted. httpd stops just after it starts (no logdir, on the
# new server): not "started"
rm -f $T/ie/httpd
out=$(IE_DIES=httpd IE_FAIL=1 IE_HOSTS="lab1 192.0.2.10" ierun ""); st=$?
[ $st = 1 ] && expect "init: a failed check exits 1" "Netboot serves, but the check failed." "$out" ||
    fail "init_end, failed check: exit $st: $out"
expect "init: a service that is running is restarted" "  restarted:  tftpd" "$out"
expect "init: a service that stops at once is named" "  not running: httpd: see /var/log/daemon, then doas rcctl start httpd" "$out"
case $out in *"started:    httpd"*|*"Netboot is set up"*) fail "init_end: httpd that stopped, as set up: $out" ;;
*) pass "init: not \"set up\" when the check fails" ;; esac
rm -f $T/ie/tftpd $T/ie/slowcgi
out=$(IE_ENABLED="tftpd httpd" IE_HOSTS="lab1 192.0.2.10" ierun $T/init.save); st=$?
expect "init: the unbound step when dhcpd.conf has hosts" "      dhcptool export hosts | doas unboundtool import" "$out"
expect "init -s: install again" "  - install a host again: doas netboot install NAME" "$out"
case $out in *slowcgi*) fail "init_end: started slowcgi that is not enabled: $out" ;;
*) pass "init: not slowcgi when it is not enabled" ;; esac

print "== os add -n OS VERSION (Phase 12; 3.0.0: a release beside the others)"
# The 24.04 series' SHA256SUMS: its newest point release, signed
cp $VSRC/SHA256SUMS $T/sums.2604 && cp $VSRC/SHA256SUMS.gpg $T/sums.2604.gpg
{
	print "$(print 2404.3 | sha256) *ubuntu-24.04.3-live-server-amd64.iso"
	print "$(print 2404.4 | sha256) *ubuntu-24.04.4-live-server-amd64.iso"
} > $VSRC/SHA256SUMS
sqsign vendor $VSRC/SHA256SUMS $VSRC/SHA256SUMS.gpg
out=$(VN os add -n ubuntu 24.04 2>&1); st=$?
[ $st = 0 ] && expect "os add -n: the series' newest, beside the others" "Ubuntu 24.04.4, beside $NB_UBUNTU_VERSION" "$out" ||
    fail "os add -n ubuntu 24.04: exit $st: $out"
expect "os add -n: the signature, checked" "  signature:  good: SHA256SUMS" "$out"
expect "os add -n: what it would do" "would download and check it, and serve it" "$out"
[ "$(ls $VR/serve/versions)" = "$(ls $VS/versions.d)" ] && pass "os add -n records nothing" ||
    fail "os add -n recorded: $(ls $VR/serve/versions)"
refuse "os add: a point release of a release that netboot serves" "A newer point release of it: doas netboot update ubuntu" \
    VN os add -n ubuntu 26.04.2
sqsign other $VSRC/SHA256SUMS $VSRC/SHA256SUMS.gpg
refuse "os add: a bad signature stops it" "SHA256SUMS has no good signature" VN os add -n ubuntu 24.04
mv $T/sums.2604 $VSRC/SHA256SUMS && mv $T/sums.2604.gpg $VSRC/SHA256SUMS.gpg
refuse "os add: an OpenBSD version without its signify key" "no $K/openbsd-82-base.pub" VN os add -n openbsd 8.2
refuse "os add OS with no version: an OS that is served" "netboot serves Ubuntu 26.04.1 already" VN os add -n ubuntu
# An OS that is not served: the repository's newest version of it
mv $VR/serve/versions/alpine-3.25.0.conf $T/alpine.keep
out=$(VN os add -n alpine 2>&1); st=$?
[ $st = 0 ] && expect "os add -n: an OS that is not served, the repository's version" \
    "Add Alpine 3.25.0 to what netboot serves." "$out" || fail "os add -n alpine: exit $st: $out"
mv $T/alpine.keep $VR/serve/versions/alpine-3.25.0.conf
# 3.3.1: FreeBSD's dist sets are not in its ISO. With the ISO in the store,
# os add freebsd said "0.0 GB to download, 0.5 GB on disk" on this server, then
# downloaded them, and kept 1.1 GB: the dist sets and an image that is the
# ISO and its boot/ again (here the ISO is a few bytes)
fconf=$(ls $VR/serve/versions/freebsd-*.conf)
fiso=$(sed -n 's/^NB_FREEBSD_ISO=//p' $fconf)
mv $fconf $T/freebsd.keep
print "bootonly image" > $T/isos/$fiso
out=$(VN os add -n freebsd 2>&1); st=$?
[ $st = 0 ] && expect "os add -n freebsd, its ISO in the store: the dist sets are downloaded" \
    "  needs:      0.2 GB to download, 0.6 GB on disk" "$out" || fail "os add -n freebsd: exit $st: $out"
rm $T/isos/$fiso
mv $T/freebsd.keep $fconf

print "== the versions on this server (3.0.0: the records in ROOT/serve/versions)"
vserve
out=$(VN versions); st=$?
[ $st = 0 ] && expect "versions: what netboot serves" "$(printf '  %-13s %s' Ubuntu 26.04.1)" "$out" ||
    fail "versions: exit $st: $out"
case $out in *"lists other versions"*) fail "versions: the repository is not the same: $out" ;;
*) pass "versions: nothing to say when the repository lists the same versions" ;; esac
# the server's newer Ubuntu; the one before it kept for undo
mkdir $VR/serve/versions.old
mv $VR/serve/versions/ubuntu-26.04.1.conf $VR/serve/versions.old/
sed 's/26\.04\.1/26.04.2/g; s/ubuntu-test\.iso/ubuntu-26.04.2-live-server-amd64.iso/' \
    $VR/serve/versions.old/ubuntu-26.04.1.conf > $VR/serve/versions/ubuntu-26.04.2.conf
out=$(VN versions); st=$?
[ $st = 0 ] && expect "versions: the server's newer Ubuntu" "$(printf '  %-13s %s' Ubuntu 26.04.2)" "$out" ||
    fail "versions, newer on this server: exit $st: $out"
expect "versions: says what the repository lists" \
    "a new server set up from it would not serve Ubuntu 26.04.2, and would serve Ubuntu 26.04.1." \
    "$(print -r -- "$out" | tr '\n' ' ')"
out=$(VN versions -l); st=$?
keep "$out"
[ $st = 0 ] && print -r -- "$out" | grep -qE '^Ubuntu +26\.04\.2 +yes +- +0$' &&
    pass "versions -l: the server's version, not in the repository" || fail "versions -l: exit $st: $out"
print -r -- "$out" | grep -qE '^Ubuntu +26\.04\.1 +before +yes +-$' &&
    pass "versions -l: the version before, kept for undo" || fail "versions -l: no 26.04.1 before: $out"
out=$(VN versions -p)
expect "versions -p: each record, after its name" "# ubuntu-26.04.2.conf" "$out"
expect "versions -p: the lines for the repository" "NB_UBUNTU_ISO=ubuntu-26.04.2-live-server-amd64.iso" "$out"
mkdir $T/vrepo && cp $VS/versions.d/*.conf $T/vrepo/
out=$(VN versions -p $T/vrepo)
expect "versions -p DIR: writes the server's records" "wrote:      $T/vrepo/ubuntu-26.04.2.conf" "$out"
expect "versions -p DIR: the same ones stay" "the same:   $T/vrepo/openbsd-8.0.conf" "$out"
expect "versions -p DIR: names what netboot does not serve" "not served: $T/vrepo/ubuntu-26.04.1.conf" "$out"
cmp -s $VR/serve/versions/ubuntu-26.04.2.conf $T/vrepo/ubuntu-26.04.2.conf && pass "versions -p DIR: the same record" ||
    fail "versions -p DIR: $T/vrepo/ubuntu-26.04.2.conf is not the server's"
rm -r $T/vrepo
out=$(VN update -n ubuntu 2>&1)
expect "update: from the version that netboot serves" "Ubuntu 26.04.10 is out. netboot serves 26.04.2." "$out"
print 'NB_UBUNTU_URL=$(touch '"$T"'/x)' >> $VR/serve/versions/ubuntu-26.04.2.conf
refuse "a record with a line that is not NAME=VALUE stops netboot" "is not NAME=VALUE" VN -n verify ubuntu
[ ! -e $T/x ] && pass "a record's line is not run" || fail "a record's line ran"
out=$(VN check $VR/serve)
expect "check: a broken record" "FAIL  $VR/serve/versions/ubuntu-26.04.2.conf has a line that is not NAME=VALUE" "$out"
vserve

print "== clean (2.6.0; 3.0.0: versions served before, and the files of netboot before it)"
# Two versions served before: Ubuntu 26.04.0, which undo needs (the last
# change), and Alpine 3.24.4, which nothing needs
mkdir -p $VR/serve/versions.old $VR/serve/www/ubuntu/26.04.0 $VR/serve/www/alpine/3.24.4 \
    $VR/serve/www/ubuntu/20.04.1 $VR/dl/ubuntu/26.04.0 $VR/dl/ubuntu/26.04.1 $VR/dl/alpine/3.24.4
sed 's/26\.04\.1/26.04.0/g; s/ubuntu-test\.iso/ubuntu-26.04.0-live-server-amd64.iso/' \
    $VS/versions.d/ubuntu-26.04.1.conf > $VR/serve/versions.old/ubuntu-26.04.0.conf
sed 's/3\.25\.0/3.24.4/g; s/v3\.25/v3.24/; s/alpine-nb-test/alpine-nb-old/; s/alpine-ext-test/alpine-ext-old/' \
    $VS/versions.d/alpine-3.25.0.conf > $VR/serve/versions.old/alpine-3.24.4.conf
print "2026-01-01-000000 update ubuntu 26.04.0 26.04.1" > $VR/serve/changes
print old > $VR/dl/iso/ubuntu-26.04.0-live-server-amd64.iso
print old > $VR/dl/iso/alpine-nb-old.tar.gz
# What a stopped run left in the folder, 10 minutes old or more
mkdir $VR/serve/www/.3.25.9.new && touch -t 202601010000 $VR/serve/www/.3.25.9.new
# 4.0.0: what netboot before 3.0.0 left is not netboot's any more: it stays
mkdir -p $VR/live
# A download that a stopped run left; 2.12.0: one that runs now stays
print part > $VR/dl/iso/x.iso.part
touch -t 202601010000 $VR/dl/iso/x.iso.part
print part > $VR/dl/iso/y.iso.part
# 2.12.0: the folders that stopped runs left in /tmp, a day old (a run
# that goes on writes into its own)
mkdir $NB_TMPDIR/netboot-init.old $NB_TMPDIR/netboot-init.new $NB_TMPDIR/other.old
touch -t 202601010000 $NB_TMPDIR/netboot-init.old $NB_TMPDIR/other.old
# 3.5.0: and a fetch's working folder in dl, a day old (the server had one of
# 584 MB from a stopped os add freebsd)
mkdir $VR/dl/tmp.old1 $VR/dl/tmp.new1
touch -t 202601010000 $VR/dl/tmp.old1
# Phase 14: Oracle's DVD is not in use once its files are copied out
print dvd > $VR/dl/iso/oel-test.iso
out=$(VN clean -n); st=$?
keep "$out"
[ $st = 0 ] && expect "clean -n: a version that nothing needs goes" "version	Alpine 3.24.4" "$out" ||
    fail "clean -n: exit $st: $out"
case $out in *"Ubuntu 26.04.0"*) fail "clean -n: Ubuntu 26.04.0 goes, which undo needs" ;;
*) pass "clean -n: a version that undo needs stays" ;; esac
for f in $VR/dl/alpine/3.24.4 $VR/dl/iso/alpine-nb-old.tar.gz $VR/serve/www/ubuntu/20.04.1 \
    $VR/serve/www/.3.25.9.new $VR/dl/iso/x.iso.part $VR/dl/iso/oel-test.iso $NB_TMPDIR/netboot-init.old \
    $VR/dl/tmp.old1; do
	expect "clean -n: ${f#$T/} goes" "$f" "$out"
done
for f in $VR/dl/ubuntu/26.04.0 $VR/dl/iso/ubuntu-26.04.0-live-server-amd64.iso $VR/dl/ubuntu/26.04.1 \
    $VR/dl/openbsd $VR/dl/iso/alpine-nb-test.tar.gz $VR/dl/iso/y.iso.part $VR/serve/www/ubuntu/26.04.0 \
    $NB_TMPDIR/netboot-init.new $NB_TMPDIR/other.old $VR/dl/tmp.new1 $VR/live; do
	case $out in *"$f"*) fail "clean -n would remove ${f#$T/}, which stays" ;; *) pass "clean -n: ${f#$T/} stays" ;; esac
done
[ -d $VR/serve/www/.3.25.9.new ] && [ -f $VR/serve/versions.old/alpine-3.24.4.conf ] && pass "clean -n removes nothing" ||
    fail "clean -n removed something"
out=$(VN clean </dev/null); st=$?
[ $st = 1 ] && expect "clean asks first (no answer: nothing)" "nothing changed" "$out" || fail "clean, no answer: exit $st: $out"
out=$(VN clean -y); st=$?
[ $st = 0 ] && [ ! -e $VR/serve/versions.old/alpine-3.24.4.conf ] && [ ! -e $VR/serve/www/alpine/3.24.4 ] &&
    [ -d $VR/live ] && [ ! -e $VR/dl/alpine/3.24.4 ] && [ ! -e $VR/serve/www/ubuntu/20.04.1 ] &&
    [ -f $VR/serve/versions.old/ubuntu-26.04.0.conf ] && [ -d $VR/serve/www/ubuntu/26.04.0 ] &&
    [ -d $VR/dl/ubuntu/26.04.1 ] && [ -f $VR/dl/iso/alpine-nb-test.tar.gz ] &&
    pass "clean -y removes what it listed, and only that" || fail "clean -y: exit $st: $out"
expect "clean -y: says which version went" "removed:    Alpine 3.24.4" "$out"
[ ! -e $VR/dl/iso/x.iso.part ] && [ ! -e $NB_TMPDIR/netboot-init.old ] && [ -f $VR/dl/iso/y.iso.part ] &&
    [ -d $NB_TMPDIR/netboot-init.new ] && [ -d $NB_TMPDIR/other.old ] &&
    pass "clean -y: what stopped runs left goes; what runs now stays" ||
    fail "clean -y: $(ls $VR/dl/iso $NB_TMPDIR)"
[ ! -e $VR/serve/.lock ] && pass "clean -y: no lock is left" || fail "clean -y left $VR/serve/.lock"
out=$(VN clean -n)
expect "clean: then nothing old" "Nothing old to remove." "$out"
rm -r $VR/dl/iso/y.iso.part $NB_TMPDIR/netboot-init.new $NB_TMPDIR/other.old $VR/dl/ubuntu
# An OS that netboot does not serve: its downloads go
rm $VR/serve/versions/alpine-3.25.0.conf
out=$(VN clean -n)
expect "clean: Alpine's images, as Alpine is not served" "$VR/dl/iso/alpine-nb-test.tar.gz" "$out"
vserve

print "== render"
mkdir $T/share && cp -R $R/share/. $T/share/
print 'x @NO_SUCH_VALUE@' > $T/share/ipxe/boot.ipxe.in
refuse "a placeholder with no value stops the build" "no value for @NO_SUCH_VALUE@" \
    env NB_SHARE=$T/share $N -r $ROOT build $T/r2

print "== fetch: iPXE from the share folder"
# A new server has no ROOT/dl/ipxe, and iPXE was built on another machine:
# fetch copies the built files that come with netboot (ipxe/bin/COMMIT,
# which come in the share folder) and checks their SHA256. fetch
# needs root, so its fetch_ipxe runs alone here.
fn=$(awk '/^(ipxe_pinned|fetch_ipxe)\(\) \{/ { on = 1 } on { print } on && /^}/ { on = 0 }' $N)
case $fn in
*'ipxe_pinned() {'*'fetch_ipxe() {'*) pass "found ipxe_pinned and fetch_ipxe in netboot" ;;
*) fail "no ipxe_pinned or fetch_ipxe in netboot" ;;
esac
ipxe_fetch() {	# ipxe_fetch DL SHARE: run fetch_ipxe
	( say() { print -r -- "$*"; }; die() { print -r -- "die: $*"; exit 1; }
	  DL=$1 SHARE=$2; eval "$fn"; fetch_ipxe ) 2>&1
}
out=$(ipxe_fetch $T/fresh-dl $R/share); st=$?
[ $st = 0 ] && expect "fetch: copies iPXE from the share folder" \
    "copied:     from $R/share/ipxe/bin/$NB_IPXE_COMMIT" "$out" || fail "fetch_ipxe: exit $st: $out"
expect "fetch: and checks its SHA256" "checked:    undionly.kpxe, snponly.efi (SHA256)" "$out"
cmp -s $T/fresh-dl/ipxe/$NB_IPXE_COMMIT/snponly.efi $R/share/ipxe/bin/$NB_IPXE_COMMIT/snponly.efi &&
    pass "fetch: the copy is the built file" || fail "fetch: snponly.efi differs"
out=$(ipxe_fetch $T/fresh-dl $R/share)
case $out in
*copied*) fail "fetch copied iPXE again" ;;
*) expect "fetch: a second run only checks" "checked:" "$out" ;;
esac
# The files in the repository are the ones versions.conf pins
mkdir -p $T/bad-share/ipxe/bin && cp -R $R/share/ipxe/bin/$NB_IPXE_COMMIT $T/bad-share/ipxe/bin/
print x >> $T/bad-share/ipxe/bin/$NB_IPXE_COMMIT/undionly.kpxe
out=$(ipxe_fetch $T/bad-dl $T/bad-share); st=$?
[ $st != 0 ] && expect "fetch: refuses iPXE files that are not the pinned ones" "differs from versions.conf" "$out" ||
    fail "fetch took a changed undionly.kpxe: $out"
# 4.0.0: iPXE built again at the same commit has the same folder in
# ROOT/dl. fetch replaces a copy there that is not the pinned one, with a
# new file: a folder that has a hard link to the old file keeps it
mkdir -p $T/old-dl/ipxe/$NB_IPXE_COMMIT $T/old-folder
print old-bios > $T/old-dl/ipxe/$NB_IPXE_COMMIT/undionly.kpxe
cp $R/share/ipxe/bin/$NB_IPXE_COMMIT/snponly.efi $T/old-dl/ipxe/$NB_IPXE_COMMIT/
ln $T/old-dl/ipxe/$NB_IPXE_COMMIT/undionly.kpxe $T/old-folder/undionly.kpxe
out=$(ipxe_fetch $T/old-dl $R/share); st=$?
[ $st = 0 ] && expect "fetch: replaces an iPXE file in dl that is not the pinned one" \
    "replaced:   from $R/share/ipxe/bin/$NB_IPXE_COMMIT" "$out" || fail "fetch_ipxe: exit $st: $out"
expect "fetch: and checks the new copy" "checked:    undionly.kpxe, snponly.efi (SHA256)" "$out"
cmp -s $T/old-dl/ipxe/$NB_IPXE_COMMIT/undionly.kpxe $R/share/ipxe/bin/$NB_IPXE_COMMIT/undionly.kpxe &&
    pass "fetch: the new copy is the built file" || fail "fetch: undionly.kpxe was not replaced"
[ "$(cat $T/old-folder/undionly.kpxe)" = old-bios ] &&
    pass "fetch: a folder's hard link keeps the old file" || fail "fetch: changed the old file in place"
# A wrong copy in dl stays when the share folder's is wrong too
mkdir -p $T/old-dl2/ipxe/$NB_IPXE_COMMIT
print old-bios > $T/old-dl2/ipxe/$NB_IPXE_COMMIT/undionly.kpxe
print old-uefi > $T/old-dl2/ipxe/$NB_IPXE_COMMIT/snponly.efi
out=$(ipxe_fetch $T/old-dl2 $T/bad-share); st=$?
[ $st != 0 ] && expect "fetch: does not replace with a share copy that is not pinned" "differs from versions.conf" "$out" ||
    fail "fetch took a changed undionly.kpxe: $out"
[ "$(cat $T/old-dl2/ipxe/$NB_IPXE_COMMIT/undionly.kpxe)" = old-bios ] &&
    pass "fetch: then keeps the copy in dl" || fail "fetch: removed the copy in dl"
out=$(ipxe_fetch $T/none-dl $T/nowhere); st=$?
[ $st != 0 ] && expect "fetch: says where to build missing iPXE files" "build them with ipxe-build/build.sh" "$out" ||
    fail "fetch without iPXE files: $out"
[ "$(sha256 -q $R/share/ipxe/bin/$NB_IPXE_COMMIT/undionly.kpxe)" = "$NB_IPXE_BIOS_SHA256" ] &&
    [ "$(sha256 -q $R/share/ipxe/bin/$NB_IPXE_COMMIT/snponly.efi)" = "$NB_IPXE_UEFI_SHA256" ] &&
    pass "the repository's iPXE files are the ones versions.conf pins" || fail "ipxe/bin differs from versions.conf"
# 3.8.0: OpenWrt's fetch writes IMAGE.raw, "SIZE SHA256" of the image
# unpacked, which the start script checks the disk against. Alone here,
# with stand-ins for the download
ow_fetch() {	# ow_fetch DL: run openwrt_fetch; the images come from $T/owsrc
	( say() { print -r -- "$*"; }; die() { print -r -- "die: $*"; exit 1; }
	  heading() { :; }; stage() { :; }; fetched() { return 1; }
	  mark() { print -r -- "$2" > "$1/.fetched"; }
	  get() { mkdir -p "$(dirname "$2")"; cp "$T/owsrc/${1##*/}" "$2"; }
	  DL=$1 FETCH_TMP=""; . $R/share/os/openwrt.sh
	  NB_OPENWRT_VERSION=25.12.6 NB_OPENWRT_BIOS=b.img.gz NB_OPENWRT_UEFI=u.img.gz
	  NB_OPENWRT_BIOS_URL=https://vendor.test/b.img.gz NB_OPENWRT_UEFI_URL=https://vendor.test/u.img.gz
	  NB_OPENWRT_BIOS_SHA256=1 NB_OPENWRT_UEFI_SHA256=2
	  openwrt_fetch ) 2>&1
}
mkdir -p $T/owsrc
dd if=/dev/urandom of=$T/owsrc/b.raw bs=1024 count=300 2>/dev/null
gzip -c $T/owsrc/b.raw > $T/owsrc/b.img.gz
print uefi | gzip -c > $T/owsrc/u.img.gz
out=$(ow_fetch $T/owdl); st=$?
[ $st = 0 ] && expect "OpenWrt fetch: checks that the images unpack" "checked:    the BIOS and UEFI images unpack" "$out" ||
    fail "openwrt_fetch: exit $st: $out"
[ "$(cat $T/owdl/openwrt/25.12.6/b.img.gz.raw 2>&1)" = "307200 $(sha256 -q $T/owsrc/b.raw)" ] &&
    pass "OpenWrt fetch: IMAGE.raw, the size and SHA256 unpacked" ||
    fail "OpenWrt fetch: b.img.gz.raw: $(cat $T/owdl/openwrt/25.12.6/b.img.gz.raw 2>&1)"
[ "$(cat $T/owdl/openwrt/25.12.6/u.img.gz.raw 2>&1)" = "5 $(print uefi | sha256)" ] &&
    pass "OpenWrt fetch: the UEFI image's too" || fail "OpenWrt fetch: u.img.gz.raw: $(cat $T/owdl/openwrt/25.12.6/u.img.gz.raw 2>&1)"
cmp -s $T/owdl/iso/b.img.gz $T/owdl/openwrt/25.12.6/b.img.gz && pass "OpenWrt fetch: the image in dl/iso and its version's folder" ||
    fail "OpenWrt fetch: $(ls -R $T/owdl)"
print "not gzip" > $T/owsrc/u.img.gz
out=$(ow_fetch $T/owdl2); st=$?
[ $st != 0 ] && expect "OpenWrt fetch: an image that does not unpack" "die: u.img.gz: gzip cannot unpack it" "$out" ||
    fail "openwrt_fetch, bad image: exit $st: $out"
[ ! -e $T/owdl2/openwrt/25.12.6 ] && [ -z "$(ls -d $T/owdl2/tmp.* 2>/dev/null)" ] &&
    pass "OpenWrt fetch: a bad image leaves no folder" || fail "OpenWrt fetch, bad image: $(ls -R $T/owdl2)"
rm -rf $T/owsrc $T/owdl $T/owdl2

print "== add and forget"
# A host in one step (Phase 9): the real dhcptool on a copy of the test
# dhcpd.conf; stand-ins log dhcpd -n, rcctl and unboundtool; the stand-in
# tcpdump prints a network boot's DHCP request as VM 9101's looked
# (2026-12-01), with T93 (the firmware) from $ARCH.
A=$T/add
mkdir -p $A/bin
for c in dhcpd rcctl unboundtool; do
	printf '#!/bin/sh\necho "%s $*" >> %s/log\n' $c $A > $A/bin/$c
done
printf '#!/bin/sh\n[ "$DMAC" = none ] && exec sleep 30\nsleep 1\necho "13:27:09.709164 $DMAC ff:ff:ff:ff:ff:ff 0800 439: 0.0.0.0.68 > 255.255.255.255.67: [udp sum ok]  xid:0x36c7a90c secs:4 vend-rfc1048 DHCP:DISCOVER MSZ:1472 T93:$ARCH T94:1.2.1 VC:80.88.69.67.108"\nexec sleep 30\n' > $A/bin/tcpdump
chmod 755 $A/bin/*
cp $T/dhcpd.conf $A/dhcpd.conf
ln -s $P $ROOT/serve
ARCH=0.7 DMAC=52:54:00:aa:bb:04	# what the stand-in tcpdump reports
NA() {
	env NB_DHCPD=$A/bin/dhcpd NB_RCCTL=$A/bin/rcctl NB_UNBOUNDTOOL=$A/bin/unboundtool \
	    NB_TCPDUMP=$A/bin/tcpdump NB_DETECT_SECONDS=8 ARCH=$ARCH DMAC=$DMAC \
	    $N -r $ROOT -c $A/dhcpd.conf "$@"
}
hostline() { dhcptool hosts -b -f $A/dhcpd.conf | awk -v n="$1" '$1 == n'; }
rec() { sed -n "s/^$2=//p" $ROOT/hosts/$1; }

: > $A/log
out=$(NA add -y -n lab1 -m 52:54:00:AA:BB:01 -f uefi -o ubuntu -A no 2>&1); st=$?
[ $st = 0 ] && pass "add -y: a new Ubuntu host" || fail "add -y: exit $st: $out"
expect "add: dhcpd.conf has it, with the UEFI boot file" "lab1" "$(hostline lab1)"
expect "add: the boot file for Linux on UEFI" "uefi/auto_install" "$(hostline lab1)"
expect "add: the MAC in lower case" "52:54:00:aa:bb:01" "$(hostline lab1)"
# The boot server comes from netboot.conf, not from this machine's
# interfaces: the test machine has no address on 192.168.10.0/24 (4.0.0)
[ "$(hostline lab1 | awk '{ print $NF }')" = 192.168.10.1 ] &&
    pass "add: the boot server that netboot.conf names" || fail "add: boot server: $(hostline lab1)"
[ "$(stat -f %OLp $ROOT/hosts/lab1 2>&1)" = 600 ] && pass "add: the record is for root only (600)" ||
    fail "add: record mode $(stat -f %OLp $ROOT/hosts/lab1 2>&1)"
[ "$(rec lab1 os) $(rec lab1 disk) $(rec lab1 erase) $(rec lab1 firmware)" = "ubuntu auto quick uefi" ] &&
    pass "add: the defaults: the first internal disk, quick erase (3.7.0)" || fail "add: record: $(cat $ROOT/hosts/lab1)"
[ "$(rec lab1 proxy)" = http://192.168.10.1:3128 ] && pass "add: the server's Squid by default" ||
    fail "add: proxy: $(rec lab1 proxy)"
# The key itself: its file's name went into the record once, and the
# answer files had no key (cloud-init schema on an Ubuntu host, Phase 9)
[ "$(rec lab1 key)" = "$(sed -n 1p $KEYF)" ] &&
    pass "add: the record has the user's key" || fail "add: record key: $(rec lab1 key)"
[ "$(rec lab1 ubuntu_source)" = ubuntu-server-minimal ] && [ -z "$(rec lab1 password)" ] &&
    [ "$(rec lab1 user)" = alice ] && pass "add: Ubuntu minimized, key only, netboot.conf's user" ||
    fail "add: record: $(cat $ROOT/hosts/lab1)"
expect "add: tests dhcpd.conf" "dhcpd -n -c $A/dhcpd.conf" "$(cat $A/log)"
expect "add: restarts dhcpd itself" "rcctl restart dhcpd" "$(cat $A/log)"
expect "add: gives unbound the hosts" "unboundtool import -y" "$(cat $A/log)"
expect "add: reloads unbound" "rcctl reload unbound" "$(cat $A/log)"
out=$(NA hosts 2>&1)
keep "$out"
print -r -- "$out" | grep -qE "^lab1 +Ubuntu $NB_UBUNTU_VERSION +[0-9.]+ +-\$" &&
    pass "hosts: the record, its OS and address, no install" || fail "hosts: no row for lab1: $out"
# 2.11.0: install says what goes, before it asks
out=$(NA -n install lab1 2>&1)
keep "$out"
expect "install -n: what it installs" "Install Ubuntu $NB_UBUNTU_VERSION on lab1 at its next netboot:" "$out"
expect "install -n: what it erases" "  erases:    the first internal disk (the parts that hold old data: quick erase)" "$out"
expect "install -n: the user and the key" "  installs:  Ubuntu $NB_UBUNTU_VERSION, user alice (SSH key)" "$out"
expect "install -n: the host" "  host:      52:54:00:aa:bb:01, " "$out"
refuse "install: no terminal, no -y" "give -y to install lab1 without a question" NA install lab1 < /dev/null
out=$(print lab2 | NB_ASSUME_TTY=1 NA install lab1 2>&1); st=$?
[ $st = 1 ] && expect "install: another name changes nothing" "\"lab2\" is not lab1: nothing changed" "$out" ||
    fail "install, wrong name: exit $st: $out"
[ ! -e $P/.armed/lab1 ] && pass "install: after another name, lab1 does not wait" || fail "install armed lab1 after a wrong name"
out=$(print lab1 | NB_ASSUME_TTY=1 NA install lab1 2>&1); st=$?
[ $st = 0 ] && expect "install: the host's name goes ahead" "Type lab1 to go ahead: lab1 waits to install" "$out" ||
    fail "install, its name: exit $st: $out"
NA cancel lab1 > /dev/null
out=$(NA arm -y lab1 2>&1)
expect "arm (the old name) from the record" "lab1 waits to install Ubuntu $NB_UBUNTU_VERSION, at its next netboot." "$out"
expect "install: the next step" "Next: start lab1 from the network (often F12),
      or start it from here: doas netboot wake lab1
      Then follow its install: netboot watch lab1" "$out"
expect "install: cancelled after 24 hours" "If it has not started within 24 hours, the install is cancelled." "$out"
grep -q '^armed_at=[0-9]*$' $P/.armed/lab1 && pass "install: the time of the install, for reap" ||
    fail "install: no armed_at in $P/.armed/lab1"
f=$P/www/ubuntu/hosts/52-54-00-aa-bb-01/user-data
expect "record: user-data with the proxy" "  proxy: http://192.168.10.1:3128" "$(cat $f)"
expect "record: user-data with the user's key" "          - $(sed -n 1p $KEYF)" "$(cat $f)"
expect "record: user-data, Ubuntu minimized" "id: ubuntu-server-minimal" "$(cat $f)"
expect "record: user-data takes the disk from erase.sh" "path: /dev/auto" "$(cat $f)"
expect "record: erase.sh finds the first internal disk" "name=auto" "$(cat $P/www/hosts/52-54-00-aa-bb-01.erase.sh)"
# Armed with the proxy: the server's Squid is this server too. check said
# "names another server: 192.168.10.1:3128" (oel9123 on this server, 2026-12-02)
out=$(NA check $P 2>&1)
expect "check passes with a host armed with the proxy" "passes every check" "$out"
cp $f $T/ud.keep
print "    - curl -s http://192.168.10.1:8080/x" >> $f
out=$(NA check $P 2>&1)
expect "check: another port of this server is another server" \
    "names another server: 192.168.10.1:8080" "$out"
cp $T/ud.keep $f
NA disarm lab1 >/dev/null
out=$(NA check $P 2>&1)
expect "the tree passes check after add, arm and disarm" "passes every check" "$out"

# 2.11.0: an install that has not started within NB_INSTALL_HOURS (24) is
# cancelled by reap, so that a reboot days later does not erase the disk
: > $T/nb-empty.log
NA install -y lab1 > /dev/null
at=$(sed -n 's/^armed_at=//p' $P/.armed/lab1)
out=$(export NB_NOW=$((at + 23 * 3600)); NA reap -l $T/nb-empty.log 2>&1)
[ -f $P/.armed/lab1 ] && pass "reap: after 23 hours, the host still waits to install" ||
    fail "reap cancelled after 23 hours: $out"
out=$(export NB_NOW=$((at + 25 * 3600)) NB_INSTALL_HOURS=0; NA reap -l $T/nb-empty.log 2>&1)
[ -f $P/.armed/lab1 ] && pass "reap: NB_INSTALL_HOURS=0, no limit" || fail "reap cancelled with NB_INSTALL_HOURS=0: $out"
out=$(export NB_NOW=$((at + 25 * 3600)); NA reap -l $T/nb-empty.log 2>&1)
expect "reap: after 25 hours, the install is cancelled" \
    "lab1 no longer waits to install: not started within 24 hours" "$out"
[ ! -f $P/.armed/lab1 ] && pass "reap: the cancelled host's files are gone" || fail "reap left lab1 waiting"
out=$(NA hosts 2>&1)
print -r -- "$out" | grep -qE '^lab1 .* cancelled [0-9]+ [A-Z][a-z][a-z] [0-9:]+$' &&
    pass "hosts: the cancelled install" || fail "hosts after the cancel: $out"
# A host that waits from before 2.11.0 has no armed_at: the time of armed=
NA install -y lab1 > /dev/null
sed -i -e '/^armed_at=/d' -e 's/^armed=.*/armed=2026-01-01-000000/' $P/.armed/lab1
out=$(NA reap -l $T/nb-empty.log 2>&1)
expect "reap: a host from before 2.11.0, by its armed= time" \
    "lab1 no longer waits to install: not started within 24 hours" "$out"

# 2.11.0: wake: a wake-on-LAN frame with arp -W (a stand-in here). 3.9.0:
# on em0, NB_LAN_IF of the site's netboot.conf
printf '#!/bin/sh\necho "arp $*" >> %s/log\n' $A > $A/bin/arp
chmod 755 $A/bin/arp
: > $A/log
out=$(export NB_ARP=$A/bin/arp; NA wake lab1 2>&1); st=$?
[ $st = 0 ] && expect "wake: says what it sent" "Sent a wake-on-LAN frame to lab1 (52:54:00:aa:bb:01) on em0." "$out" ||
    fail "wake lab1: exit $st: $out"
expect "wake: arp -W, the MAC and the LAN's interface" "arp -W 52:54:00:aa:bb:01 em0" "$(cat $A/log)"
out=$(NA -n wake lab1 2>&1)
keep "$out"
expect "wake -n: only says" "would send a wake-on-LAN frame to lab1 (52:54:00:aa:bb:01) on em0" "$out"
refuse "wake: a host that is not in dhcpd.conf" "nosuch is not in $A/dhcpd.conf" NA wake nosuch
: > $A/log
out=$(export NB_ARP=$A/bin/arp; NA install -y -w lab1 2>&1); st=$?
[ $st = 0 ] && [ -f $P/.armed/lab1 ] && expect "install -w: installs and wakes" "Sent a wake-on-LAN frame to lab1" "$out" ||
    fail "install -w lab1: exit $st: $out"
case $out in *"Next: start lab1"*) fail "install -w: says to start it" ;; *) pass "install -w: no start to do" ;; esac
expect "install -w: then follow it (2.13.0)" "Next: follow its install: netboot watch lab1" "$out"
out=$(NA -n cancel lab1 2>&1)
keep "$out"
expect "cancel -n: only says" "would cancel lab1's install" "$out"
NA cancel lab1 > /dev/null
refuse "cancel: a host that does not wait" "lab1 does not wait to install: there is nothing to cancel" NA cancel lab1

print "== install by hand, and the switch last (2.14.0)"
# install -i: the installer with no answer file, which asks its usual
# questions. The host's script is the only file.
out=$(NA -n install -i lab1 2>&1)
keep "$out"
expect "install -i -n: the installer, by hand" \
    "Start the Ubuntu $NB_UBUNTU_VERSION installer on lab1 at its next netboot:" "$out"
case $out in *"erases:"*) fail "install -i -n: says that it erases: $out" ;; *) pass "install -i -n: no erase" ;; esac
out=$(NA install -y -i lab1 2>&1); st=$?
keep "$out"
[ $st = 0 ] && expect "install -i: what comes" \
    "lab1 starts the Ubuntu $NB_UBUNTU_VERSION installer at its next netboot." "$out" ||
    fail "install -i: exit $st: $out"
f=$P/www/hosts/52-54-00-aa-bb-01.ipxe
expect "install -i: the warning says by hand" \
    "echo Ubuntu $NB_UBUNTU_VERSION installer on lab1 (52:54:00:aa:bb:01), by hand." "$(cat $f 2>&1)"
grep -q '^set os-args *$' $f && pass "install -i: no autoinstall, no seed" ||
    fail "install -i: os-args: $(grep os-args $f)"
expect "install -i: the installer's lines" "set dir \${base}/ubuntu/$NB_UBUNTU_VERSION" "$(cat $f)"
[ ! -e $P/www/ubuntu/hosts/52-54-00-aa-bb-01 ] && [ ! -e $P/www/hosts/52-54-00-aa-bb-01.erase.sh ] &&
    pass "install -i: no answer file, no erase script" || fail "install -i: files: $(sed -n 's/^file=//p' $P/.armed/lab1)"
grep -qx hand=1 $P/.armed/lab1 && pass "install -i: the record says by hand" || fail "install -i: record: $(cat $P/.armed/lab1)"
grep -q " lab1 install: Ubuntu $NB_UBUNTU_VERSION (UEFI), by hand\$" $ROOT/history &&
    pass "install -i: the history says by hand" || fail "install -i: history: $(tail -3 $ROOT/history)"
out=$(NA check $P 2>&1)
expect "check passes with a host that waits to install by hand" "passes every check" "$out"
# reap: the script was sent, and netboot's part ends: no answer files,
# no call home to wait for
print "netboot 192.168.10.70 - - [05/Dec/2026:10:00:00 +0300] \"GET /hosts/52-54-00-aa-bb-01.ipxe HTTP/1.1\" 200 900 \"\" \"iPXE/2.0.0\"" > $T/hand.log
out=$(NA reap -l $T/hand.log 2>&1)
expect "reap: an install by hand ends when its script is sent" \
    "lab1 no longer waits to install: its installer started, by hand" "$out"
[ ! -f $P/.armed/lab1 ] && [ ! -e $f ] && pass "reap: its script goes" || fail "reap: lab1 still waits"
grep -q ' lab1 manual: the installer asks its questions on its screen$' $ROOT/history &&
    pass "history: by hand, the last step netboot follows" || fail "history: $(tail -3 $ROOT/history)"
out=$(export NB_CALL_HOURS=0; NA reap -l $T/hand.log 2>&1)
grep -q ' lab1 stalled:' $ROOT/history && fail "reap: an install by hand stalled: $(tail -3 $ROOT/history)" ||
    pass "reap: no call home is awaited from an install by hand"
out=$(NA hosts 2>&1)
keep "$out"
print -r -- "$out" | grep -qE '^lab1 .* by hand [0-9]+ [A-Z][a-z][a-z] [0-9:]+$' &&
    pass "hosts: the install by hand" || fail "hosts after an install by hand: $out"
out=$(NA watch lab1 2>&1)
keep "$out"
expect "watch: an install by hand, from the history" "lab1: its last install, from the history:" "$out"
refuse "install -i: OpenBSD needs none" "OpenBSD needs no -i" \
    $N -r $ROOT -c $T/dhcpd.conf -i $T/inv4 install -y -i -t $P pilot
# Oracle Linux, Alpine and FreeBSD by hand, on a copy of the rehearsal
# tree (FreeBSD's image starts bsdinstall when it finds no answer file)
cp -RP $H $T/hh
for h in nb-oel9-bios:05:oel9/hosts/52-54-00-4e-42-05.ks:inst.text \
    nb-alpine-bios:07:alpine/hosts/52-54-00-4e-42-07.apkovl.tar.gz:modloop-lts \
    nb-freebsd-bios:09:freebsd/hosts/52-54-00-4e-42-09.installerconfig:sanboot \
    nb-openwrt-bios:0d:openwrt/hosts/52-54-00-4e-42-0d.apkovl.tar.gz:modloop-lts; do
	set -- $(print $h | tr : ' ')
	name=$1 m=$2 ans=$3 line=$4
	$N -r $ROOT $REH cancel -t $T/hh $name > /dev/null 2>&1
	out=$($N -r $ROOT $REH install -y -i -t $T/hh $name 2>&1); st=$?
	f=$T/hh/www/hosts/52-54-00-4e-42-$m.ipxe
	[ $st = 0 ] && expect "install -i $name: the installer's lines" "$line" "$(cat $f 2>&1)" ||
	    fail "install -i $name: exit $st: $out"
	grep -q '^set os-args *$' $f && [ ! -e $T/hh/www/$ans ] &&
	    [ ! -e $T/hh/www/hosts/52-54-00-4e-42-$m.erase.sh ] &&
	    pass "install -i $name: no answer file, no erase script" || fail "install -i $name: $(ls -R $T/hh/www/hosts)"
done
# 3.8.0: OpenWrt by hand is Alpine's live system, and the image to write
f=$T/hh/www/hosts/52-54-00-4e-42-0d.ipxe
expect "install -i: OpenWrt, what to do by hand" \
    'isset ${os-args} || echo By hand: log in to Alpine as root, then write ${image} to the disk (gunzip it).' "$(cat $f)"
out=$($N -r $ROOT $REH check $T/hh 2>&1)
expect "check passes with Oracle Linux, Alpine, FreeBSD and OpenWrt by hand" "passes every check" "$out"
rm -rf $T/hh
# The switch last: a file that cannot be written (here user-data, the
# second) leaves no switch, no record and no temporary file
mkdir $T/share2 && cp -R $R/share/. $T/share2/
print 'x @NO_SUCH_VALUE@' >> $T/share2/templates/user-data.in
out=$(export NB_SHARE=$T/share2; NA install -y lab1 2>&1); st=$?
[ $st != 0 ] && expect "install: a file that cannot be written stops it" "nothing changed" "$out" ||
    fail "install with a broken user-data.in: exit $st: $out"
[ ! -e $P/www/hosts/52-54-00-aa-bb-01.ipxe ] && [ ! -e $P/.armed/lab1 ] &&
    pass "install: no switch and no record after a failure" || fail "install: a switch or a record after a failure"
[ -z "$(find $P -name '.new.*')" ] && pass "install: no temporary file after a failure" ||
    fail "install: temporary files left: $(find $P -name '.new.*')"

# A password (as its bcrypt hash), a named disk, no proxy, quick erase
H2=$(print 'Sekret 1' | encrypt -b a)
out=$(NA add -y -n lab2 -m 52:54:00:aa:bb:02 -f bios -o oel9 -d sda -e quick -p "$H2" -x no -A yes 2>&1); st=$?
[ $st = 0 ] && expect "add -A yes installs it" "lab2 waits to install Oracle Linux" "$out" || fail "add lab2: exit $st: $out"
expect "add: the boot file for Linux on BIOS" "bios/auto_install" "$(hostline lab2)"
f=$P/www/oel9/hosts/52-54-00-aa-bb-02.ks
expect "record: kickstart with the password hash" "user --name=alice --groups=wheel --iscrypted --password=$H2" "$(cat $f)"
expect "record: kickstart, no proxy" 'if [ -n "" ]; then' "$(cat $f)"
grep -q 'Sekret' $ROOT/hosts/lab2 $f && fail "the password itself is written somewhere" || pass "only the hash is kept"
expect "record: erase.sh quick on sda" "mode=quick
name=sda" "$(cat $P/www/hosts/52-54-00-aa-bb-02.erase.sh)"

# OpenBSD: the proxy goes to its installer, the first disk is its default
out=$(NA add -y -n lab3 -m 52:54:00:aa:bb:03 -f bios -o openbsd -A yes 2>&1); st=$?
[ $st = 0 ] || fail "add lab3: exit $st: $out"
expect "add: OpenBSD's own boot file" "obsd-bios/auto_install" "$(hostline lab3)"
a3=$(hostline lab3 | awk '{ print $2 }')
f=$P/www/obsd-bios/52:54:00:aa:bb:03-install.conf
expect "record: install.conf with the proxy" "HTTP proxy URL = http://192.168.10.1:3128" "$(cat $f)"
expect "record: install.conf, no password" "Password for user alice = *************" "$(cat $f)"
grep -q '^Which disk is the root disk' $f && fail "install.conf names a disk for auto" ||
    pass "record: install.conf leaves the disk to the installer (the first one)"
[ -f $P/tftp/$a3/etc/boot.conf ] && pass "add: OpenBSD armed by its fixed address $a3" || fail "no boot.conf for $a3"

# Alpine with a password and the proxy
out=$(NA add -y -n lab5 -m 52:54:00:aa:bb:05 -f uefi -o alpine -p "$H2" -A yes 2>&1); st=$?
[ $st = 0 ] || fail "add lab5: exit $st: $out"
rm -rf $A/ovl; mkdir $A/ovl && (cd $A/ovl && tar -xzf $P/www/alpine/hosts/52-54-00-aa-bb-05.apkovl.tar.gz)
st5=$(cat $A/ovl/etc/local.d/netboot-install.start)
expect "record: Alpine, the password hash" "pw='$H2'" "$st5"
expect "record: Alpine, doas keeps the proxy" "proxy='http://192.168.10.1:3128'" "$st5"
expect "record: Alpine, the HTTP mirror for Squid" "http://dl-cdn.alpinelinux.org/alpine/v${NB_ALPINE_VERSION%.*}/main" "$st5"
expect "record: Alpine, the proxy for the install" 'PROXYOPTS="http://192.168.10.1:3128"' "$(cat $A/ovl/etc/netboot/answers)"
out=$(NA check $P 2>&1)
expect "check passes with OpenBSD and Alpine armed with the proxy" "passes every check" "$out"

# Ubuntu standard, with a password and a named disk, without the proxy
out=$(NA add -y -n lab10 -m 52:54:00:aa:bb:10 -f uefi -o ubuntu -s standard -d nvme0n1 -p "$H2" -x no -A yes 2>&1); st=$?
[ $st = 0 ] || fail "add lab10: exit $st: $out"
f=$P/www/ubuntu/hosts/52-54-00-aa-bb-10/user-data
expect "record: user-data, Ubuntu standard" "id: ubuntu-server" "$(cat $f)"
expect "record: user-data with the password hash" "        lock_passwd: false
        passwd: \"$H2\"" "$(cat $f)"
expect "record: user-data on the named disk" "path: /dev/nvme0n1" "$(cat $f)"
expect "record: user-data, no proxy" "# no package proxy" "$(cat $f)"
# 3.3.0: FreeBSD with a password and the proxy, on the first disk (auto)
out=$(NA add -y -n lab11 -m 52:54:00:aa:bb:11 -f bios -o freebsd -p "$H2" -A yes 2>&1); st=$?
[ $st = 0 ] || fail "add lab11: exit $st: $out"
[ "$(rec lab11 os)" = freebsd ] && pass "add: a FreeBSD host" || fail "add lab11 record: $(cat $ROOT/hosts/lab11 2>&1)"
f=$P/www/freebsd/hosts/52-54-00-aa-bb-11.installerconfig
expect "record: FreeBSD, the password hash" "echo '$H2' | pw usermod -n alice -H 0" "$(cat $f 2>&1)"
expect "record: FreeBSD, packages through the proxy" \
    "export HTTP_PROXY=http://192.168.10.1:3128 HTTPS_PROXY=http://192.168.10.1:3128" "$(cat $f 2>&1)"
grep -qx 'name=' $P/www/hosts/52-54-00-aa-bb-11.erase.sh && pass "record: FreeBSD's erase finds the first disk" ||
    fail "record: FreeBSD's erase.sh: $(grep '^name=' $P/www/hosts/52-54-00-aa-bb-11.erase.sh 2>&1)"
sh -n $f && pass "record: FreeBSD's answer file, sh -n" || fail "record: FreeBSD's answer file: syntax"
out=$(NA check $P 2>&1)
expect "check passes with a FreeBSD host armed" "passes every check" "$out"
# 3.6.0: Proxmox VE needs the disk's name and a password; its installer
# erases the disk itself (quick)
PX="-n lab12 -m 52:54:00:aa:bb:12 -f uefi -o proxmox"
refuse "add: Proxmox VE needs the disk's name" "Proxmox VE needs the disk's name" \
    NA add -y $PX -p "$H2" -A no
refuse "add: Proxmox VE needs a password, not none" "Proxmox VE needs a password" \
    NA add -y $PX -d sda -p none -A no
refuse "add -y: Proxmox VE needs the password's hash" "give its hash with -p" \
    NA add -y $PX -d sda -A no
refuse "add: Proxmox VE has no full erase" "Proxmox VE has only a quick erase" \
    NA add -y $PX -d sda -p "$H2" -e full -A no
[ -z "$(hostline lab12)" ] && [ ! -e $ROOT/hosts/lab12 ] &&
    pass "add: a refused Proxmox VE host changes nothing" || fail "add: lab12 after refusals: $(hostline lab12)"
# Asked: Enter is no password; end of input stops add
out=$(printf '\n\n\npw1\npw1\nn\n' | NA add $PX -a auto -d sda -x yes -U no -A no 2>&1)
expect "add: Proxmox VE asks again for a password" "Proxmox VE needs a password: type one" "$out"
expect "add: then it goes on" "Nothing has changed." "$out"
# Asked for the disk: Enter, auto or a wrong name asks again (3.6.1: Enter
# stopped add with "give -d sda or another", the message for options)
out=$(printf '\nauto\nsd/a\nsda\n\n\npw1\npw1\nn\n' | NA add $PX -a auto -x yes -U no -A no 2>&1); st=$?
[ $st = 0 ] && pass "add: Proxmox VE's disk question, Enter does not stop add" ||
    fail "add: Proxmox VE's disk question: exit $st: $out"
[ "$(print -r -- "$out" | grep -c "Proxmox VE needs the disk's name: type one, such as sda")" = 2 ] &&
    pass "add: Proxmox VE asks again for the disk's name, after Enter and auto" ||
    fail "add: Proxmox VE's disk question again: $out"
expect "add: a wrong disk name, asked again" 'disk: "sd/a" is not a disk name' "$out"
expect "add: then the named disk" "Proxmox VE $NB_PROXMOX_VERSION on sda, quick erase" "$out"
expect "add: the disk question, then it goes on" "Nothing has changed." "$out"
expect "add: Proxmox VE's disk question, its words (3.6.3)" \
    "The disk to wipe, such as sda, nvme0n1 or vda (Linux's name): " "$out"
case $out in *"give -d"*) fail "add: Proxmox VE's disk question gives the options' message: $out" ;;
*) pass "add: Proxmox VE's disk question does not talk of -d" ;; esac
noinput() { printf '\n\n' | NA add $PX -a auto -d sda -x yes -U no -A no; }
refuse "add: Proxmox VE, no password at the end of input" "Proxmox VE needs a password" \
    noinput
out=$(NA add -y $PX -d sda -p "$H2" -U yes -A yes 2>&1); st=$?
[ $st = 0 ] || fail "add lab12: exit $st: $out"
expect "add: Proxmox VE, a quick erase of the named disk" "Proxmox VE $NB_PROXMOX_VERSION on sda, quick erase" "$out"
expect "add: Proxmox VE's root has the same password and key" "root: the same password and key" "$out"
expect "add: Proxmox VE's updates come at its first boot" "all, at its first boot" "$out"
[ "$(rec lab12 os) $(rec lab12 disk) $(rec lab12 erase)" = "proxmox sda quick" ] &&
    pass "add: the Proxmox VE record" || fail "add lab12 record: $(cat $ROOT/hosts/lab12 2>&1)"
# 3.6.3: the record names the version (each is a release); a record of
# 3.6.0 to 3.6.2 names the major only, 9, and gets the newest 9.x
[ "$(rec lab12 version)" = "$NB_PROXMOX_VERSION" ] && pass "add: Proxmox VE's record names its version" ||
    fail "add lab12: version=$(rec lab12 version)"
# (lab12 waits to install, and hosts reads that: a copy that does not)
sed "s/^version=.*/version=${NB_PROXMOX_VERSION%%.*}/" $ROOT/hosts/lab12 > $ROOT/hosts/lab99
print -r -- "$(NA hosts 2>&1)" | grep -qE "^lab99 +Proxmox VE $NB_PROXMOX_VERSION " &&
    pass "hosts: a Proxmox VE record of 3.6.0 (version=9) is the newest 9.x" ||
    fail "hosts: a record with version=9: $(NA hosts 2>&1 | grep lab99)"
rm $ROOT/hosts/lab99
P12=$P/cgi/proxmox/hosts/52-54-00-aa-bb-12.toml
expect "record: Proxmox VE, root's hash is the user's" "root-password-hashed = '$H2'" "$(cat $P12 2>&1)"
expect "record: Proxmox VE, the named disk" 'disk-list = ["sda"]' "$(cat $P12 2>&1)"
expect "record: Proxmox VE, the server's first-boot script" \
    'url = "http://192.168.10.1/proxmox/hosts/52-54-00-aa-bb-12.firstboot.sh"' "$(cat $P12 2>&1)"
F12=$P/www/proxmox/hosts/52-54-00-aa-bb-12.firstboot.sh
sh -n $F12 && pass "record: Proxmox VE's first-boot script, sh -n" || fail "record: Proxmox VE's first-boot script: syntax"
# The first-boot script, run on a copy, with stand-ins for the commands
# that change the system or use the network
FB=$T/pfb
fbrun() {	# fbrun: run $F12 in $FB; FAILUP=1: the update fails;
	# PVEDOWN=1: /etc/pve never comes online
	rm -rf $FB
	mkdir -p $FB/bin $FB/etc/apt/sources.list.d $FB/etc/apt/apt.conf.d \
	    $FB/var/lib/proxmox-first-boot $FB/root $FB/home/alice/.ssh
	printf 'Types: deb\nURIs: https://enterprise.proxmox.com/debian/pve\nSuites: trixie\nComponents: pve-enterprise\n' \
	    > $FB/etc/apt/sources.list.d/pve-enterprise.sources
	printf 'Types: deb\nURIs: https://enterprise.proxmox.com/debian/ceph-squid\nSuites: trixie\nComponents: enterprise\nEnabled: yes\n' \
	    > $FB/etc/apt/sources.list.d/ceph.sources
	: > $FB/var/lib/proxmox-first-boot/proxmox-first-boot
	for c in useradd usermod install chown curl sleep; do
		printf '#!/bin/sh\necho "%s $*" >> %s/log\n' $c $FB > $FB/bin/$c
	done
	# As on the rehearsal's host: Proxmox's file system, /etc/pve (its
	# priv folder), comes online a little after the script starts, and
	# pveum fails before it (3.6.0)
	cat > $FB/bin/systemctl <<-EOF
	#!/bin/sh
	echo "systemctl \$*" >> $FB/log
	case "\$*" in
	*is-active*)
	    [ -z "\$PVEDOWN" ] || exit 3
	    [ -f $FB/pve-asked ] || { : > $FB/pve-asked; exit 3; }
	    mkdir -p $FB/etc/pve/priv ;;
	esac
	EOF
	cat > $FB/bin/pveum <<-EOF
	#!/bin/sh
	if [ ! -d $FB/etc/pve/priv ]; then
	    echo "pveum offline: \$*" >> $FB/log
	    exit 255
	fi
	echo "pveum \$*" >> $FB/log
	EOF
	printf '#!/bin/sh\necho "apt-get $*" >> %s/log\ncase "$*" in *dist-upgrade*) [ -z "$FAILUP" ] ;; esac\n' $FB > $FB/bin/apt-get
	chmod 755 $FB/bin/*
	sed "s#/etc/#$FB/etc/#g; s#/root/#$FB/root/#g; s#/var/lib/#$FB/var/lib/#g; s#'/home/#'$FB/home/#g" \
	    $F12 > $FB/run.sh
	env PATH=$FB/bin:$PATH FAILUP=${FAILUP:-} PVEDOWN=${PVEDOWN:-} sh $FB/run.sh
}
fbrun
expect "first boot: the user's hash" "usermod -p $H2 alice" "$(cat $FB/log)"
expect "first boot: the web page's user" "pveum user add alice@pam" "$(cat $FB/log)"
expect "first boot: the web page's role" \
    "pveum acl modify / --users alice@pam --roles Administrator" "$(cat $FB/log)"
grep -q 'pveum offline' $FB/log && fail "first boot: pveum ran before /etc/pve was online: $(grep 'pveum' $FB/log)" ||
    pass "first boot: pveum waits for /etc/pve"
[ "$(cat $FB/home/alice/.ssh/authorized_keys)" = "$(sed -n 1p $KEYF)" ] &&
    pass "first boot: the user's key" || fail "first boot: authorized_keys: $(cat $FB/home/alice/.ssh/authorized_keys)"
[ "$(cat $FB/etc/sudoers.d/alice)" = "alice ALL=(ALL) NOPASSWD: ALL" ] &&
    pass "first boot: sudo with no password" || fail "first boot: sudoers: $(cat $FB/etc/sudoers.d/alice 2>&1)"
[ "$(cat $FB/etc/ssh/sshd_config.d/netboot.conf)" = "# written by netboot
PermitRootLogin prohibit-password" ] && pass "first boot: sshd, root by key; a password, so password login" ||
    fail "first boot: sshd: $(cat $FB/etc/ssh/sshd_config.d/netboot.conf 2>&1)"
grep -qx 'Enabled: no' $FB/etc/apt/sources.list.d/pve-enterprise.sources &&
    grep -qx 'Enabled: no' $FB/etc/apt/sources.list.d/ceph.sources &&
    ! grep -q 'Enabled: yes' $FB/etc/apt/sources.list.d/ceph.sources &&
    pass "first boot: the enterprise repositories are off" ||
    fail "first boot: $(cat $FB/etc/apt/sources.list.d/*enterprise* $FB/etc/apt/sources.list.d/ceph.sources)"
expect "first boot: the no-subscription repository" "Components: pve-no-subscription" \
    "$(cat $FB/etc/apt/sources.list.d/proxmox.sources 2>&1)"
[ "$(cat $FB/etc/apt/apt.conf.d/80netboot-proxy 2>&1)" = 'Acquire::http::Proxy "http://192.168.10.1:3128";' ] &&
    pass "first boot: apt through the server's Squid" || fail "first boot: proxy: $(cat $FB/etc/apt/apt.conf.d/80netboot-proxy 2>&1)"
expect "first boot: the update, all the packages" \
    "apt-get -q -y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold dist-upgrade" "$(cat $FB/log)"
[ "$(tail -2 $FB/log)" = "curl -fsS -m 10 --noproxy * -o /dev/null http://192.168.10.1/updated?lab12
curl -fsS -m 10 --noproxy * -o /dev/null http://192.168.10.1/done?lab12" ] &&
    pass "first boot: it says updated, then done, last" || fail "first boot: its end: $(tail -3 $FB/log)"
[ ! -e $FB/var/lib/proxmox-first-boot/proxmox-first-boot ] && pass "first boot: its copy, with the hash, goes" ||
    fail "first boot: its copy is still there"
grep -qF "$H2" $FB/root/netboot-firstboot.log && fail "first boot: the hash is in its log" ||
    pass "first boot: the hash is not in its log"
FAILUP=1 fbrun
expect "first boot: a failed update, said to this server" "http://192.168.10.1/update-failed?lab12" "$(cat $FB/log)"
[ "$(tail -1 $FB/log)" = "curl -fsS -m 10 --noproxy * -o /dev/null http://192.168.10.1/done?lab12" ] &&
    pass "first boot: a failed update, then done all the same" || fail "first boot, failed update: $(tail -2 $FB/log)"
PVEDOWN=1 fbrun
expect "first boot: /etc/pve never online, said in its log" \
    "etc/pve is not online after 2 minutes: no user for the web page" "$(cat $FB/root/netboot-firstboot.log 2>&1)"
[ "$(grep -c '^sleep 2$' $FB/log)" = 60 ] && pass "first boot: it waits 2 minutes for /etc/pve" ||
    fail "first boot: waits for /etc/pve: $(grep -c '^sleep' $FB/log) sleeps"
[ "$(tail -1 $FB/log)" = "curl -fsS -m 10 --noproxy * -o /dev/null http://192.168.10.1/done?lab12" ] &&
    pass "first boot: /etc/pve never online, then done all the same" || fail "first boot, /etc/pve down: $(tail -2 $FB/log)"
out=$(NA check $P 2>&1)
expect "check passes with a Proxmox VE host armed" "passes every check" "$out"
# 3.8.0: OpenWrt has root only, needs a password (LuCI has no key login),
# and updates by a new image only (D44, D45)
OW="-n lab21 -m 52:54:00:aa:bb:21 -f bios -o openwrt"
refuse "add: OpenWrt needs a password, not none" "OpenWrt needs a password" \
    NA add -y $OW -p none -A no
refuse "add -y: OpenWrt needs the password's hash" "give its hash with -p" \
    NA add -y $OW -A no
refuse "add: OpenWrt has root only" "OpenWrt has the user root only, not alice" \
    NA add -y $OW -p "$H2" -u alice -A no
refuse "add: OpenWrt, no -U yes" "-U yes: OpenWrt updates by a new image: install the host again" \
    NA add -y $OW -p "$H2" -U yes -A no
refuse "add: OpenWrt, -U is yes or no" 'update: yes or no, not "maybe"' \
    NA add -y $OW -p "$H2" -U maybe -A no
[ -z "$(hostline lab21)" ] && [ ! -e $ROOT/hosts/lab21 ] &&
    pass "add: a refused OpenWrt host changes nothing" || fail "add: lab21 after refusals: $(hostline lab21)"
# Asked: the password is root's, and no question for the user or updates
out=$(printf '\n\n\n\npw1\npw1\nn\n\n' | NA add $OW -a auto -x yes -A no 2>&1)
expect "add: OpenWrt asks for root's password" "Password for root: " "$out"
case $out in *"User ["*|*"Update "*) fail "add: OpenWrt asks for a user or updates: $out" ;;
*) pass "add: OpenWrt asks no user and no updates" ;; esac
expect "add: OpenWrt, then it goes on" "Nothing has changed." "$out"
out=$(NA add -y $OW -p "$H2" -u root -U no -A yes 2>&1); st=$?
[ $st = 0 ] || fail "add lab21: exit $st: $out"
expect "add: OpenWrt, root's password and key" \
    "user root, password and key, root only: the password for the web page, the key for SSH" "$out"
expect "add: OpenWrt, no updates" "updates:  none" "$out"
[ "$(rec lab21 os) $(rec lab21 user) $(rec lab21 update)" = "openwrt root no" ] &&
    pass "add: the OpenWrt record" || fail "add lab21 record: $(cat $ROOT/hosts/lab21 2>&1)"
mkdir -p $T/ow21/cfg && (cd $T/ow21 && tar -xzf $P/www/openwrt/hosts/52-54-00-aa-bb-21.apkovl.tar.gz) &&
    (cd $T/ow21/cfg && tar -xzf ../etc/netboot/sysupgrade.tgz)
expect "record: OpenWrt, root's hash" "sed -i 's|^root:[^:]*:|root:$H2:|' /etc/shadow" \
    "$(cat $T/ow21/cfg/etc/uci-defaults/99-netboot 2>&1)"
[ "$(cat $T/ow21/cfg/etc/profile.d/netboot-proxy.sh 2>&1)" = "# netboot: the server's Squid for apk
export http_proxy=http://192.168.10.1:3128 https_proxy=http://192.168.10.1:3128" ] &&
    pass "record: OpenWrt, apk through the server's Squid" ||
    fail "record: OpenWrt proxy: $(cat $T/ow21/cfg/etc/profile.d/netboot-proxy.sh 2>&1)"
rm -rf $T/ow21
out=$(NA check $P 2>&1)
expect "check passes with an OpenWrt host armed" "passes every check" "$out"
# A stop while refresh makes the ISO (no download): refresh said
# "replaced" for it, and its new mode file stayed in the folder (3.6.0)
mv $D/proxmox/$NB_PROXMOX_VERSION/tree $T/pve-tree
rm $P/www/proxmox/iso/$NB_PROXMOX_VERSION.iso
out=$(NA refresh 2>&1); st=$?
[ $st != 0 ] && expect "refresh: Proxmox VE's ISO needs the download" "download Proxmox VE $NB_PROXMOX_VERSION first" "$out" ||
    fail "refresh without Proxmox VE's tree: exit $st: $out"
case $out in *"replaced:   www/proxmox/iso"*) fail "refresh: says it replaced the ISO that it could not make" ;;
*) pass "refresh: does not say it replaced what it could not make" ;; esac
[ -z "$(find $P -name '.new.*')" ] && pass "refresh: a stop leaves no temporary file" ||
    fail "refresh: temporary files left: $(find $P -name '.new.*')"
mv $T/pve-tree $D/proxmox/$NB_PROXMOX_VERSION/tree
out=$(NA refresh 2>&1)
expect "refresh: makes Proxmox VE's ISO again" "replaced:   www/proxmox/iso/$NB_PROXMOX_VERSION.iso" "$out"
# 3.6.5: with two Proxmox VE versions or more, refresh made each ISO and
# then removed it as the ISO of a version not served (the server, 9.1 to 9.3)
sed "s/$NB_PROXMOX_VERSION/9.1/g" $P/versions/proxmox-$NB_PROXMOX_VERSION.conf > $P/versions/proxmox-9.1.conf
mkdir -p $D/proxmox/9.1
cp -R $D/proxmox/$NB_PROXMOX_VERSION/tree $D/proxmox/9.1/tree
out=$(NA refresh 2>&1); st=$?
[ $st = 0 ] && expect "refresh, two Proxmox VE versions: makes the second ISO" \
    "replaced:   www/proxmox/iso/9.1.iso" "$out" || fail "refresh, two Proxmox VE versions: exit $st: $out"
[ -f $P/www/proxmox/iso/9.1.iso ] && [ -f $P/www/proxmox/iso/$NB_PROXMOX_VERSION.iso ] &&
    pass "refresh, two Proxmox VE versions: both ISOs stay" ||
    fail "refresh, two Proxmox VE versions: ISOs: $(ls $P/www/proxmox/iso 2>&1 | tr '\n' ' ')"
expect "refresh -n, two Proxmox VE versions: nothing to do" "netboot's own files are up to date." \
    "$(NA refresh -n 2>&1)"
rm $P/versions/proxmox-9.1.conf
out=$(NA refresh 2>&1)
[ ! -e $P/www/proxmox/iso/9.1.iso ] && [ ! -e $P/www/proxmox/iso/9.1.mode ] &&
    [ -f $P/www/proxmox/iso/$NB_PROXMOX_VERSION.iso ] &&
    pass "refresh: the ISO of a version not served goes, the other stays" ||
    fail "refresh after 9.1 went: $(ls $P/www/proxmox/iso 2>&1 | tr '\n' ' ')"
rm -r $D/proxmox/9.1
# For the installers' own validators (rehearse/validate.sh on the Proxmox VE node): a
# copy of the tree with these hosts armed (docs/netboot.md, "Check the
# answer files")
NA arm -y lab1 >/dev/null
if [ -n "${NB_TEST_KEEP:-}" ]; then
	cp -R $P/www "$NB_TEST_KEEP"
	# Proxmox VE's answer files (3.6.0), beside www
	mkdir -p "$(dirname "$NB_TEST_KEEP")/cgi"
	cp -R $P/cgi/proxmox "$(dirname "$NB_TEST_KEEP")/cgi/"
fi

# The questions, with the firmware and the MAC detected from the network
: > $A/log
out=$(printf 'lab4\n3\n\n3\n\n\n\n\n\nn\n\ny\n\n' | NA add 2>&1); st=$?
print -r -- "$out" > $T/add-lab4.out
[ $st = 0 ] && expect "add asks, and detects the firmware" "found 52:54:00:aa:bb:04: UEFI" "$out" ||
    fail "add with questions: exit $st: $out"
[ "$(rec lab4 mac) $(rec lab4 firmware) $(rec lab4 os) $(rec lab4 proxy)" = "52:54:00:aa:bb:04 uefi alpine " ] &&
    pass "add: the record from the answers" || fail "add lab4 record: $(cat $ROOT/hosts/lab4 2>&1)"
# 2.8.2: each numbered question is a column, its default marked (the user,
# 2026-12-02: one long line was hard to read)
# 3.7.0: BIOS and quick are the defaults, number 1 in each list (D37)
for l in "Firmware:" "  1  BIOS (default)" "  2  UEFI" \
    "  3  detect it, from the machine's first network boot" \
    "OS to install:" "  1  Ubuntu        $NB_UBUNTU_VERSION" "  3  Alpine        $NB_ALPINE_VERSION" \
    "Erase the disk:" "  1  quick: only the parts that hold old partitions, LVM and RAID (default)" \
    "  2  full: all of it"; do
	print -r -- "$out" | grep -qF -- "$l" && pass "add's list: $l" || fail "add's list has no line \"$l\""
done
case $out in *"OS: 1 "*|*"Erase: 1 full"*) fail "add asks on one line still" ;;
*) pass "add: no numbered question on one line" ;; esac
expect "add: the summary before it changes anything" "lab4  52:54:00:aa:bb:04" "$out"
expect "add: a new host is \"the machine\"" "Start the machine from the network now" "$out"
# A host in dhcpd.conf already keeps its MAC and address. The pilot
# (2026-12-01) printed its whole dhcpd.conf line in place of its name.
out=$(printf 'lab4\n3\n3\n\n\n\n\n\nn\n\nn\n' | NA add 2>&1)
expect "add: a host there already" "lab4 is in $A/dhcpd.conf already: 52:54:00:aa:bb:04" "$out"
expect "add: names a host there already" "Start lab4 from the network now" "$out"
ARCH=0 DMAC=52:54:00:aa:bb:06
# 3.0.0: the repository has two OpenBSD versions: add asks which (Enter:
# the newest)
out=$(printf 'lab6\n3\n\n4\n\n\n\n\n\n\n\n\nn\n' | NA add 2>&1)
expect "add: detects BIOS (T93:0)" "found 52:54:00:aa:bb:06: BIOS" "$out"
expect "add: no at the end changes nothing" "Nothing has changed." "$out"
[ -z "$(hostline lab6)" ] && [ ! -e $ROOT/hosts/lab6 ] && pass "add: no host and no record after no" ||
    fail "add: lab6 is there after no"
ARCH=6
out=$(printf 'lab6\n3\n' | NA add 2>&1); st=$?
[ $st != 0 ] && expect "add: 32-bit UEFI cannot netboot here" "has firmware type 6" "$out" ||
    fail "add with ARCH=6: $out"
ARCH=0.7 DMAC=52:54:00:aa:bb:04

# 3.4.0 (Phase 18.A): an add with questions ends with the same add as one
# command line, with each value as add decided it
# aline OUT: add's command line in OUT, joined into one line
aline() {
	print -r -- "$1" | awk '/^The (same add|add that makes it again)/ { on = 1; next }
	    /^For another host/ { on = 0 }
	    on && /^(doas |    )/ { sub(/^    /, " "); sub(/ \\$/, ""); printf "%s", $0 }
	    END { print "" }'
}
# wide OUT: the lines of add's command line in OUT over 80 columns
wide() { print -r -- "$1" | awk '/^(doas |    -)/ && length > 80'; }
# recx NAME: its record without the time of the add
recx() { grep -v '^added=' $ROOT/hosts/$1; }
# 3.7.0: a host that netboots already keeps its boot file's firmware as
# the default; a new one gets BIOS, also when detect gets no request
out=$(printf 'lab4\n\n3\n\n\n\n\n\n\n\n' | NA -n add 2>&1)
expect "add, a UEFI host there already: UEFI is the default" "  2  UEFI (default)" "$out"
case " $(aline "$out") " in
*" -f uefi "*) pass "add, a UEFI host there already: Enter keeps UEFI" ;;
*) fail "add, a UEFI host there already: $(aline "$out"): $out" ;;
esac
DMAC=none
out=$(printf 'lab48\n3\n\n52:54:00:aa:bb:48\n\n3\n\n\n\n\n\n\n\n' | NA -n add 2>&1)
expect "add, detect gets no request: it asks" "no request came: give the firmware and the MAC address" "$out"
case " $(aline "$out") " in
*" -f bios "*) pass "add, detect gets no request: Enter is BIOS" ;;
*) fail "add, detect gets no request: $(aline "$out"): $out" ;;
esac
out=$(printf 'lab4\n3\n\n3\n\n\n\n\n\n\n\n' | NA -n add 2>&1)
case " $(aline "$out") " in
*" -f uefi "*) pass "add, detect gets no request for a UEFI host there already: Enter keeps UEFI" ;;
*) fail "add, no request, lab4: $(aline "$out"): $out" ;;
esac
DMAC=52:54:00:aa:bb:04
# Key only, the firmware detected, Alpine, no proxy
ARCH=0.7 DMAC=52:54:00:aa:bb:15
out=$(printf 'lab15\n3\n\n3\n\n\n\n\n\nn\n\ny\n\n' | NA add 2>&1); st=$?
a15=$(hostline lab15 | awk '{ print $2 }')
l="doas netboot add -y -n lab15 -m 52:54:00:aa:bb:15 -a $a15 -f uefi -o alpine"
l="$l -v $(rec lab15 version) -d auto -e quick -u alice -k $(rec lab15 keyfile) -p none -x no -U no -A no"
[ $st = 0 ] && expect "add's line: says what it is" "The same add as one command line:" "$out" ||
    fail "add lab15: exit $st: $out"
[ "$(aline "$out")" = "$l" ] && pass "add's line: each value as decided (the firmware found, the address)" ||
    fail "add's line: $(aline "$out") is not: $l"
expect "add's line: how to use it for another host" "For another host: change -n and -m, and give -a auto." "$out"
[ -z "$(wide "$out")" ] && pass "add's line: at 80 columns" || fail "add's line over 80 columns: $(wide "$out")"
[ "$(rec lab15 keyfile)" = "$KEYF" ] && pass "add: the record has the key's file" ||
    fail "add: keyfile in the record: $(rec lab15 keyfile)"
# The line again makes the same record, and with -y it prints no line
recx lab15 > $T/lab15.rec
eval "set -- $(aline "$out")"
shift 3
out=$(NA add "$@" 2>&1); st=$?
[ $st = 0 ] && [ "$(recx lab15)" = "$(cat $T/lab15.rec)" ] && pass "add's line makes the same record" ||
    fail "add's line again: exit $st: $out; record: $(recx lab15)"
case $out in *"The same add"*) fail "add -y printed its line: $out" ;; *) pass "add -y: no line" ;; esac
out=$(NA hosts lab15 2>&1)
keep "$out"
[ "$(aline "$out")" = "$l" ] && pass "hosts NAME: the same line as add's" || fail "hosts lab15: $out"
# A record from before 3.4.0 has no keyfile: the default file has its key
sed -i '/^keyfile=/d' $ROOT/hosts/lab15
out=$(NA hosts lab15 2>&1)
[ "$(aline "$out")" = "$l" ] && pass "hosts NAME: a record from before 3.4.0, the default key file" ||
    fail "hosts lab15, no keyfile: $out"

# A password, and a key file whose path needs quotes: Ubuntu standard, BIOS
mkdir -p "$T/my keys"
print "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAITEST other@test" > "$T/my keys/it's.pub"
out=$(printf "lab16\n1\n52:54:00:aa:bb:16\n\n1\n2\n\n1\n\n$T/my keys/it's.pub\nSekret 1\nSekret 1\n\n\ny\n\n" |
    NA add 2>&1); st=$?
print -r -- "$out" > $T/add-lab16.out
h16=$(rec lab16 password)
[ $st = 0 ] && [ -n "$h16" ] && expect "add's line with a password: says that it asks for it" \
    "The same add as one command line (it asks only for the password):" "$out" ||
    fail "add lab16: exit $st: $out"
l16=$(aline "$out")
case " $l16 " in
*" -y "* | *" -p "*) fail "add's line with a password has -y or -p: $l16" ;;
*" -s standard "*" -e quick "*) pass "add's line with a password: no -y, no -p; Ubuntu's -s" ;;
*) fail "add's line for lab16: $l16" ;;
esac
case $out in *"$h16"*) fail "add printed the password hash: $out" ;; *) pass "add's line: the hash is not shown" ;; esac
[ -z "$(wide "$out")" ] && pass "add's line with a password: at 80 columns" || fail "over 80 columns: $(wide "$out")"
# The line again: it asks only for the password and "Go ahead"
recx lab16 | grep -v '^password=' > $T/lab16.rec
eval "set -- $l16"
shift 3
[ "$4" = "52:54:00:aa:bb:16" ] && pass "add's line: the shell reads it back" || fail "add's line read back: $*"
out=$(printf 'Sekret 1\nSekret 1\ny\n' | NA add "$@" 2>&1); st=$?
[ $st = 0 ] && [ "$(recx lab16 | grep -v '^password=')" = "$(cat $T/lab16.rec)" ] &&
    [ -n "$(rec lab16 password)" ] && pass "add's line with a password makes the same record" ||
    fail "add's line lab16 again: exit $st: $out; record: $(recx lab16)"
[ "$(rec lab16 keyfile)" = "$T/my keys/it's.pub" ] && pass "add's line: a quoted key file path comes back whole" ||
    fail "add's line: keyfile $(rec lab16 keyfile)"
expect "add's line: asks for the password" "Password for alice" "$out"
expect "add's line: asks to go ahead" "Go ahead, y or n [n]: " "$out"
bad=""
for q in "Host name" "Firmware:" "MAC address" "Fixed address" "OS to install" "Ubuntu install" \
    "Disk (" "The disk to wipe" "Erase the disk" "User [" "SSH public key" "Use the server's Squid" "Update"; do
	case $out in *"$q"*) bad="$bad, $q" ;; esac
done
[ -z "$bad" ] && pass "add's line with a password: no other question" || fail "add's line asked: ${bad#, }: $out"
out=$(NA hosts lab16 2>&1)
[ "$(aline "$out")" = "$l16" ] && pass "hosts NAME: the line of a host with a password" || fail "hosts lab16: $out"
case $out in *"$(rec lab16 password)"*) fail "hosts printed the password hash" ;; *) pass "hosts NAME: no hash" ;; esac
# Its key file gone from the record, and not the default key: netboot
# knows no file with it
sed -i '/^keyfile=/d' $ROOT/hosts/lab16
out=$(NA hosts lab16 2>&1)
expect "hosts NAME: no file with the host's key" \
    "KEYFILE: netboot knows no file with this host's key: give one with -k." "$out"
case $(aline "$out") in *" -k KEYFILE "*) pass "hosts NAME: KEYFILE in the line" ;;
*) fail "hosts lab16 without keyfile: $out" ;; esac

# No at the end, and -n: the line all the same, the address auto, -A no
out=$(printf 'lab17\n\n52:54:00:aa:bb:17\n\n3\n\n\n\n\n\n\n\nn\n' | NA add 2>&1)
expect "add, no at the end: nothing changes" "Nothing has changed." "$out"
case " $(aline "$out") " in
*" -a auto "*" -p none -x yes -U no -A no ") pass "add's line after no: the address auto, -U no, -A no" ;;
*) fail "add's line after no: $(aline "$out")" ;;
esac
eval "set -- $(aline "$out")"
shift 3
out=$(NA add "$@" 2>&1); st=$?
[ $st = 0 ] && [ -n "$(hostline lab17)" ] && pass "add -a auto: the first free address" ||
    fail "add -a auto: exit $st: $out"
# 3.7.0: Enter at each question is BIOS and a quick erase (D37)
[ "$(rec lab17 firmware) $(rec lab17 erase)" = "bios quick" ] &&
    expect "add, Enter at each question: the BIOS boot file" "bios/auto_install" "$(hostline lab17)" ||
    fail "add, Enter at each question: record: $(cat $ROOT/hosts/lab17 2>&1)"
out=$(printf 'lab18\n1\n52:54:00:aa:bb:18\n\n3\n\n\n\n\n\n\n\n' | NA -n add 2>&1)
expect "add -n with questions: changes nothing" "Check only (-n): nothing has changed." "$out"
case " $(aline "$out") " in
*" -n lab18 "*" -a auto "*) pass "add -n with questions: its line" ;;
*) fail "add -n: no line: $out" ;;
esac
[ -z "$(hostline lab18)" ] && pass "add -n with questions: no host" || fail "add -n added lab18"
# Installed at the end (install's question): -A yes
out=$(printf 'lab19\n1\n52:54:00:aa:bb:19\n\n3\n\n\n\n\n\n\n\ny\nlab19\n' | NB_ASSUME_TTY=1 NA add 2>&1)
case " $(aline "$out") " in
*" -A yes ") pass "add's line: installed at the end, -A yes" ;;
*) fail "add's line after install: $(aline "$out")" ;;
esac
# A key file given as a relative path: the record has the whole path
(cd "$T" && NA add -y -n lab12 -m 52:54:00:aa:bb:12 -f bios -o alpine -k "my keys/it's.pub" -A no) \
    > /dev/null 2>&1
[ "$(rec lab12 keyfile)" = "$T/my keys/it's.pub" ] && pass "add: a relative key file, the whole path in the record" ||
    fail "add -k relative: keyfile $(rec lab12 keyfile)"
# 3.5.0 (-U, Phase 18.B): updates at the end of the install
[ "$(rec lab12 update)" = no ] && pass "add -y: no update by default, in the record" ||
    fail "add -y: update in the record: $(rec lab12 update)"
expect "add: the question for updates" \
    "Update the packages at the end of the install (security fixes), y or n [n]: " "$(cat $T/add-lab4.out)"
expect "add, Ubuntu: its question for updates (D19)" \
    "Update all the packages in the install (n: security fixes only), y or n [n]: " "$(cat $T/add-lab16.out)"
expect "add, Ubuntu: the summary says the security fixes" \
    "  updates:  the security fixes, in the install (Ubuntu's own)" "$(cat $T/add-lab16.out)"
sleep 1
out=$(NA add -y -n lab13 -m 52:54:00:aa:bb:13 -f bios -o openbsd -x no -U yes -A no 2>&1); st=$?
keep "$out"
[ $st = 0 ] && [ "$(rec lab13 update)" = yes ] && pass "add -U yes: the record" ||
    fail "add -U yes: exit $st: $out; record: $(cat $ROOT/hosts/lab13 2>&1)"
expect "add -U yes: the summary" "  updates:  at the end of the install" "$out"
out=$(NA hosts lab13 2>&1)
case " $(aline "$out") " in
*" -x no -U yes -A no ") pass "hosts NAME: -U yes in the line" ;;
*) fail "hosts lab13: $(aline "$out")" ;;
esac
out=$(NA -n install lab13 2>&1)
expect "install -n, -U yes: it says the update" "  updates:   at the end of the install" "$out"
# A record from before 3.5.0 has no update: no
sed -i '/^update=/d' $ROOT/hosts/lab13
case " $(aline "$(NA hosts lab13 2>&1)") " in
*" -x no -U no -A no ") pass "hosts NAME: a record from before 3.5.0, -U no" ;;
*) fail "hosts lab13 without update: $(NA hosts lab13 2>&1)" ;;
esac
out=$(NA -n install lab13 2>&1)
case $out in *"updates:"*) fail "install -n, an old record: an update: $out" ;;
*) pass "install, a record from before 3.5.0: no update" ;; esac
refuse "add -U: yes or no" 'update: yes or no, not "maybe"' \
    NA -n add -y -n lab14 -m 52:54:00:aa:bb:14 -f bios -o alpine -U maybe -A no
# dhcptool keeps at most 9 backups of dhcpd.conf a second: 10 changes in
# one second failed (one second between hosts)
for h in lab12 lab13 lab15 lab16 lab17 lab19; do
	sleep 1
	out=$(NA remove -r -y $h 2>&1) || fail "add's line: remove $h: $out"
done
[ -z "$(hostline lab13)$(hostline lab15)$(hostline lab19)" ] && [ ! -e $ROOT/hosts/lab16 ] &&
    pass "add's line: its test hosts removed" || fail "add's line: test hosts left"

# Refusals
# 3.7.0: add -y with no -f takes BIOS (D38; before: "give the firmware")
out=$(NA add -y -n lab7 -m 52:54:00:aa:bb:07 -o ubuntu -A no 2>&1); st=$?
[ $st = 0 ] && [ "$(rec lab7 firmware) $(rec lab7 erase)" = "bios quick" ] &&
    expect "add -y with no -f or -e: BIOS and a quick erase" "bios/auto_install" "$(hostline lab7)" ||
    fail "add -y with no -f: exit $st: $out; record: $(cat $ROOT/hosts/lab7 2>&1)"
sleep 1
NA remove -r -y lab7 >/dev/null 2>&1
refuse "add refuses a MAC that another host has" "is host lab1" NA add -y -n lab8 -m 52:54:00:aa:bb:01 -f uefi -o ubuntu
refuse "add refuses a bad name" "Host name" NA add -y -n Bad_Name -m 52:54:00:aa:bb:09 -f uefi -o ubuntu
refuse "add refuses a password in plain text" "bcrypt hash" NA add -y -n lab9 -m 52:54:00:aa:bb:09 -f uefi -o ubuntu -p secret
out=$(NA -n add -y -n lab9 -m 52:54:00:aa:bb:09 -f uefi -o ubuntu 2>&1)
expect "add -n: only says" "Check only (-n): nothing has changed." "$out"
[ -z "$(hostline lab9)" ] && pass "add -n changes nothing" || fail "add -n added lab9"

# status -c: CSV, as dhcptool hosts -c (2.5.0)
out=$(NA status -c 2>&1); st=$?
[ $st = 0 ] && [ "$(print -r -- "$out" | sed -n 1p)" = "name,os,mac,disk,armed,started" ] &&
    pass "status -c: the CSV header" || fail "status -c: exit $st: $out"
print -r -- "$out" | grep -qE '^lab2,oel9,52:54:00:aa:bb:02,sda,[0-9-]+,$' &&
    pass "status -c: an armed host" || fail "status -c: no armed lab2 line: $out"
print -r -- "$out" | grep -qx 'lab4,alpine,52:54:00:aa:bb:04,auto,,' &&
    pass "status -c: a host with a record, not armed" || fail "status -c: no lab4 record line: $out"

# show (2.6.0): the record without the password hash, dhcpd, armed, files
out=$(NA show lab2 2>&1); st=$?
[ $st = 0 ] && expect "show: the record" "os             oel9" "$out" || fail "show lab2: exit $st: $out"
expect "show: a password, not its hash" "password       (a bcrypt hash)" "$out"
case $out in *"$H2"*) fail "show printed the password hash" ;; *) pass "show does not print the hash" ;; esac
expect "show: the dhcpd host and boot file" "bios/auto_install" "$out"
expect "show: waits to install" "install:        waits since " "$out"
expect "show: the answer files" "answer file:    www/oel9/hosts/52-54-00-aa-bb-02.ks" "$out"
out=$(NA show nosuch 2>&1)
expect "show: a host without a record" "no record in $ROOT/hosts" "$out"

# save and restore (2.6.0): the records into one file, and back
NA save $T/hosts.save > $T/save.out 2>&1; st=$?
[ $st = 0 ] && [ "$(stat -f %OLp $T/hosts.save)" = 600 ] &&
    pass "save: one file, only its owner can read it" || fail "save: exit $st: $(cat $T/save.out); $(ls -l $T/hosts.save)"
expect "save: each record" "saved $(ls $ROOT/hosts | wc -l | tr -d ' ') host records" "$(cat $T/save.out)"
refuse "save: not over a file that is there" "is there already" NA save $T/hosts.save
R2=$T/r2root
mkdir -p $R2
out=$($N -r $R2 restore $T/hosts.save 2>&1); st=$?
[ $st = 0 ] && cmp -s $ROOT/hosts/lab2 $R2/hosts/lab2 && [ "$(stat -f %OLp $R2/hosts/lab2)" = 600 ] &&
    pass "restore: the records are back, 600" || fail "restore: exit $st: $out"
out=$($N -r $R2 restore $T/hosts.save 2>&1)
expect "restore again: unchanged" "unchanged:  lab2" "$out"
print "os=ubuntu" > $R2/hosts/lab2
out=$($N -r $R2 restore $T/hosts.save 2>&1)
expect "restore: a record that differs is kept" "kept:       lab2" "$out"
out=$($N -r $R2 restore -y $T/hosts.save 2>&1)
cmp -s $ROOT/hosts/lab2 $R2/hosts/lab2 && pass "restore -y replaces it" || fail "restore -y: $out"
print "== ../../x\nos=ubuntu" > $T/bad.save
refuse "restore: a name that is not a host name" "is not a host name" $N -r $R2 restore $T/bad.save
# 2.6.1: save keeps the server's versions too; 3.0.0: each record, and restore
# names those that netboot does not serve (init -s serves them)
rm -f $T/hosts.save2
out=$(NA save $T/hosts.save2 2>&1)
expect "save: the server's versions too" "host records and $(ls $P/versions | wc -l | tr -d ' ') versions in $T/hosts.save2" "$out"
expect "save: each record, after its name" "=== versions/ubuntu-$NB_UBUNTU_VERSION.conf" "$(cat $T/hosts.save2)"
out=$($N -r $R2 restore $T/hosts.save2 2>&1); st=$?
[ $st = 0 ] && expect "restore: names the versions that netboot does not serve" \
    "  not served: Ubuntu $NB_UBUNTU_VERSION. To serve it: doas netboot os add ubuntu $NB_UBUNTU_VERSION" "$out" ||
    fail "restore versions: exit $st: $out"
[ ! -e $R2/serve ] && [ ! -e $R2/versions.conf ] && pass "restore serves nothing itself" ||
    fail "restore wrote $(ls $R2)"
# What 2.14.0 saved: versions.conf, with the version in use of each OS,
# and the extra versions in versions.d
{
	print "# netboot host records, saved 2026-12-04-000000"
	print "=== versions.conf"
	print "NB_OSES=ubuntu"
	sed 's/26\.04\.1/26.04.9/g' $R/share/versions.d/ubuntu-26.04.1.conf
	print "=== versions.d/ubuntu-24.04.4.conf"
	sed 's/26\.04\.1/24.04.4/g' $R/share/versions.d/ubuntu-26.04.1.conf
} > $T/hosts.save3
out=$($N -r $R2 restore $T/hosts.save3 2>&1); st=$?
[ $st = 0 ] && expect "restore: a 2.14.0 file, its version in use" "  not served: Ubuntu 26.04.9." "$out" ||
    fail "restore, 2.14.0's file: exit $st: $out"
expect "restore: a 2.14.0 file, its extra version" "  not served: Ubuntu 24.04.4." "$out"
print "=== versions.d/../../x.conf\nNB_UBUNTU_VERSION=1" > $T/bad3.save
refuse "restore: a version's name that is not OS-VERSION.conf" "is not a version's record" \
    $N -r $R2 restore $T/bad3.save

# check with no folder (2.6.0): this server (rcctl is a stand-in here).
# 3.0.0: tftpd and httpd serve ROOT/serve
printf '#!/bin/sh\necho "rcctl $*" >> %s/log\n[ "$*" = "get tftpd flags" ] && echo "-4 -l 192.168.10.1 -i %s/serve/tftp"\nexit 0\n' \
    $A $ROOT > $A/bin/rcctl-flags
chmod 755 $A/bin/rcctl-flags
print "server \"192.168.10.1\" {\n\tchroot \"$ROOT/serve/www\"\n}" > $A/httpd.conf
NC() {	# NC ARGS: netboot ARGS as NA, with rcctl that gives tftpd's flags
	env NB_DHCPD=$A/bin/dhcpd NB_RCCTL=${NC_RCCTL:-$A/bin/rcctl-flags} NB_UNBOUNDTOOL=$A/bin/unboundtool \
	    NB_HTTPD_CONF=${NC_HTTPD:-$A/httpd.conf} $N -r $ROOT -c $A/dhcpd.conf "$@"
}
out=$(NC check 2>&1); st=$?
[ $st = 0 ] && expect "check with no folder: the server passes" "check: 0 failed" "$out" ||
    fail "check, no folder: exit $st: $out"
expect "check with no folder: what netboot serves" "ok    $ROOT/serve passes check" "$out"
expect "check with no folder: tftpd serves it" "ok    tftpd serves $ROOT/serve/tftp" "$out"
expect "check with no folder: httpd serves it" "ok    httpd serves $ROOT/serve/www" "$out"
expect "check with no folder: the boot files" "ok    dhcptool check -T" "$out"
out=$(NC_RCCTL=$A/bin/rcctl NC check 2>&1); st=$?
[ $st = 1 ] && expect "check with no folder: tftpd that serves another folder fails" \
    "FAIL  tftpd's flags do not name $ROOT/serve/tftp" "$out" || fail "check, tftpd's flags: exit $st: $out"
out=$(NC_HTTPD=/nonexistent NC check 2>&1); st=$?
[ $st = 1 ] && expect "check with no folder: httpd that serves another folder fails" \
    "FAIL  /nonexistent does not chroot to $ROOT/serve/www" "$out" || fail "check, httpd.conf: exit $st: $out"
out=$(export NB_SQ=/nonexistent/sq; NC check 2>&1); st=$?
[ $st = 1 ] && expect "check with no folder: no sq fails" "FAIL  sq is not installed" "$out" ||
    fail "check, no sq: exit $st: $out"

# forget asks first, as dhcptool remove does (2.5.0). Without a terminal
# and without -y, it stops and changes nothing.
refuse "forget without -y and without a terminal" "give -y to remove lab2" NA forget lab2 </dev/null
[ -f $ROOT/hosts/lab2 ] && [ -e $P/.armed/lab2 ] && pass "forget without -y: nothing changed" ||
    fail "forget without -y changed something"
# As with a terminal (NB_ASSUME_TTY; script(1) loses piped answers): the
# answer n changes nothing
out=$(print n | NB_ASSUME_TTY=1 NA forget lab2 2>&1)
expect "forget shows what it will do" "remove its record $ROOT/hosts/lab2" "$out"
expect "forget asks" "Remove lab2 from netboot? (y/n) [n]:" "$out"
expect "forget: the answer n" "nothing changed" "$out"
[ -f $ROOT/hosts/lab2 ] && pass "forget: after n, the record is there" || fail "forget: n removed the record"

# forget: armed lab2 loses its files and boot file; -r takes lab3 out
: > $A/log
out=$(print y | NB_ASSUME_TTY=1 NA forget lab2 2>&1); st=$?
[ $st = 0 ] && expect "forget: the answer y" "lab2 is out of netboot." "$out" || fail "forget lab2, y: exit $st: $out"
[ ! -e $P/.armed/lab2 ] && [ ! -e $P/www/oel9/hosts/52-54-00-aa-bb-02.ks ] &&
    pass "forget disarms the host" || fail "forget left lab2 armed"
hostline lab2 | grep -q auto_install && fail "forget left the boot file" || pass "forget takes the boot file away"
dhcp_known=$(dhcptool hosts -f $A/dhcpd.conf | awk '$1 == "lab2"')
[ -n "$dhcp_known" ] && [ ! -e $ROOT/hosts/lab2 ] && pass "forget keeps the host in dhcpd.conf, without its record" ||
    fail "forget lab2: dhcpd.conf or record wrong"
out=$(NA forget -r -y lab3 2>&1); st=$?
[ $st = 0 ] && [ -z "$(dhcptool hosts -f $A/dhcpd.conf | awk '$1 == "lab3"')" ] &&
    pass "forget -r removes the host from dhcpd.conf" || fail "forget -r lab3: $out"
[ ! -e $P/tftp/$a3 ] && pass "forget -r disarms OpenBSD too" || fail "forget -r left $P/tftp/$a3"
expect "forget -r gives unbound the hosts again" "unboundtool import -y" "$(cat $A/log)"
refuse "forget refuses an unknown host" "has no record" NA forget -y nosuch
# add -v (Phase 12): only a version that the live tree has
refuse "add -v: a version that the live tree lacks" "netboot serves $NB_UBUNTU_VERSION only" \
    NA add -y -n lab20 -m 52:54:00:aa:bb:20 -f bios -o ubuntu -v 24.04.4 -A no
# 2.8.3: spaces before and after an answer go ("lab1 " was refused,
# 2026-12-02), and a refused answer says why
out=$(printf '  lab40  \n 1 \n 52:54:00:aa:bb:40 \n\n 3 \n\n\n\n\n\nn\nn\n' | NA -n add 2>&1); st=$?
[ $st = 0 ] && expect "add: answers with spaces around them" "  lab40  52:54:00:aa:bb:40" "$out" ||
    fail "add with spaces: exit $st: $out"
case $out in *"Try again"*) fail "add refused an answer with spaces: $out" ;;
*) pass "add: no answer with spaces refused" ;; esac
out=$(printf 'Gob ble\n' | NA -n add 2>&1)
expect "add: says why a host name is refused" \
    '"Gob ble" is not a host name: use lower case letters, digits and -. Try again.' "$out"
refuse "add: says why an option is refused" '"Lab42" is not a host name' \
    NA -n add -y -n Lab42 -m 52:54:00:aa:bb:42 -f bios -o alpine -A no
refuse "add: says why a MAC address is refused" '"52:54:00:aa:bb" is not a MAC address' \
    NA -n add -y -n lab43 -m 52:54:00:aa:bb -f bios -o alpine -A no
out=$(NA -n add -y -n ' lab44 ' -m ' 52:54:00:aa:bb:44 ' -f bios -o alpine -A no 2>&1); st=$?
[ $st = 0 ] && expect "add: options with spaces around them" "  lab44  52:54:00:aa:bb:44" "$out" ||
    fail "add, options with spaces: exit $st: $out"
# 2.12.0: Enter where there is no default: what to type, not '"" is not
# one of the numbers in the list' (the user's add on this server, 2026-12-04)
out=$(printf '\nlab47\n1\n52:54:00:aa:bb:47\n\n\n3\n\n\n\n\n\nn\n\n' | NA -n add 2>&1); st=$?
[ $st = 0 ] && expect "add: Enter at a question with no default" \
    "  Type an answer: this question has no default." "$out" || fail "add, Enter at the name: exit $st: $out"
expect "add: Enter at a numbered question with no default" "  Type one of the numbers in the list." "$out"
case $out in *'""'*) fail "add: \"\" in a message: $out" ;; *) pass "add: no \"\" in a message" ;; esac
# 2.12.0: only one OS served: it is the default (the user, 2026-12-04:
# netboot served OpenBSD alone, and Enter was refused)
mkdir -p $T/oneos/recs
cp $R/share/versions.d/openbsd-$NB_OPENBSD_VERSION.conf $T/oneos/recs/
ln -s $ROOT/dl $T/oneos/dl
$N -r $T/oneos build -s $T/oneos/recs $T/oneos/serve > /dev/null 2>&1
out=$(printf 'lab45\n1\n52:54:00:aa:bb:45\n\n\n\n\n\n\n\nn\n\n' | NA -r $T/oneos -n add 2>&1); st=$?
[ $st = 0 ] && expect "add, one OS served: it is the default" \
    "  4  OpenBSD       $NB_OPENBSD_VERSION (default)" "$out" || fail "add, one OS served: exit $st: $out"
expect "add, one OS served: Enter takes it" "Choice [4]:" "$out"
expect "add, one OS served: Enter installs it" "  OpenBSD $NB_OPENBSD_VERSION on the first internal disk" "$out"
out=$(NA -r $T/oneos -n add -y -n lab46 -m 52:54:00:aa:bb:46 -f bios -A no 2>&1); st=$?
[ $st = 0 ] && expect "add -y, one OS served: no -o needed" "  OpenBSD $NB_OPENBSD_VERSION on the first internal disk" "$out" ||
    fail "add -y without -o, one OS served: exit $st: $out"
refuse "add -y, more than one OS served: -o is needed" "OS to install: no answer" \
    NA -n add -y -n lab48 -m 52:54:00:aa:bb:48 -f bios -A no
rm -r $T/oneos
# os remove (Phase 11): not while a host record has the OS. 3.8.0: an
# OpenWrt host that waits needs Alpine too (its record's carrier= line)
NA install -y lab21 > /dev/null 2>&1 || fail "install lab21 again"
refuse "os remove: not Alpine while an OpenWrt host waits" "lab21 lab5 wait to install Alpine $NB_ALPINE_VERSION" \
    NA -n os remove alpine
NA cancel lab21 > /dev/null 2>&1
NA forget -y lab21 > /dev/null 2>&1
refuse "os remove: not while a host waits to install it" "lab5 waits to install Alpine $NB_ALPINE_VERSION" \
    NA -n os remove alpine
NA cancel lab5 > /dev/null 2>&1
refuse "os remove: an OS that host records have" \
    "these hosts have Alpine ${NB_ALPINE_VERSION%.*} in their records: lab4 lab5" NA -n os remove alpine
for h in lab1 lab4 lab5; do NA forget -y $h >/dev/null 2>&1; done
out=$(NA check $P 2>&1)
expect "the tree passes check after forget" "passes every check" "$out"
rm $ROOT/serve

print "== rehearse/validate-answers.sh, validate.sh and ipxe/build.sh"
# 3.3.0: the forwarder on the Proxmox VE node sends at once on both sides (40 ms for each
# of FreeBSD's 16 KB ranges without it)
grep -q 'socat TCP-LISTEN:80,[^ ]*,nodelay \\$' $R/rehearse/rehearse.sh &&
    grep -q 'TCP:$SERVER:8080,nodelay ' $R/rehearse/rehearse.sh &&
    pass "rehearse.sh: socat with nodelay, both sides" || fail "rehearse.sh: socat without nodelay"
# They run on the Proxmox VE node. Here: stand-ins for the validators, and for pct and
# pveam (Proxmox), which log what they are asked to do.
RH=$R/rehearse
for f in validate-answers.sh validate.sh container.sh rehearse.sh wait-installed.sh; do
	sh -n $RH/$f && pass "sh -n rehearse/$f" || fail "sh -n rehearse/$f"
done
# 4.0.0: Subiquity's schema is GPL-3.0: validate.sh downloads it, and
# netboot carries no copy
[ ! -e $RH/autoinstall-schema.json ] && pass "no copy of autoinstall-schema.json" ||
    fail "rehearse/autoinstall-schema.json is there"

V=$T/vtools
mkdir -p $V/bin $T/vwww/oel9/hosts $T/vwww/ubuntu/hosts/x
cat > $V/bin/ksvalidator <<'EOF'
#!/bin/sh
grep -q BADKS "$3" && { echo "Unknown command: notacommand"; exit 1; }
exit 0
EOF
# "python3 - FILE SCHEMA" checks autoinstall; "python3 -c CODE FILE" takes
# the cloud-config out
cat > $V/bin/python3 <<'EOF'
#!/bin/sh
if [ "$1" = - ]; then
	cat > /dev/null
	grep -q BADYAML "$2" && { echo "not valid YAML: line 10"; exit 1; }
	grep -q BADAI "$2" && { echo "version : 2 is greater than the maximum of 1"; exit 1; }
	exit 0
fi
grep -q BADYAML "$3" && { echo "ScannerError: line 10" >&2; exit 1; }
echo "#cloud-config"
grep BADCC "$3"
exit 0
EOF
# As the real one: an empty cloud-config passes
cat > $V/bin/cloud-init <<'EOF'
#!/bin/sh
grep -q BADCC "$3" && { echo "Error: disable_root: 'maybe' is not of type 'boolean'"; exit 1; }
exit 0
EOF
chmod +x $V/bin/*
va() {	# va: validate-answers.sh on $T/vwww with the stand-ins
	PATH=$V/bin:$PATH NB_TOOLS=$V sh $RH/validate-answers.sh $T/vwww schema.json 2>&1
}
print text > $T/vwww/oel9/hosts/a.ks
print "autoinstall:" > $T/vwww/ubuntu/hosts/x/user-data
out=$(va); st=$?
[ $st = 0 ] && expect "validate-answers: good files pass" "2 files, 0 checks failed" "$out" ||
    fail "validate-answers, good files: exit $st: $out"
for c in "BADKS kickstart oel9/hosts/a.ks" "BADAI autoinstall ubuntu/hosts/x/user-data" \
    "BADCC cloud-config ubuntu/hosts/x/user-data"; do
	set -- $c
	f=$T/vwww/ubuntu/hosts/x/user-data
	[ $1 = BADKS ] && f=$T/vwww/oel9/hosts/a.ks
	cp $f $f.good
	print $1 >> $f
	out=$(va); st=$?
	[ $st = 1 ] && expect "validate-answers: $1 fails" "FAIL  $2 $3" "$out" ||
	    fail "validate-answers, $1: exit $st: $out"
	mv $f.good $f
done
# Not valid YAML: both checks of the file fail. The cloud-config check said
# "ok", as cloud-init passed the empty file that was left (2026-12-01)
print BADYAML >> $T/vwww/ubuntu/hosts/x/user-data
out=$(va); st=$?
[ $st = 1 ] && expect "validate-answers: not YAML, autoinstall fails" "FAIL  autoinstall" "$out" ||
    fail "validate-answers, not YAML: exit $st: $out"
expect "validate-answers: not YAML, cloud-config fails too" \
    "cannot take autoinstall/user-data out: ScannerError" "$out"
case $out in *"ok    cloud-config"*) fail "validate-answers: not YAML, but cloud-config ok: $out" ;;
*) pass "validate-answers: not YAML, no cloud-config ok" ;; esac
mkdir $T/vempty
out=$(PATH=$V/bin:$PATH NB_TOOLS=$V sh $RH/validate-answers.sh $T/vempty schema.json 2>&1); st=$?
[ $st = 1 ] && expect "validate-answers: no answer files fails" "no answer files" "$out" ||
    fail "validate-answers, empty: exit $st: $out"

# pct and pveam stand-ins. A container is "there" while $T/pct/ct exists.
PB=$T/pbin
mkdir -p $PB $T/pct
cat > $PB/pct <<'EOF'
#!/bin/sh
echo "pct $*" >> "$PCT/log"
case $1 in
status) [ -e "$PCT/ct" ]; exit ;;
create) : > "$PCT/ct" ;;
destroy) rm -f "$PCT/ct" ;;
pull) echo "stand-in" > "$4" ;;
exec) case "$*" in
	*validate-answers.sh*) echo "stand-in validate-answers"; exit ${PCT_RC:-0} ;;
	*canonical/subiquity*) exit ${PCT_SCHEMA_RC:-0} ;;
	esac ;;
esac
exit 0
EOF
cat > $PB/pveam <<'EOF'
#!/bin/sh
[ "$1" = list ] && echo "local:vztmpl/ubuntu-26.04-standard_26.04-1_amd64.tar.zst"
exit 0
EOF
# the Proxmox VE node has sha256sum; OpenBSD has sha256
printf '#!/bin/sh\nexec sha256 -r "$@"\n' > $PB/sha256sum
chmod +x $PB/*
mkdir -p $T/vt
cp -R $T/vwww $T/vt/www
tar -C $T/vt -cf $T/tree.tar www
vs() {	# vs ARGS: validate.sh with the stand-ins; a new log each time
	rm -f $T/pct/log
	PATH=$PB:$PATH PCT=$T/pct sh $RH/validate.sh "$@" 2>&1
}
out=$(vs $T/tree.tar); st=$?
[ $st = 0 ] && expect "validate.sh: passes when the answer files pass" "each answer file passed" "$out" ||
    fail "validate.sh: exit $st: $out"
expect "validate.sh: container 9191 from the template" "create 9191 local:vztmpl/ubuntu-26.04" "$(cat $T/pct/log)"
expect "validate.sh: container with nesting" "--features nesting=1" "$(cat $T/pct/log)"
expect "validate.sh: the pinned pykickstart" "pykickstart==$NB_PYKICKSTART_VERSION" "$(cat $T/pct/log)"
expect "validate.sh: pushes the tree" "push 9191 $T/tree.tar /root/check/tree.tar" "$(cat $T/pct/log)"
expect "validate.sh: the schema at the pinned commit" \
    "raw.githubusercontent.com/canonical/subiquity/$NB_SUBIQUITY_COMMIT/autoinstall-schema.json" "$(cat $T/pct/log)"
expect "validate.sh: checks the schema's SHA256" \
    "echo '$NB_AUTOINSTALL_SCHEMA_SHA256  /root/check/autoinstall-schema.json' | sha256sum -c" "$(cat $T/pct/log)"
expect "validate.sh: removes the container" "destroy 9191 --purge" "$(cat $T/pct/log)"
[ ! -e $T/pct/ct ] && pass "validate.sh: no container is left" || fail "validate.sh left the container"
out=$(PCT_RC=1 vs $T/tree.tar); st=$?
[ $st = 1 ] && expect "validate.sh: fails when an answer file fails" "an answer file failed (exit 1)" "$out" ||
    fail "validate.sh, a failure: exit $st: $out"
expect "validate.sh: removes the container after a failure" "destroy 9191 --purge" "$(cat $T/pct/log)"
out=$(vs -k $T/tree.tar); st=$?
expect "validate.sh -k keeps the container" "kept container 9191" "$out"
case $(cat $T/pct/log) in *destroy*) fail "validate.sh -k destroyed the container" ;;
*) pass "validate.sh -k: no destroy" ;; esac
# A container with the same ID, here the one -k kept: never destroyed
refuse "validate.sh refuses a container that is there" "container 9191 is there already" vs $T/tree.tar
case $(cat $T/pct/log) in *destroy*) fail "validate.sh destroyed a container that was there" ;;
*) pass "validate.sh: a container that was there is kept" ;; esac
rm -f $T/pct/ct
refuse "validate.sh needs a tree" "usage:" vs
tar -C $T/vt/www -cf $T/notree.tar .
refuse "validate.sh: a tar without www/" "has no www/ folder" vs $T/notree.tar
out=$(PCT_SCHEMA_RC=1 vs $T/tree.tar); st=$?
[ $st = 1 ] && expect "validate.sh: a changed schema" "autoinstall-schema.json: not the one in versions.conf" "$out" ||
    fail "validate.sh, a changed schema: exit $st: $out"
case $(cat $T/pct/log) in *validate-answers.sh*) fail "validate.sh checked with a changed schema" ;;
*) pass "validate.sh: no check with a changed schema" ;; esac
expect "validate.sh: removes the container after a changed schema" "destroy 9191 --purge" "$(cat $T/pct/log)"
mkdir -p $T/nbcopy/share
cp -R $R/rehearse $T/nbcopy/
cp $R/share/versions.conf $T/nbcopy/share/
# build.sh uses the same container steps
mkdir -p $T/nbcopy/ipxe-build $T/nbcopy/share/ipxe
cp $R/ipxe-build/build.sh $T/nbcopy/ipxe-build/
cp $R/share/ipxe/embed.ipxe $R/share/ipxe/console.h $T/nbcopy/share/ipxe/
rm -f $T/pct/log
out=$(PATH=$PB:$PATH PCT=$T/pct sh $T/nbcopy/ipxe-build/build.sh $T/ipxe-out 2>&1); st=$?
[ $st = 0 ] && expect "build.sh: builds in container 9190" "create 9190 local:vztmpl/ubuntu-26.04" "$(cat $T/pct/log)" ||
    fail "build.sh: exit $st: $out"
expect "build.sh: the container's name" "--hostname ipxe-build" "$(cat $T/pct/log)"
expect "build.sh: compares the SHA256" "not the same as versions.conf" "$out"
expect "build.sh: removes the container" "removed container 9190" "$out"
: > $T/pct/ct
rm -f $T/pct/log
refuse "build.sh refuses a container that is there" "container 9190 is there already" \
    env PATH=$PB:$PATH PCT=$T/pct sh $T/nbcopy/ipxe-build/build.sh $T/ipxe-out
case $(cat $T/pct/log) in *destroy*) fail "build.sh destroyed a container that was there" ;;
*) pass "build.sh: a container that was there is kept" ;; esac
rm -f $T/pct/ct

print "== the versions of a folder (3.0.0: build -s)"
# A folder serves the versions of its records, which build -s takes from
# a folder of records
mkdir $T/recs2 && cp $R/share/versions.d/ubuntu-*.conf $R/share/versions.d/oel9-*.conf $T/recs2/
out=$($N -r $ROOT build -s $T/recs2 $T/two 2>&1); st=$?
[ $st = 0 ] && expect "build -s: only the versions of those records" \
    "  Ubuntu $NB_UBUNTU_VERSION; Oracle Linux $NB_OEL_VERSION" "$out" || fail "build -s: exit $st: $out"
[ "$(ls $T/two/versions)" = "$(ls $T/recs2)" ] && pass "build -s: the folder keeps those records" ||
    fail "build -s: records $(ls $T/two/versions)"
[ ! -e $T/two/www/alpine/$NB_ALPINE_VERSION ] && [ ! -h $T/two/tftp/obsd-bios/auto_install ] &&
    [ ! -e $T/two/tftp/etc/boot.conf ] && [ ! -e $T/two/tftp/bsd.rd ] &&
    pass "the folder has no file of Alpine or OpenBSD" || fail "Alpine or OpenBSD files in $T/two"
out=$($N -r $ROOT $PROD check $T/two 2>&1); st=$?
[ $st = 0 ] && expect "check: a folder with two OSes passes" "passes every check" "$out" ||
    fail "check two OSes: exit $st: $out"
out=$($N -r $ROOT $PROD install -y -t $T/two pilot 2>&1); st=$?
[ $st = 0 ] && expect "install: an OS of the folder" "waits to install Ubuntu" "$out" || fail "install in two: exit $st: $out"
$N -r $ROOT $PROD cancel -t $T/two pilot > /dev/null 2>&1
print "pilot alpine sda" > $T/inv-alpine
refuse "install: an OS that the folder lacks" "pilot: netboot does not serve Alpine in $T/two" \
    $N -r $ROOT -c $T/dhcpd.conf -i $T/inv-alpine install -y -t $T/two pilot
refuse "build -s: no such folder" "no folder $T/nothing" $N -r $ROOT build -s $T/nothing $T/three
mkdir $T/norecs
refuse "build -s: a folder without records" "$T/norecs has no version (OS-VERSION.conf)" \
    $N -r $ROOT build -s $T/norecs $T/three
# 3.0.0: one version of each release; two (Oracle Linux 9.9 and 9.8) fail
sed 's/9\.9/9.8/g; s/U9/U8/g' $R/share/versions.d/oel9-$NB_OEL_VERSION.conf > $T/recs2/oel9-9.8.conf
standin oel9 9.8
$N -r $ROOT build -s $T/recs2 $T/twice > /dev/null 2>&1
refuse "check: two versions of one release" "FAIL  two versions of Oracle Linux 9 ($NB_OEL_VERSION, 9.8)" \
    $N -r $ROOT $PROD check $T/twice
rm -r $T/twice $T/recs2/oel9-9.8.conf

print "== the OSes that netboot serves (Phase 11, 2.7.0; 3.0.0: its records)"
$N -r $ROOT build -s $T/recs2 $ROOT/serve > /dev/null 2>&1
out=$($N -r $ROOT -n fetch 2>&1)
case $out in *"$NB_ALPINE_NETBOOT_URL"*|*"OpenBSD $NB_OPENBSD_VERSION"*) fail "fetch -n names an OS that netboot does not serve: $out" ;;
*) expect "fetch -n: only the OSes that netboot serves" "$NB_OEL_URL" "$out" ;; esac
refuse "verify: an OS that netboot does not serve" "netboot does not serve Alpine" $N -r $ROOT verify alpine
refuse "update: an OS that netboot does not serve" "add it first: doas netboot os add alpine" $N -r $ROOT update -n alpine
out=$($N -r $ROOT versions -l 2>&1)
print -r -- "$out" | grep -qE "^Alpine +$NB_ALPINE_VERSION +- +yes +-\$" && pass "versions -l: an OS that is not served" ||
    fail "versions -l, not served: $out"
out=$($N -r $ROOT -n os remove oel9 2>&1)
keep "$out"
expect "os remove -n: what would change" "Stop serving Oracle Linux $NB_OEL_VERSION." "$out"
expect "os remove -n: what it would do" "would stop serving it. netboot clean would then remove its files." "$out"
out=$($N -r $ROOT -n os add alpine < /dev/null 2>&1)
keep "$out"
expect "os add -n: the repository's version" "Add Alpine $NB_ALPINE_VERSION to what netboot serves." "$out"
expect "os add -n: what would change" "would download and check it, and serve it" "$out"
refuse "os add: an OS that is served" "netboot serves Ubuntu $NB_UBUNTU_VERSION already" $N -r $ROOT -n os add ubuntu
refuse "os remove: an OS that netboot does not serve" "netboot does not serve Alpine" $N -r $ROOT -n os remove alpine
# 3.8.0: OpenWrt installs from Alpine's netboot files (its carrier)
refuse "os add: OpenWrt without Alpine" \
    "OpenWrt installs from Alpine's netboot files, and netboot does not serve Alpine: add it first: doas netboot os add alpine" \
    $N -r $ROOT -n os add openwrt
cp $R/share/versions.d/openwrt-$NB_OPENWRT_VERSION.conf $ROOT/serve/versions/
out=$($N -r $ROOT check $ROOT/serve 2>&1)
expect "check: OpenWrt without Alpine" "FAIL  OpenWrt is served, but Alpine, whose netboot files it installs from, is not" "$out"
cp $R/share/versions.d/alpine-$NB_ALPINE_VERSION.conf $ROOT/serve/versions/
refuse "os remove: not Alpine while OpenWrt is served" \
    "OpenWrt installs from Alpine's netboot files, and netboot serves OpenWrt: stop serving it first (doas netboot os remove openwrt)" \
    $N -r $ROOT -n os remove alpine
out=$($N -r $ROOT -n os remove openwrt 2>&1)
expect "os remove -n: OpenWrt, then Alpine can go" "Stop serving OpenWrt $NB_OPENWRT_VERSION." "$out"
# Alpine with two versions: one of them can go
sed 's/3\.25\.0/3.23.5/g; s/v3\.25/v3.23/g' $R/share/versions.d/alpine-$NB_ALPINE_VERSION.conf \
    > $ROOT/serve/versions/alpine-3.23.5.conf
out=$($N -r $ROOT -n os remove alpine 3.23.5 2>&1)
expect "os remove -n: an older Alpine, with OpenWrt served" "Stop serving Alpine 3.23.5." "$out"
rm $ROOT/serve/versions/alpine-*.conf $ROOT/serve/versions/openwrt-*.conf
refuse "os: an action it does not know" "usage: netboot os" $N -r $ROOT os move ubuntu
mv $ROOT/serve/versions/oel9-$NB_OEL_VERSION.conf $T/oel.keep
refuse "os remove: all that netboot serves" "is all that netboot serves. To start again: doas netboot reset" \
    $N -r $ROOT -n os remove ubuntu
mv $T/oel.keep $ROOT/serve/versions/oel9-$NB_OEL_VERSION.conf
rm -r $ROOT/serve

print "== more than one version of an OS (Phase 12, 2.8.0; 3.0.0: each its own)"
# Each OS in two releases (Oracle Linux has one, 9): the repository's, and
# Ubuntu 24.04.4 and Alpine 3.23.5 (OpenBSD: 8.0 and 7.9 are the
# repository's), with stand-in downloads
MR=$T/mrecs
mkdir $MR && cp $R/share/versions.d/*.conf $MR/
sed 's/26\.04\.1/24.04.4/g; s|/26\.04/|/24.04/|g' $R/share/versions.d/ubuntu-$NB_UBUNTU_VERSION.conf > $MR/ubuntu-24.04.4.conf
sed 's/3\.25\.0/3.23.5/g; s/v3\.25/v3.23/g' $R/share/versions.d/alpine-$NB_ALPINE_VERSION.conf > $MR/alpine-3.23.5.conf
standin ubuntu 24.04.4
standin alpine 3.23.5
out=$($N -r $ROOT build -s $MR $T/multi 2>&1); st=$?
[ $st = 0 ] && expect "build: each version" \
    "  OpenBSD 8.0, 7.9; Ubuntu $NB_UBUNTU_VERSION, 24.04.4; Oracle Linux $NB_OEL_VERSION; Alpine $NB_ALPINE_VERSION, 3.23.5" \
    "$out" || fail "build with two versions of each: exit $st: $out"
case $out in *missing*) fail "build with two versions of each: missing: $out" ;; *) pass "build: each version linked" ;; esac
[ -z "$(ls $T/multi/www/*.ipxe | grep -v '/boot\.ipxe$')" ] &&
    pass "two versions: no script for each version" || fail "iPXE scripts: $(ls $T/multi/www/*.ipxe)"
# 2.14.0: OpenBSD has no -i; boot.conf names each version's bsd.rd for an
# install by hand at the boot> prompt
b=$(cat $T/multi/tftp/etc/boot.conf)
expect "boot.conf: the newest OpenBSD by hand" "echo To install type boot tftp:bsd.rd" "$b"
expect "boot.conf: another OpenBSD version by hand" "echo To install 7.9 type boot tftp:openbsd/7.9/bsd.rd" "$b"
[ -z "$(long_echo $T/multi/tftp/etc/boot.conf)" ] && pass "boot.conf with 7.9: echo lines of 6 words or fewer" ||
    fail "boot.conf with 7.9: echo lines too long: $(long_echo $T/multi/tftp/etc/boot.conf)"
print -r -- "$b" | grep '^echo' | grep -q '[,()]' && fail "boot.conf with 7.9: echo with , or ( )" ||
    pass "boot.conf with 7.9: echo lines without , or ( )"
[ -f $T/multi/tftp/openbsd/7.9/bsd.rd ] && [ -f $T/multi/tftp/openbsd/8.0/bsd.rd ] &&
    [ -f $T/multi/www/pub/OpenBSD/7.9/amd64/site79.tgz ] && [ -f $T/multi/tftp/bsd.rd ] &&
    pass "OpenBSD: each version's bsd.rd, sets and site set" || fail "OpenBSD files in $T/multi"
out=$($N -r $ROOT $PROD check $T/multi 2>&1); st=$?
[ $st = 0 ] && expect "check: a folder with two versions of each passes" "passes every check" "$out" ||
    fail "check multi: exit $st: $out"
rm $T/multi/tftp/openbsd/7.9/bsd.rd
refuse "check: a file of a version is missing" "tftp/openbsd/7.9/bsd.rd" $N -r $ROOT $PROD check $T/multi
ln $D/openbsd/7.9/amd64/bsd.rd $T/multi/tftp/openbsd/7.9/bsd.rd
# install: the record's (here the inventory's) version
print "pilot ubuntu@24.04.4 sda" > $T/inv-v
out=$($N -r $ROOT -c $T/dhcpd.conf -i $T/inv-v install -y -t $T/multi pilot 2>&1); st=$?
[ $st = 0 ] && expect "install: another version" "waits to install Ubuntu 24.04.4" "$out" || fail "install 24.04.4: exit $st: $out"
expect "install: the host's script names its version's folder" 'set dir ${base}/ubuntu/24.04.4' \
    "$(cat $T/multi/www/hosts/52-54-00-4e-42-61.ipxe)"
expect "install: and its version's ISO" 'url=${dir}/ubuntu-24.04.4-live-server-amd64.iso' \
    "$(cat $T/multi/www/hosts/52-54-00-4e-42-61.ipxe)"
out=$($N -r $ROOT $PROD check $T/multi 2>&1); st=$?
[ $st = 0 ] && pass "check: a host that waits with another version" || fail "check multi armed: exit $st: $out"
expect "install: the version in the host's install" "version=24.04.4" "$(cat $T/multi/.armed/pilot)"
$N -r $ROOT -c $T/dhcpd.conf -i $T/inv-v cancel -t $T/multi pilot > /dev/null 2>&1
# A release names its point release: 24.04 is 24.04.4
print "pilot ubuntu@24.04 sda" > $T/inv-v
out=$($N -r $ROOT -c $T/dhcpd.conf -i $T/inv-v install -y -t $T/multi pilot 2>&1); st=$?
[ $st = 0 ] && expect "install: a release, its point release" "waits to install Ubuntu 24.04.4" "$out" ||
    fail "install 24.04: exit $st: $out"
$N -r $ROOT -c $T/dhcpd.conf -i $T/inv-v cancel -t $T/multi pilot > /dev/null 2>&1
print "pilot ubuntu@22.04.5 sda" > $T/inv-v
refuse "install: a release that the folder lacks" \
    "pilot: netboot serves no Ubuntu 22.04 (it serves $NB_UBUNTU_VERSION, 24.04.4). Add it: doas netboot os add ubuntu 22.04.5" \
    $N -r $ROOT -c $T/dhcpd.conf -i $T/inv-v install -y -t $T/multi pilot
# OpenBSD 7.9: its boot.conf names its bsd.rd, its install.conf its sets
sed 's|filename "bios/auto_install"|filename "obsd-bios/auto_install"|' $T/dhcpd.conf > $T/dhcpd-obsd.conf
print "pilot openbsd@7.9 sd0" > $T/inv-v
out=$($N -r $ROOT -c $T/dhcpd-obsd.conf -i $T/inv-v install -y -t $T/multi pilot 2>&1); st=$?
[ $st = 0 ] && expect "install: OpenBSD 7.9" "waits to install OpenBSD 7.9" "$out" || fail "install OpenBSD 7.9: exit $st: $out"
expect "install: boot.conf boots 7.9's bsd.rd" "set image openbsd/7.9/bsd.rd" "$(cat $T/multi/tftp/192.168.10.61/etc/boot.conf)"
expect "install: install.conf takes 7.9's sets" "Server directory = pub/OpenBSD/7.9/amd64" \
    "$(cat $T/multi/www/obsd-bios/52:54:00:4e:42:61-install.conf)"
expect "install: OpenBSD 7.9's site set" "Checksum test for site79.tgz failed" \
    "$(cat $T/multi/www/obsd-bios/52:54:00:4e:42:61-install.conf)"
$N -r $ROOT -c $T/dhcpd-obsd.conf -i $T/inv-v cancel -t $T/multi pilot > /dev/null 2>&1
print "pilot openbsd sd0" > $T/inv-v
$N -r $ROOT -c $T/dhcpd-obsd.conf -i $T/inv-v install -y -t $T/multi pilot > /dev/null 2>&1
expect "install: no version: the newest OpenBSD's bsd.rd" "set image openbsd/8.0/bsd.rd" \
    "$(cat $T/multi/tftp/192.168.10.61/etc/boot.conf)"
$N -r $ROOT -c $T/dhcpd-obsd.conf -i $T/inv-v cancel -t $T/multi pilot > /dev/null 2>&1
# Each host gets its own version's paths, never the other's
for ov in alpine@3.23.5:alpine/3.23.5:alpine/$NB_ALPINE_VERSION alpine:alpine/$NB_ALPINE_VERSION:alpine/3.23.5 \
    ubuntu:ubuntu/$NB_UBUNTU_VERSION:ubuntu/24.04.4; do
	set -- $(print $ov | tr : ' ')
	print "pilot $1 sda" > $T/inv-v
	out=$($N -r $ROOT -c $T/dhcpd.conf -i $T/inv-v install -y -t $T/multi pilot 2>&1); st=$?
	f=$T/multi/www/hosts/52-54-00-4e-42-61.ipxe
	if [ $st = 0 ] && grep -q "^set dir \${base}/$2\$" $f && ! grep -q "/$3" $f; then
		pass "install $1: the host's script names $2 only"
	else
		fail "install $1: exit $st: $out: $(grep dir $f 2>&1)"
	fi
	$N -r $ROOT -c $T/dhcpd.conf -i $T/inv-v cancel -t $T/multi pilot > /dev/null 2>&1
done
# Alpine's packages after the install: its version's mirror
print "pilot alpine@3.23.5 sda" > $T/inv-v
$N -r $ROOT -c $T/dhcpd.conf -i $T/inv-v install -y -t $T/multi pilot > /dev/null 2>&1
mkdir -p $T/apk && tar -xzf $T/multi/www/alpine/hosts/52-54-00-4e-42-61.apkovl.tar.gz -C $T/apk
expect "install alpine@3.23.5: its mirror" "/alpine/v3.23/main" "$(cat $T/apk/etc/local.d/netboot-install.start)"
grep -q "v${NB_ALPINE_VERSION%.*}" $T/apk/etc/local.d/netboot-install.start &&
    fail "install alpine@3.23.5: the newest's mirror too" || pass "install alpine@3.23.5: not the newest's mirror"
rm -rf $T/apk
$N -r $ROOT -c $T/dhcpd.conf -i $T/inv-v cancel -t $T/multi pilot > /dev/null 2>&1

# What netboot serves, with two versions of each
ln -s $T/multi $ROOT/serve
out=$($N -r $ROOT versions -l 2>&1)
print -r -- "$out" | grep -qE '^Ubuntu +24\.04\.4 +yes +- +[0-9]+$' &&
    pass "versions -l: a version that the repository does not list" || fail "versions -l, 24.04.4: $out"
mkdir -p $D/ubuntu/24.04.1
out=$($N -r $ROOT clean -n 2>&1)
case $out in *"$D/ubuntu/24.04.4"*|*"$D/openbsd/7.9"*) fail "clean would remove a version that netboot serves: $out" ;;
*) expect "clean: a download that no version uses goes" "$D/ubuntu/24.04.1" "$out" ;; esac
rmdir $D/ubuntu/24.04.1
# os remove with a version
refuse "os remove: a release that netboot does not serve" "netboot does not serve Ubuntu 22.04.5" \
    $N -r $ROOT -n os remove ubuntu 22.04.5
out=$($N -r $ROOT -n os remove ubuntu 24.04 2>&1)
expect "os remove -n: a release, its point release" "Stop serving Ubuntu 24.04.4." "$out"
# add's lists with the versions (2.8.2): the OS list names each version,
# and an OS with more than one gets a list of its versions
out=$(printf 'lab30\n1\n52:54:00:aa:bb:30\n\n1\n2\n' | NA -n add 2>&1)
print -r -- "$out" | grep -qxF "  1  Ubuntu        $NB_UBUNTU_VERSION, 24.04.4" &&
    pass "add: the OS list names each version" || fail "add's OS list: $out"
expect "add: the version list" "Ubuntu version:" "$out"
print -r -- "$out" | grep -qxF "  1  $NB_UBUNTU_VERSION (default)" &&
    print -r -- "$out" | grep -qxF "  2  24.04.4" &&
    pass "add: the versions as a column, the newest the default" || fail "add's version list: $out"
refuse "add -v: a version that netboot does not serve" "Ubuntu 22.04.5: netboot serves $NB_UBUNTU_VERSION, 24.04.4 only" \
    NA -n add -y -n lab31 -m 52:54:00:aa:bb:31 -f bios -o ubuntu -v 22.04.5 -A no
out=$(NA -n add -y -n lab32 -m 52:54:00:aa:bb:32 -f bios -o ubuntu -v 24.04.4 -A no 2>&1)
expect "add -v: another version that netboot serves" "Ubuntu 24.04.4 (ubuntu-server-minimal) on" "$out"
# versions: what is served
out=$($N -r $ROOT versions 2>&1)
expect "versions: what netboot serves" "netboot serves these versions:" "$out"
print -r -- "$out" | grep -qxF "  Ubuntu        $NB_UBUNTU_VERSION, 24.04.4" &&
    pass "versions: each OS's versions, the newest first" || fail "versions, served: $out"
expect "versions: those that the repository lacks" \
    "would not serve Ubuntu 24.04.4, Alpine 3.23.5." "$(print -r -- "$out" | tr '\n' ' ')"
# install -v (3.0.0): another release for a host, kept in its record
NA add -y -n lab40 -m 52:54:00:aa:bb:40 -f bios -o ubuntu -A no > /dev/null 2>&1
cp $ROOT/hosts/lab40 $T/lab40.rec
out=$(NA -n install -v 24.04 lab40 2>&1); st=$?
[ $st = 0 ] && expect "install -n -v: would change the record" "would change lab40's record: Ubuntu 24.04" "$out" ||
    fail "install -n -v: exit $st: $out"
expect "install -n -v: that version" "Install Ubuntu 24.04.4 on lab40" "$out"
cmp -s $ROOT/hosts/lab40 $T/lab40.rec && pass "install -n -v: the record is the same" ||
    fail "install -n -v changed the record: $(cat $ROOT/hosts/lab40)"
out=$(NA install -y -v 24.04.4 lab40 2>&1); st=$?
[ $st = 0 ] && expect "install -v: the record names the release" "lab40's record: Ubuntu 24.04 from now on." "$out" ||
    fail "install -v: exit $st: $out"
[ "$(rec lab40 version)" = 24.04 ] && pass "install -v: version=24.04 in the record" ||
    fail "install -v: record: $(cat $ROOT/hosts/lab40)"
expect "install -v: its install, that version" "version=24.04.4" "$(cat $T/multi/.armed/lab40)"
NA cancel lab40 > /dev/null 2>&1
out=$(NA -n install lab40 2>&1)
expect "install: the record's release from then on" "Install Ubuntu 24.04.4 on lab40" "$out"
refuse "install -v: a release that netboot does not serve" \
    "netboot serves no Ubuntu 22.04 (it serves $NB_UBUNTU_VERSION, 24.04.4). Add it: doas netboot os add ubuntu 22.04" \
    NA -n install -v 22.04 lab40
NA remove -y lab40 > /dev/null 2>&1
rm $ROOT/serve

print "== reset (Phase 13, 2.9.0; 3.0.0: 7 parts)"
# A netboot folder with each part: what netboot serves, with a host that
# waits to install and a version served before, the rehearsal folder,
# downloads, logs, a record; dhcpd, rcctl
# and unboundtool are stand-ins
RS=$T/rs
mkdir -p $T/rsave
rs_setup() {
	rm -rf $RS
	mkdir -p $RS/hosts $RS/logs $RS/stage
	cp -RP $ROOT/dl $RS/dl
	print iso > $RS/dl/iso/x.iso
	$N -r $RS build $RS/serve > /dev/null 2>&1
	mkdir $RS/serve/versions.old $RS/serve/www/ubuntu/26.04.0
	sed 's/26\.04\.1/26.04.0/g' $R/share/versions.d/ubuntu-26.04.1.conf > $RS/serve/versions.old/ubuntu-26.04.0.conf
	print "GET /x" > $RS/logs/access.log
	print "os=ubuntu\nmac=52:54:00:aa:bb:50\ndisk=auto" > $RS/hosts/rs1
	cp $T/dhcpd.conf $RS/dhcpd.conf
	RSN install -y pilot > /dev/null 2>&1
	: > $A/log
}
RSN() {
	env NB_DHCPD=$A/bin/dhcpd NB_RCCTL=$A/bin/rcctl NB_UNBOUNDTOOL=$A/bin/unboundtool \
	    NB_SAVE_DIR=$T/rsave $N -r $RS -c $RS/dhcpd.conf -i $T/inventory "$@"
}
rs_setup
[ -f $RS/serve/.armed/pilot ] && pass "reset: the test folder has a host that waits" || fail "reset setup: pilot does not wait"
out=$(RSN reset -n -a 2>&1); st=$?
[ $st = 0 ] && expect "reset -n -a: each part, yes" "7  Empty the logs (logs: " "$out" || fail "reset -n -a: exit $st: $out"
expect "reset -n: the installs that wait" "  1  Cancel the installs that wait to start (1: pilot): yes" "$out"
expect "reset -n: the hosts" "(2: pilot rs1)" "$out"
expect "reset -n: the rehearsal folder and what was served before" \
    "  4  Remove the rehearsal folder and the versions served before (2): yes" "$out"
expect "reset -n: changes nothing" "Check only (-n): nothing has changed." "$out"
[ -d $RS/serve ] && [ -d $RS/dl ] && [ -f $RS/hosts/rs1 ] && pass "reset -n: nothing removed" ||
    fail "reset -n removed something"
refuse "reset -y alone chooses nothing" "give -a too" RSN reset -y
# Only part 4
out=$(printf 'n\nn\nn\ny\nn\nn\nn\nreset\n' | RSN reset 2>&1); st=$?
[ $st = 0 ] && [ ! -e $RS/stage ] && [ -d $RS/serve ] &&
    [ ! -e $RS/serve/versions.old/ubuntu-26.04.0.conf ] && [ ! -e $RS/serve/www/ubuntu/26.04.0 ] &&
    [ -d $RS/dl ] && pass "reset: one part, the rehearsal folder and the old files" || fail "reset, part 4: exit $st: $out"
expect "reset: a version served before" "  removed:    Ubuntu 26.04.0" "$out"
[ ! -e $RS/serve/.lock ] && pass "reset: no lock is left" || fail "reset left $RS/serve/.lock"
# A wrong word changes nothing (part 4 has nothing now: 6 questions)
out=$(printf 'y\ny\ny\ny\ny\ny\nyes\n' | RSN reset 2>&1); st=$?
[ $st = 1 ] && expect "reset: anything but \"reset\" changes nothing" "nothing changed" "$out" ||
    fail "reset, wrong word: exit $st: $out"
[ -d $RS/serve ] && [ -f $RS/hosts/rs1 ] && [ -f $RS/serve/.armed/pilot ] && pass "reset: after a wrong word, all is there" ||
    fail "reset changed something after a wrong word"
# Part 2: out of netboot, the records saved first, the hosts stay in dhcpd
rs_setup
out=$(printf 'n\ny\nn\nn\nn\nn\nn\nreset\n' | RSN reset 2>&1); st=$?
[ $st = 0 ] && [ ! -e $RS/hosts/rs1 ] && pass "reset: the records go" || fail "reset, hosts: exit $st: $out"
f=$(ls $T/rsave/netboot-hosts.* 2>/dev/null | tail -1)
[ -n "$f" ] && grep -q '^== rs1$' "$f" && [ "$(stat -f %OLp "$f")" = 600 ] &&
    pass "reset: the records are saved first, only for root" || fail "reset: no saved records in $T/rsave"
[ -z "$(dhcptool hosts -b -f $RS/dhcpd.conf | awk '$1 == "pilot"')" ] &&
    [ -n "$(dhcptool hosts -f $RS/dhcpd.conf | awk '$1 == "pilot"')" ] &&
    pass "reset: no boot file, but the host stays in dhcpd.conf" || fail "reset: dhcpd.conf: $(cat $RS/dhcpd.conf)"
expect "reset: dhcpd restarts once" "rcctl restart dhcpd" "$(cat $A/log)"
[ "$(grep -c 'restart dhcpd' $A/log)" = 1 ] && pass "reset: one restart of dhcpd" ||
    fail "reset: dhcpd restarted $(grep -c 'restart dhcpd' $A/log) times"
# -ay: every part, no question. The save names of this second and the
# next ones are there already, as after a reset in the same second: reset
# saves to a new name, and does not die after it cancelled (2.9.1)
rs_setup
now=$(date +%s)
for s in 0 1 2 3 4 5; do
	: > $T/rsave/netboot-hosts.$(date -r $((now + s)) +%Y-%m-%d-%H%M%S)
done
out=$(RSN reset -ay < /dev/null 2>&1); st=$?
keep "$out"
expect "reset -ay: a save name that is there already gets .1" "save the host records to $T/rsave/netboot-hosts.20" "$out"
case $out in *"is there already"*) fail "reset -ay: died on a save name that is there: $out" ;;
*) pass "reset -ay: no stop on a save name that is there" ;; esac
f=$(print "$out" | sed -n 's/^  save the host records to //p')
[ -n "$f" ] && [ -s "$f" ] && case $f in *.1) true ;; *) false ;; esac &&
    pass "reset -ay: the records go to a new name ($f)" || fail "reset -ay: saved to \"$f\""
[ $st = 0 ] && [ ! -e $RS/serve ] && [ ! -e $RS/dl ] && [ ! -s $RS/logs/access.log ] && [ -f $RS/logs/access.log ] &&
    [ ! -e $RS/stage ] && pass "reset -ay: every part, without a question" ||
    fail "reset -ay: exit $st: $out"
[ -z "$(dhcptool hosts -f $RS/dhcpd.conf | awk '$1 == "pilot"')" ] &&
    pass "reset -ay: the host is out of dhcpd.conf" || fail "reset -ay: pilot still in dhcpd.conf"
expect "reset -ay: unbound gets the hosts again" "unboundtool import -y" "$(cat $A/log)"
expect "reset -ay: tftpd stops with what it serves" "rcctl stop tftpd" "$(cat $A/log)"
expect "reset -ay: the install that waits is cancelled first" "pilot no longer waits to install: reset" "$out"
expect "reset -ay: what is next" "netboot serves nothing now. To start again: doas netboot init -s $f" "$out"
# Nothing chosen
rs_setup
out=$(printf 'n\nn\nn\nn\nn\nn\nn\n' | RSN reset 2>&1)
expect "reset: nothing chosen" "nothing chosen: nothing changed" "$out"
# 2.9.2, as on this server: no rehearsal folder and nothing served before, and
# parts 1 and 6. A part with nothing to do is not asked; reset says what
# netboot serves, and that it needs the downloads again
rs_setup
rm -r $RS/stage $RS/serve/versions.old/* $RS/serve/www/ubuntu/26.04.0
# 1 y, 2 n, 3 n, (4 not asked), 5 n, 6 y, 7 n
out=$(printf 'y\nn\nn\nn\ny\nn\nreset\n' | RSN reset 2>&1); st=$?
[ $st = 0 ] && [ -d $RS/serve ] && [ ! -e $RS/dl ] && [ -s $RS/logs/access.log ] && [ ! -e $RS/serve/.armed/pilot ] &&
    pass "reset: parts 1 and 6, with part 4 not asked" || fail "reset 1, 6: exit $st: $out"
expect "reset: a part with nothing to do says so" \
    "  4  Remove the rehearsal folder and the versions served before: there are none" "$out"
case $out in *"(0)"*) fail "reset: asks a part with nothing to do: $out" ;;
*) pass "reset: no question for a part with nothing to do" ;; esac
expect "reset: what netboot still serves" "netboot now serves: OpenBSD " "$out"
expect "reset: the downloads are gone: fetch" "download them again: doas netboot fetch" "$out"
out=$(RSN reset -n -a 2>&1)
expect "reset -a: no downloads" "  6  Remove the downloads: there are none" "$out"
expect "reset -a: no install waits" "  1  Cancel the installs that wait to start: there are none" "$out"
# Only the logs went: what netboot serves stays, and nothing more is said
rs_setup
out=$(printf 'n\nn\nn\nn\nn\nn\ny\nreset\n' | RSN reset 2>&1)
case $out in *"reset done."*"serves"*) fail "reset, logs only: says more: $out" ;;
*"reset done."*) pass "reset, logs only: nothing more to say" ;;
*) fail "reset, logs only: $out" ;; esac
# 2.10.1, as on this server: no install waits, nothing old; parts 5 and 6. The
# summary said that a folder stays with its links, though part 5 took it
rs_setup
RSN cancel pilot > /dev/null 2>&1
rm -r $RS/stage $RS/serve/versions.old/* $RS/serve/www/ubuntu/26.04.0
# 1 and 4 not asked; 2 n, 3 n, 5 y, 6 y, 7 n
out=$(printf 'n\nn\ny\ny\nn\n' | RSN reset -n 2>&1)
expect "reset: parts 5 and 6 chosen" "remove $RS/dl (" "$out"
case $out in *"cancel the installs"*) fail "reset: names a cancel with no install that waits: $out" ;;
*) pass "reset: no cancel line with no install that waits" ;; esac
case $out in *"keeps its links"*) fail "reset: says a folder stays, but part 5 takes it: $out" ;;
*) pass "reset: no note on links when no folder stays" ;; esac
# Part 6 alone: what netboot serves stays, with its links
out=$(printf 'n\nn\nn\ny\nn\n' | RSN reset -n 2>&1)
expect "reset: the note on links when the folder stays" "(what netboot serves keeps its links to them: less space is freed)" "$out"

print "== os remove and undo (3.0.0: in place, each change undone, and again)"
rs_setup
refuse "undo: no change yet" "there is nothing to undo" RSN undo -n
# OpenBSD 7.9 goes: its record to versions.old, its files stay for undo
out=$(RSN os remove -y openbsd 7.9 2>&1); st=$?
keep "$out"
[ $st = 0 ] && expect "os remove: says what it does" "Stop serving OpenBSD 7.9." "$out" || fail "os remove openbsd 7.9: exit $st: $out"
expect "os remove: how to go back" "Back to before: doas netboot undo." "$out"
[ -f $RS/serve/versions.old/openbsd-7.9.conf ] && [ ! -e $RS/serve/versions/openbsd-7.9.conf ] &&
    [ -f $RS/serve/tftp/openbsd/7.9/bsd.rd ] && pass "os remove: the record goes to versions.old; the files stay" ||
    fail "os remove: $(ls $RS/serve/versions $RS/serve/versions.old)"
[ "$(tail -1 $RS/serve/changes | cut -d' ' -f2-)" = "remove openbsd 7.9" ] && pass "os remove: the change is written" ||
    fail "os remove: changes: $(cat $RS/serve/changes)"
grep -q 'openbsd/7.9/bsd.rd' $RS/serve/tftp/etc/boot.conf && fail "os remove: boot.conf names 7.9 still" ||
    pass "os remove: boot.conf names 7.9 no more"
out=$(RSN check $RS/serve 2>&1); st=$?
[ $st = 0 ] && pass "os remove: the folder passes check" || fail "check after os remove: exit $st: $out"
out=$(RSN undo -n 2>&1); st=$?
keep "$out"
[ $st = 0 ] && expect "undo -n: the last change" "The last change: netboot stopped serving OpenBSD 7.9." "$out" ||
    fail "undo -n: exit $st: $out"
expect "undo -n: what it would do" "Undo: serve OpenBSD 7.9 again." "$out"
expect "undo -n: changes nothing" "Check only (-n): nothing has changed." "$out"
[ -f $RS/serve/versions.old/openbsd-7.9.conf ] && pass "undo -n: nothing moved" || fail "undo -n moved the record"
out=$(RSN undo -y 2>&1); st=$?
[ $st = 0 ] && [ -f $RS/serve/versions/openbsd-7.9.conf ] && [ ! -e $RS/serve/versions.old/openbsd-7.9.conf ] &&
    pass "undo: OpenBSD 7.9 is served again" || fail "undo of a remove: exit $st: $out"
expect "undo: says that undo again redoes" "(netboot undo again makes the change again.)" "$out"
expect "undo: boot.conf names 7.9 again" "openbsd/7.9/bsd.rd" "$(cat $RS/serve/tftp/etc/boot.conf)"
[ "$(tail -1 $RS/serve/changes | cut -d' ' -f2-)" = "add openbsd 7.9" ] && pass "undo: writes the change it made" ||
    fail "undo: changes: $(cat $RS/serve/changes)"
out=$(RSN undo -y 2>&1); st=$?
[ $st = 0 ] && expect "undo again: the change again" "The last change: netboot serves OpenBSD 7.9 too." "$out" &&
    [ -f $RS/serve/versions.old/openbsd-7.9.conf ] || fail "undo of an add: exit $st: $out"
RSN undo -y > /dev/null 2>&1
[ -f $RS/serve/versions/openbsd-7.9.conf ] && pass "undo a third time: served again" || fail "undo a third time"
# An update: Ubuntu 26.04.0 in place of 26.04.1 (written as update writes
# it). A host that waits with 26.04.1 stops the undo.
( D=$RS/dl; standin ubuntu 26.04.0 )
sed 's/26\.04\.1/26.04.0/g' $R/share/versions.d/ubuntu-26.04.1.conf > $RS/serve/versions.old/ubuntu-26.04.0.conf
rmdir $RS/serve/www/ubuntu/26.04.0
print "2026-01-02-000000 update ubuntu 26.04.0 26.04.1" >> $RS/serve/changes
refuse "undo: not while a host waits with the version it takes out" \
    "pilot waits to install Ubuntu 26.04.1: let it install, or cancel its install" RSN undo -n
RSN cancel pilot > /dev/null 2>&1
out=$(RSN undo -y 2>&1); st=$?
[ $st = 0 ] && expect "undo of an update" "Undo: serve Ubuntu 26.04.0 again, in place of 26.04.1." "$out" ||
    fail "undo of an update: exit $st: $out"
[ -f $RS/serve/versions/ubuntu-26.04.0.conf ] && [ -f $RS/serve/versions.old/ubuntu-26.04.1.conf ] &&
    [ ! -e $RS/serve/versions/ubuntu-26.04.1.conf ] && [ -d $RS/serve/www/ubuntu/26.04.0/casper ] &&
    pass "undo of an update: the old point release in place of the new" || fail "undo of an update: $(ls $RS/serve/versions)"
[ "$(tail -1 $RS/serve/changes | cut -d' ' -f2-)" = "update ubuntu 26.04.1 26.04.0" ] &&
    pass "undo of an update: written as an update" || fail "undo of an update: changes: $(cat $RS/serve/changes)"
[ -z "$(find $RS/serve \( -name '.*.new' -o -name '.*.gone' -o -name '.new.*' \) -print)" ] &&
    pass "undo: no file left under a temporary name" ||
    fail "undo left: $(find $RS/serve \( -name '.*.new' -o -name '.*.gone' -o -name '.new.*' \) -print)"
out=$(RSN check $RS/serve 2>&1); st=$?
[ $st = 0 ] && pass "undo: the folder passes check" || fail "check after undo: exit $st: $out"
out=$(RSN install -y pilot 2>&1)
expect "install: the host gets the point release served now" "waits to install Ubuntu 26.04.0" "$out"
RSN cancel pilot > /dev/null 2>&1
out=$(RSN clean -n 2>&1)
case $out in *"Ubuntu 26.04.1"*) fail "clean would remove what undo needs: $out" ;;
*) pass "clean: what undo needs stays" ;; esac
mv $RS/serve/versions.old/ubuntu-26.04.1.conf $T/u.keep
refuse "undo: what clean has removed" "netboot clean has removed Ubuntu 26.04.1: undo cannot serve it again" RSN undo -n
mv $T/u.keep $RS/serve/versions.old/ubuntu-26.04.1.conf
chmod a-w $RS/serve
refuse "undo needs root" "run it as root" RSN undo -y
refuse "os remove needs root" "run it as root" RSN os remove -y openbsd 7.9
chmod u+w $RS/serve
# The lock: one run at a time changes the folder; one that ended without
# taking its lock away (its pid is gone) does not stop the next
sleep 30 &
pid=$!
mkdir $RS/serve/.lock && print $pid > $RS/serve/.lock/pid
out=$(NB_LOCK_SECONDS=1 RSN os remove -y openbsd 7.9 2>&1); st=$?
[ $st = 1 ] && expect "the lock: another run changes the folder" \
    "another run of netboot changes $RS/serve now (pid $pid): try again when it has ended" "$out" ||
    fail "lock: exit $st: $out"
[ -f $RS/serve/versions/openbsd-7.9.conf ] && pass "the lock: nothing changed" || fail "the lock: os remove went on"
kill $pid; wait $pid 2>/dev/null
out=$(NB_LOCK_SECONDS=1 RSN os remove -y openbsd 7.9 2>&1); st=$?
[ $st = 0 ] && [ -f $RS/serve/versions.old/openbsd-7.9.conf ] && [ ! -e $RS/serve/.lock ] &&
    pass "the lock: a lock whose run is gone is taken over, and taken away at the end" ||
    fail "lock, stale: exit $st: $out"
refuse "promote is not a command" 'no command "promote"' RSN promote

print "== refresh (3.0.0): netboot's own files, made again in place"
rs_setup
out=$(RSN refresh -n 2>&1); st=$?
[ $st = 0 ] && expect "refresh -n: nothing to do" "netboot's own files are up to date." "$out" || fail "refresh -n: exit $st: $out"
print "# older" >> $RS/serve/tftp/etc/boot.conf
c=$NB_IPXE_COMMIT
rm $RS/dl/ipxe/$c/undionly.kpxe && print "a newer iPXE" > $RS/dl/ipxe/$c/undionly.kpxe
out=$(RSN refresh -n 2>&1)
keep "$out"
expect "refresh -n: a file that differs" "  would replace: tftp/etc/boot.conf" "$out"
expect "refresh -n: a newer download" "  would replace: tftp/undionly.kpxe" "$out"
out=$(RSN check $RS/serve 2>&1)
expect "check: says to refresh" "FAIL  tftp/etc/boot.conf is older than netboot: doas netboot refresh" "$out"
out=$(RSN refresh 2>&1); st=$?
[ $st = 0 ] && expect "refresh: replaces it" "  replaced:   tftp/etc/boot.conf" "$out" || fail "refresh: exit $st: $out"
[ $RS/serve/tftp/undionly.kpxe -ef $RS/dl/ipxe/$c/undionly.kpxe ] && pass "refresh: the newer download is linked" ||
    fail "refresh: tftp/undionly.kpxe is not the download"
grep -q '^# older' $RS/serve/tftp/etc/boot.conf && fail "refresh: boot.conf is the old one" || pass "refresh: boot.conf is made again"
[ -z "$(find $RS/serve \( -name '.*.new' -o -name '.*.gone' -o -name '.new.*' \) -print)" ] && [ ! -e $RS/serve/.lock ] &&
    pass "refresh: no file under a temporary name, no lock" || fail "refresh left files: $(ls -a $RS/serve)"
out=$(RSN refresh 2>&1)
expect "refresh: then nothing to do" "netboot's own files are up to date." "$out"
chmod a-w $RS/serve
refuse "refresh needs root" "run it as root" RSN refresh
chmod u+w $RS/serve

print "== the home screen: netboot with no command (Phase 15.4, 2.12.0)"
HR=$T/home
mkdir -p $HR/bin $HR/tmp
cp -RP $ROOT/dl $HR/dl
mkdir -p $HR/dl/iso
cat > $HR/dhcpd.conf <<EOF
subnet 192.168.10.0 netmask 255.255.255.0 {
	host pilot {
		hardware ethernet 52:54:00:4e:42:61;
		fixed-address 192.168.10.61;
		next-server 192.168.10.1;
		filename "bios/auto_install";
	}
}
EOF
# Stand-ins: rcctl check (a service in RCCTL_DOWN does not run), and df
# (DF_FREE kilobytes free, DF_USED per cent used)
cat > $HR/bin/rcctl <<'EOF'
#!/bin/sh
case " $RCCTL_DOWN " in *" $2 "*) echo "$2(failed)"; exit 1 ;; esac
echo "$2(ok)"
EOF
cat > $HR/bin/df <<'EOF'
#!/bin/sh
echo "Filesystem  1024-blocks       Used   Available Capacity Mounted on"
echo "/dev/sd0c     242205524  135486420   ${DF_FREE:-94608828}    ${DF_USED:-59}%   /var"
EOF
# 2.12.1: ps, for the runs of netboot that go on: the lines in PS_LINES
cat > $HR/bin/ps <<'EOF'
#!/bin/sh
[ -z "$PS_LINES" ] || printf '%s\n' "$PS_LINES"
EOF
chmod 755 $HR/bin/rcctl $HR/bin/df $HR/bin/ps
PS_LINES=""
HN() {	# HN ARGS: netboot on the home screen's root, with the stand-ins
	env NB_RCCTL=$HR/bin/rcctl NB_DF=$HR/bin/df NB_PS=$HR/bin/ps NB_TMPDIR=$HR/tmp \
	    RCCTL_DOWN="${RCCTL_DOWN:-}" DF_FREE="${DF_FREE:-}" DF_USED="${DF_USED:-}" \
	    PS_LINES="$PS_LINES" $N -r $HR -c $HR/dhcpd.conf -i $T/inventory "$@" 2>&1
}
hrow() { print -r -- "$out" | grep -qE -- "$1"; }	# hrow ERE: a line of $out
out=$(HN); st=$?
keep "$out"
[ $st = 0 ] && expect "home, nothing served" "Serves        nothing yet" "$out" ||
    fail "home, nothing served: exit $st: $out"
expect "home, nothing served: the disk" "Disk          /var: 59% used, 96.9 GB free" "$out"
expect "home, nothing served: Next is init" "Next:         set up netboot: doas netboot init" "$out"
# 4.1.0: a folder above ROOT that this user cannot open (/usr/obj is 770)
# said "nothing yet", and that init was next
if [ "$(id -u)" != 0 ]; then
	mkdir -p $T/locked/netboot && chmod 000 $T/locked
	out=$(env NB_RCCTL=$HR/bin/rcctl NB_DF=$HR/bin/df NB_PS=$HR/bin/ps NB_TMPDIR=$HR/tmp \
	    $N -r $T/locked/netboot -c $HR/dhcpd.conf -i $T/inventory 2>&1); st=$?
	chmod 755 $T/locked
	[ $st = 0 ] && expect "home: a folder that the user cannot open" \
	    "Serves        not known: this user cannot open $T/locked" "$out" || fail "home, locked folder: exit $st: $out"
	case $out in *"netboot init"*) fail "home, locked folder: init is next: $out" ;;
	*) pass "home: a folder that the user cannot open: not init" ;; esac
fi
$N -r $HR build $HR/serve > /dev/null 2>&1
out=$(HN); st=$?
keep "$out"
[ $st = 0 ] && expect "home: what netboot serves" \
    "Serves        OpenBSD 8.0, 7.9; Ubuntu $NB_UBUNTU_VERSION; Oracle Linux" "$out" ||
    fail "home: exit $st: $out"
expect "home: the quick checks pass" "Checks        all pass" "$out"
hrow '^Hosts +pilot +- +-$' && pass "home: a host with no record and no install" || fail "home: no row for pilot: $out"
expect "home: not looked for updates yet" \
    "Updates       not looked for yet (each Monday): netboot update looks now" "$out"
case $out in *Next:*) fail "home: a Next row with nothing to do: $out" ;; *) pass "home: no Next row with nothing to do" ;; esac
out=$(HN status)
expect "status alone: the home screen" "Checks        all pass" "$out"
out=$(RCCTL_DOWN=httpd HN)
keep "$out"
expect "home: a service that does not run" "Checks        httpd does not run" "$out"
expect "home: Next starts it" "Next:         start httpd: doas rcctl start httpd" "$out"
# A host that waits to install, then one whose install has started
HN install -y pilot > /dev/null
out=$(HN)
keep "$out"
hrow "^Hosts +pilot +Ubuntu $NB_UBUNTU_VERSION +waits since " && pass "home: a host that waits to install" ||
    fail "home: pilot does not wait: $out"
expect "home: Next starts it" "Next:         start pilot from the network (often F12)," "$out"
expect "home: or from here" "              or start it from here: doas netboot wake pilot" "$out"
print "started=2026-12-04-100000\nstarted_epoch=1796378400" >> $HR/serve/.armed/pilot
out=$(HN)
keep "$out"
hrow '^Hosts +pilot +Ubuntu [0-9.]+ +started 4 Dec 10:00$' && pass "home: an install that has started" ||
    fail "home: pilot has not started: $out"
expect "home: Next follows it" "Next:         follow the install of pilot: netboot watch pilot" "$out"
HN cancel pilot > /dev/null
# The weekly look (update with no OS): only a newer version, of the last
# 14 days; a look that failed says why
now=$(date +%s)
print "checked_epoch=$now\nrelease_openbsd=$NB_OPENBSD_VERSION\npoint_ubuntu=26.04.99\nfailed_alpine=cannot download https://v.test/a" \
    > $HR/updates
out=$(HN)
keep "$out"
expect "home: a newer version" "Updates       Ubuntu 26.04.99 is out (as of " "$out"
expect "home: a look that failed, and why" "Alpine: could not look: cannot download https://v.test/a" "$out"
case $out in *"OpenBSD $NB_OPENBSD_VERSION is out"*) fail "home: a release that is served, as new: $out" ;;
*) pass "home: not a version that is served" ;; esac
expect "home: Next gets it" "Next:         get Ubuntu 26.04.99: doas netboot update ubuntu" "$out"
# 3.0.0: a new release, which comes beside the others
print "checked_epoch=$now\nrelease_openbsd=9.9" > $HR/updates
out=$(HN)
keep "$out"
expect "home: a new release" "Updates       OpenBSD 9.9 is out, a new release (as of " "$out"
expect "home: Next serves it too" "Next:         serve OpenBSD 9.9 too: doas netboot os add openbsd 9.9" "$out"
print "checked_epoch=$((now - 15 * 86400))\npoint_ubuntu=26.04.99" > $HR/updates
out=$(HN)
expect "home: no look in the last 14 days" "not looked for in the last 14 days: netboot update looks now" "$out"
case $out in *26.04.99*) fail "home: a version from a look of 15 days ago: $out" ;;
*) pass "home: no version from a look of 15 days ago" ;; esac
print "checked_epoch=$now\npoint_ubuntu=$NB_UBUNTU_VERSION" > $HR/updates
out=$(HN)
keep "$out"
expect "home: nothing newer" "Updates       none: each OS is at its newest version (as of " "$out"
# Little room on /var
out=$(DF_FREE=20000000 DF_USED=91 HN)
keep "$out"
expect "home: little room" "Disk          /var: 91% used, 20.5 GB free: too little for some new versions" "$out"
# Downloads that no version uses: clean removes them
expect "home: Next makes room" "Next:         make room: doas netboot clean" "$out"
# 4.1.0: clean only when it has something to remove (a new server with
# little room was told to clean). What clean would remove, aside: then
# nothing is next (a host has a record, nothing was left over).
mkdir $T/aside
HN clean -n | sed -n 's/^  [0-9.]*[KMG]*[[:space:]]*//p' > $T/aside.list
n=0
while read p; do n=$((n + 1)); mv "$p" $T/aside/$n; done < $T/aside.list
out=$(DF_FREE=20000000 DF_USED=91 HN)
[ -s $T/aside.list ] && expect "home: little room, nothing to clean: the disk" "too little for some new versions" "$out" ||
    fail "home: clean -n listed nothing: $(HN clean -n)"
case $out in *"Next:"*) fail "home: little room, nothing to clean, and a Next: $out
clean -n: $(HN clean -n)" ;;
*) pass "home: little room, nothing to clean: Next does not clean" ;; esac
n=0
while read p; do n=$((n + 1)); mv $T/aside/$n "$p"; done < $T/aside.list
rmdir $T/aside
# What stopped runs left; not a download, or a folder, of a run that goes on
print part > $HR/dl/iso/x.iso.part
touch -t 202601010000 $HR/dl/iso/x.iso.part
print part > $HR/dl/iso/y.iso.part
mkdir $HR/tmp/netboot-init.old $HR/tmp/netboot-init.new
touch -t 202601010000 $HR/tmp/netboot-init.old
out=$(HN)
keep "$out"
expect "home: a stopped download" "Left over     a stopped download: x.iso (1 MB)" "$out"
case $out in *y.iso*) fail "home: a download that runs, as left over: $out" ;;
*) pass "home: not a download that runs" ;; esac
expect "home: the folder of a stopped run" "a folder that a stopped netboot run left" "$out"
expect "home: Next removes them" "Next:         remove what was left over: doas netboot clean" "$out"
# 2.12.1: while a run of netboot goes on (os add, init, update ...), its
# download is not left over, and clean and reset wait for it. On the server,
# os add oel9 checked its 17 GB DVD for minutes without writing it: it
# looked stopped, and clean could have taken it.
PS_LINES="  4242     1 /bin/ksh /usr/local/sbin/netboot -r $HR os add oel9
  4243  4242 /bin/ksh /usr/local/sbin/netboot -r $HR os add oel9
  4244  4100 doas netboot -r $HR os add oel9
  4300     1 /bin/ksh /usr/local/sbin/netboot -r $T/elsewhere os add alpine
  4301     1 /bin/ksh /usr/local/sbin/netboot -r $HR hosts
  4302     1 /bin/ksh /usr/local/sbin/netboot os add ubuntu
  4303     1 vi /tmp/notes"
out=$(HN)
keep "$out"
expect "home: a run that goes on" "Running       netboot os add oel9" "$out"
[ "$(print -r -- "$out" | grep -c 'os add oel9$')" = 1 ] && pass "home: each run once" ||
    fail "home: a run more than once: $out"
case $out in *"add alpine"* | *"add ubuntu"* | *"netboot hosts"* | *notes*) fail "home: a run of another root, or one that changes nothing: $out" ;;
*) pass "home: only the runs on this root that download or change something" ;; esac
case $out in *x.iso*) fail "home: a download, as left over, while a run goes on: $out" ;;
*) pass "home: no stopped download while a run goes on" ;; esac
expect "home: the folder of a stopped run, still" "a folder that a stopped netboot run left" "$out"
expect "home: Next waits for the run" "Next:         wait for netboot os add oel9 to end" "$out"
refuse "clean waits for a run that goes on" "netboot os add oel9 runs now: clean when it has ended" HN clean -y
refuse "clean -n too" "netboot os add oel9 runs now: clean when it has ended" HN clean -n
refuse "reset waits for a run that goes on" "netboot os add oel9 runs now: reset when it has ended" HN reset -n
[ -f $HR/dl/iso/x.iso.part ] && [ -d $HR/tmp/netboot-init.old ] && pass "clean, refused: nothing removed" ||
    fail "clean removed something while a run went on"
PS_LINES="  4302     1 /bin/ksh /usr/local/sbin/netboot -r $HR init"
out=$(mv $HR/serve $HR/serve.away && HN; mv $HR/serve.away $HR/serve)
expect "home, nothing served, init runs: Next waits" "Next:         wait for netboot init to end" "$out"
PS_LINES=""
# What started a run is not another run: "doas netboot reset", and the
# shell that ssh starts for it, have the same words (2.12.1: reset stopped
# itself so). Here two parents named netboot, and the real ps.
mkdir -p $HR/wrap1 $HR/wrap2
printf '#!/bin/sh\n%s "$@"\nexit $?\n' $HR/wrap2/netboot > $HR/wrap1/netboot
printf '#!/bin/sh\nksh %s "$@"\nexit $?\n' $N > $HR/wrap2/netboot
chmod 755 $HR/wrap1/netboot $HR/wrap2/netboot
out=$(env NB_RCCTL=$HR/bin/rcctl NB_DF=$HR/bin/df NB_TMPDIR=$HR/tmp NB_SAVE_DIR=$T/hsave \
    $HR/wrap1/netboot -r $HR -c $HR/dhcpd.conf -i $T/inventory reset -n -a 2>&1); st=$?
[ $st = 0 ] && expect "reset: not stopped by what started it" "Check only (-n): nothing has changed." "$out" ||
    fail "reset under two parents with the same words: exit $st: $out"
out=$(HN clean -y)
[ ! -e $HR/dl/iso/x.iso.part ] && [ ! -e $HR/tmp/netboot-init.old ] && [ -f $HR/dl/iso/y.iso.part ] &&
    [ -d $HR/tmp/netboot-init.new ] && pass "clean removes what stopped runs left, not what runs" ||
    fail "clean, what stopped runs left: $out"
rm -r $HR/dl/iso/y.iso.part $HR/tmp/netboot-init.new
# 3.0.0: netboot's own files are older than netboot: refresh
print "# older" >> $HR/serve/tftp/etc/boot.conf
out=$(HN)
keep "$out"
expect "home: own files that are older" "Checks        netboot's own files are older than netboot: doas netboot refresh" "$out"
expect "home: Next refreshes them" "Next:         make netboot's own files again: doas netboot refresh" "$out"
HN refresh > /dev/null
out=$(HN)
expect "home: after refresh" "Checks        all pass" "$out"
# 4.0.0: a folder of netboot before 3.0.0 is not netboot's: init is next
mv $HR/serve $HR/live
out=$(HN)
mv $HR/live $HR/serve
keep "$out"
expect "home: no serve folder, a live one: init" "Next:         set up netboot: doas netboot init" "$out"
# The hosts' records: their OS; 8 hosts at most; without root, none read
mkdir -p $HR/hosts
for i in 1 2 3 4 5 6 7 8 9; do print "os=alpine" > $HR/hosts/h$i; done
out=$(HN)
keep "$out"
hrow "^ +h2 +Alpine $NB_ALPINE_VERSION +-\$" && pass "home: a host's OS from its record" || fail "home: no row for h2: $out"
expect "home: 8 hosts at most" "and 2 more: netboot hosts lists them all" "$out"
chmod 000 $HR/hosts
out=$(HN)
chmod 700 $HR/hosts
keep "$out"
expect "home: without root, a note" "(Only root can read the host records: doas netboot shows each OS.)" "$out"
case $out in *h1*) fail "home: a record read without root: $out" ;; *) pass "home: no record is read without root" ;; esac
[ -z "$(print -r -- "$out" | awk 'length > 80')" ] && pass "home: no line over 80 columns" ||
    fail "home: lines over 80 columns: $(print -r -- "$out" | awk 'length > 80')"
# A long line of OSes breaks between two OSes, not in "Ubuntu 26.04.1"
sed 's/26\.04\.1/24.04.5/g' $R/share/versions.d/ubuntu-$NB_UBUNTU_VERSION.conf > $HR/serve/versions/ubuntu-24.04.5.conf
sed 's/3\.25\.0/3.23.8/g; s/v3\.25/v3.23/g' $R/share/versions.d/alpine-$NB_ALPINE_VERSION.conf > $HR/serve/versions/alpine-3.23.8.conf
out=$(HN)
expect "home: a long line of OSes breaks between two OSes" \
    "Serves        OpenBSD $NB_OPENBSD_VERSION, 7.9; Ubuntu $NB_UBUNTU_VERSION, 24.04.5; Oracle Linux $NB_OEL_VERSION;
              Alpine $NB_ALPINE_VERSION, 3.23.8" "$out"
rm $HR/serve/versions/ubuntu-24.04.5.conf $HR/serve/versions/alpine-3.23.8.conf

print "== watch: an install on the live tree, to its end (Phase 15.5, 2.13.0)"
# Stand-ins: the daemon log (dhcpd, tftpd), httpd's log, and ssh-keyscan,
# which answers when KEYSCAN_UP is set
DL=$HR/daemon.log HL=$HR/logs/access.log
mkdir -p $HR/logs
: > $DL; : > $HL
cat > $HR/bin/keyscan <<'EOF'
#!/bin/sh
[ -z "$KEYSCAN_UP" ] || echo "$3 ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIStandIn"
EOF
chmod 755 $HR/bin/keyscan
KEYSCAN_UP="" WNOW=""
WN() {	# WN ARGS: netboot on the home screen's root, one round of watch
	env NB_RCCTL=$HR/bin/rcctl NB_DF=$HR/bin/df NB_PS=$HR/bin/ps NB_TMPDIR=$HR/tmp \
	    NB_DAEMON_LOG=$DL NB_KEYSCAN=$HR/bin/keyscan KEYSCAN_UP="$KEYSCAN_UP" \
	    NB_WATCH_ROUNDS=1 NB_WATCH_SECONDS=0 ${WNOW:+NB_NOW=$WNOW} \
	    $N -r $HR -c $HR/dhcpd.conf -i ${WINV:-$T/inventory} "$@" 2>&1
}
sl() { print "$(date '+%b %e %H:%M:%S') server $1"; }	# sl TEXT: a syslog line of now
getip() {	# getip PATH: an httpd log line of now, from pilot's address
	print "netboot 192.168.10.61 - - [$(date '+%d/%b/%Y:%H:%M:%S') +0300] \"GET /$1 HTTP/1.1\" 200 0 \"\" \"iPXE/2.0.0\""
}
WN install -y pilot > /dev/null
t0=$(date +%s)
out=$(WN watch pilot)
keep "$out"
expect "watch: what it installs" "pilot: installs Ubuntu $NB_UBUNTU_VERSION (BIOS), erases sda" "$out"
expect "watch: nothing yet" "  waiting for pilot to start from the network..." "$out"
WNOW=$((t0 + 200))
expect "watch: a hint when nothing comes" "No sign of pilot yet: is it on, and set to start from the network" "$(WN watch pilot)"
WNOW=""
# dhcpd answers via em0 (NB_LAN_IF); the reader matches the MAC, so the
# lines of another interface (via em1, below) are read too
sl "dhcpd[1]: DHCPACK on 192.168.10.61 to 52:54:00:4e:42:61 via em0" >> $DL
sl "dhcpd[1]: DHCPACK on 192.168.10.99 to 52:54:00:4e:42:99 via em0" >> $DL
out=$(WN watch pilot)
print -r -- "$out" | grep -qE '^  [0-9:]{8}  got its address, 192\.168\.10\.61$' && pass "watch: its DHCP answer" ||
    fail "watch: no address step: $out"
WNOW=$(( $(date +%s) + 120 ))
expect "watch: a hint when no boot file comes" "pilot got its address, but loaded no boot file: is its firmware BIOS?" \
    "$(WN watch pilot)"
WNOW=""
sl "tftpd[2]: 192.168.10.61: read request for 'bios/auto_install'" >> $DL
for f in hosts/52-54-00-4e-42-61.ipxe ubuntu/$NB_UBUNTU_VERSION/casper/vmlinuz \
    ubuntu/hosts/52-54-00-4e-42-61/user-data ubuntu/hosts/52-54-00-4e-42-61/meta-data \
    hosts/52-54-00-4e-42-61.erase.sh; do
	getip $f >> $HL
done
# Another host's kernel: not a step of pilot
print "netboot 192.168.10.99 - - [$(date '+%d/%b/%Y:%H:%M:%S') +0300] \"GET /oel9/9.9/images/pxeboot/vmlinuz HTTP/1.1\" 200 0 \"\" \"iPXE\"" >> $HL
out=$(WN watch pilot)
keep "$out"
got=$(print -r -- "$out" | grep -E '^  [0-9:]{8}  ' | cut -c13- | tr '\n' '|')
[ "$got" = "got its address, 192.168.10.61|loaded its boot file|started its install|loaded the installer|fetched its answer files: installing|erases its disk|" ] &&
    pass "watch: the 6 steps, in order, each once" || fail "watch: the steps: $got"
WN reap > /dev/null
out=$(WN)
hrow '^Hosts +pilot .* installing since ' && pass "home: a host that installs after its wait" || fail "home: pilot is not installing: $out"
expect "home: Next follows its install" "Next:         follow the install of pilot: netboot watch pilot" "$out"
getip "done?pilot" >> $HL
WN reap > /dev/null
grep -q ' pilot installed: it called home' $HR/history && pass "reap: the live tree's call home" ||
    fail "reap: no call home in $HR/history: $(cat $HR/history)"
out=$(WN watch pilot)
expect "watch: the end of the install" "the install has finished: it starts from its disk" "$out"
case $out in *"answers on SSH"*) fail "watch: SSH before it answers" ;; *) pass "watch: no SSH while it does not answer" ;; esac
WNOW=$(( $(date +%s) + 1000 ))
expect "watch: a hint when SSH does not answer" "pilot does not answer on SSH: look at its screen." "$(WN watch pilot)"
WNOW="" KEYSCAN_UP=1
out=$(WN watch pilot)
keep "$out"
print -r -- "$out" | grep -qE '^  [0-9:]{8}  answers on SSH: ssh alice@pilot$' && pass "watch: SSH answers" ||
    fail "watch: no SSH step: $out"
print -r -- "$out" | grep -qE '^Installed in [0-9]+ (s|min)\.$' && pass "watch: how long the install took" ||
    fail "watch: no end line: $out"
WN reap > /dev/null
grep -q ' pilot ssh: it answers on SSH' $HR/history && pass "reap: SSH, for the live tree's host" ||
    fail "reap: no SSH line: $(cat $HR/history)"
KEYSCAN_UP=""
out=$(WN watch pilot)
keep "$out"
expect "watch, an install that has ended: from the history" "pilot: its last install, from the history:" "$out"
for w in "install: Ubuntu" "started: its install began" "installing: it fetched its answer files" \
    "installed: it called home" "ssh: it answers on SSH"; do
	expect "watch, from the history: $w" "$w" "$out"
done
print -r -- "$(WN hosts)" | grep -qE '^pilot .* installed [0-9]+ [A-Z][a-z][a-z] [0-9:]+ \([0-9]+ (s|min)\)$' &&
    pass "hosts: pilot installed, and how long it took" || fail "hosts: pilot: $(WN hosts)"
refuse "watch: a host with no install" "nohost does not netboot" WN watch nohost
# A root whose tree has no install of pilot, and no history
mkdir -p $T/wroot && cp -RP $P $T/wroot/serve && rm -rf $T/wroot/serve/.armed/*
refuse "watch: a host that never installed" "pilot has no install to follow: install it first" \
    $N -r $T/wroot -c $HR/dhcpd.conf -i $T/inventory watch pilot
# 3.6.2: watch with no name lists the hosts with an install to follow, and
# asks which one (before, it gave only its usage)
wnone() { $N -r $T/wroot -c $HR/dhcpd.conf -i $T/inventory watch < /dev/null; }
refuse "watch, no name: no host has an install to follow" "no host has an install to follow" wnone
wpick() { printf "$1" | WN watch; }	# wpick ANSWERS: watch with no name
out=$(wpick '\n1\n')
keep "$out"
expect "watch, no name: the list" "Host to watch:" "$out"
print -r -- "$out" | grep -qE '^  1  pilot +.* installed [0-9]+ [A-Z][a-z][a-z] ' &&
    pass "watch, no name: pilot, and where its install is" || fail "watch, no name: no pilot row: $out"
case $out in *"(default)"*) fail "watch, no name: a default for an install that has ended: $out" ;;
*) pass "watch, no name: no default when no install goes on" ;; esac
expect "watch, no name: Enter, with no default, asks again" "Type one of the numbers in the list." "$out"
expect "watch, no name: 1 is pilot" "pilot: its last install, from the history:" "$out"
expect "watch, no name: a host by its name" "pilot: its last install, from the history:" "$(wpick 'pilot\n')"
expect "watch, no name: not a host of the list" '"nohost" is not one of the numbers or names in the list. Try again.' \
    "$(wpick 'nohost\n1\n')"
expect "watch, no name: the end of input stops it" "no answer to: Choice" "$(WN watch < /dev/null)"
# 3.3.0: FreeBSD. iPXE reads the install image in ranges, one request each:
# still one step, "loaded the installer"
WINV=$T/inv-fb
# (3.5.0: with update)
print "pilot freebsd vtbd0 full yes" > $WINV
: > $DL; : > $HL
WN install -y pilot > /dev/null
out=$(WN watch pilot)
expect "watch: a FreeBSD install" "pilot: installs FreeBSD $NB_FREEBSD_VERSION (BIOS), erases vtbd0" "$out"
# 3.6.2: with no name, an install that goes on is the default
out=$(wpick '\n')
print -r -- "$out" | grep -qE "^  1  pilot +FreeBSD $NB_FREEBSD_VERSION +waits since .* \(default\)$" &&
    pass "watch, no name: the install that goes on, the default" || fail "watch, no name: the default: $out"
expect "watch, no name: Enter follows it" "pilot: installs FreeBSD $NB_FREEBSD_VERSION (BIOS), erases vtbd0" "$out"
sl "dhcpd[1]: DHCPACK on 192.168.10.61 to 52:54:00:4e:42:61 via em1" >> $DL
sl "tftpd[2]: 192.168.10.61: read request for 'bios/auto_install'" >> $DL
for f in hosts/52-54-00-4e-42-61.ipxe freebsd/$NB_FREEBSD_VERSION/install.iso \
    freebsd/$NB_FREEBSD_VERSION/install.iso freebsd/$NB_FREEBSD_VERSION/install.iso \
    freebsd/hosts/52-54-00-4e-42-61.installerconfig hosts/52-54-00-4e-42-61.erase.sh; do
	getip $f >> $HL
done
out=$(WN watch pilot)
keep "$out"
got=$(print -r -- "$out" | grep -E '^  [0-9:]{8}  ' | cut -c13- | tr '\n' '|')
[ "$got" = "got its address, 192.168.10.61|loaded its boot file|started its install|loaded the installer|fetched its answer files: installing|erases its disk|" ] &&
    pass "watch: FreeBSD's 6 steps, in order, each once" || fail "watch: FreeBSD's steps: $got"
# 3.5.0: the update's report is a step
expect "FreeBSD, update yes: its answer file updates" "if [ 'yes' = yes ]; then" \
    "$(cat $HR/serve/www/freebsd/hosts/52-54-00-4e-42-61.installerconfig 2>&1)"
# (a second after the install was set up: reap counts only later ones)
sleep 1
getip "update-failed?pilot" >> $HL
getip "done?pilot" >> $HL
out=$(WN watch pilot)
keep "$out"
got=$(print -r -- "$out" | grep -E '^  [0-9:]{8}  ' | cut -c13- | sed -n '7,8p' | tr '\n' '|')
[ "$got" = "its update failed: the install goes on (its log: netboot-update.log)|the install has finished: it starts from its disk|" ] &&
    pass "watch: a failed update, then the end of the install" || fail "watch: the last steps: $got"
# (the log was emptied in place above, its inode the same: .reap's
# offset would skip its lines)
rm -f $HR/serve/.reap
WN reap > /dev/null
grep -q ' pilot installed: it called home, but its update failed$' $HR/history &&
    pass "reap: the live tree: the failed update in the history" || fail "reap: pilot: $(tail -2 $HR/history)"
print -r -- "$(WN hosts)" | grep -qE '^pilot .* update failed [0-9]+ [A-Z][a-z][a-z] [0-9:]+$' &&
    pass "hosts: pilot, update failed" || fail "hosts: pilot: $(WN hosts)"
# (an hour after its call home: watch no longer waits for SSH)
WNOW=$(( $(date +%s) + 4000 ))
out=$(WN watch pilot)
WNOW=""
expect "watch, from the history: the failed update" "installed: it called home, but its update failed" "$out"
WN cancel -y pilot > /dev/null 2>&1
# 3.8.0: OpenWrt: Alpine's kernel is the installer; /written?NAME is a step
WINV=$T/inv-ow
print "pilot openwrt sda quick" > $WINV
: > $DL; : > $HL
rm -f $HR/serve/.reap
sleep 1
WN install -y pilot > /dev/null
sl "dhcpd[1]: DHCPACK on 192.168.10.61 to 52:54:00:4e:42:61 via em1" >> $DL
sl "tftpd[2]: 192.168.10.61: read request for 'bios/auto_install'" >> $DL
for f in hosts/52-54-00-4e-42-61.ipxe alpine/$NB_ALPINE_VERSION/netboot/vmlinuz-lts \
    openwrt/hosts/52-54-00-4e-42-61.apkovl.tar.gz hosts/52-54-00-4e-42-61.erase.sh \
    openwrt/$NB_OPENWRT_VERSION/$NB_OPENWRT_BIOS "written?pilot"; do
	getip "$f" >> $HL
done
out=$(WN watch pilot)
keep "$out"
expect "watch: an OpenWrt install" "pilot: installs OpenWrt $NB_OPENWRT_VERSION (BIOS), erases sda" "$out"
got=$(print -r -- "$out" | grep -E '^  [0-9:]{8}  ' | cut -c13- | tr '\n' '|')
[ "$got" = "got its address, 192.168.10.61|loaded its boot file|started its install|loaded the installer|fetched its answer files: installing|erases its disk|wrote its image to the disk: it starts from it|" ] &&
    pass "watch: OpenWrt's 7 steps, in order, each once" || fail "watch: OpenWrt's steps: $got"
WNOW=$(( $(date +%s) + 700 ))
expect "watch: a hint when OpenWrt does not call home" \
    "The image is on the disk, but pilot has not called home: look at its screen." \
    "$(WN watch pilot | tr '\n' ' ' | sed 's/  */ /g')"
WNOW=""
WN cancel -y pilot > /dev/null 2>&1
WINV=""

print "== the everyday output: plain words, 80 columns (Phase 15.1, 2.11.0)"
# What the everyday commands said above (keep): netboot's own words, which
# the user asked about (tree, promote, armed, extra, in step, default
# version ...), are not in it, and no line is over 80 columns. A line
# with a path or a URL may be.
keep "$($N -h)"
[ -s $T/everyday.out ] && pass "the everyday output was kept: $(wc -l < $T/everyday.out | tr -d ' ') lines" ||
    fail "no everyday output was kept"
bad=$(grep -v / $T/everyday.out |
    grep -nE '(^|[^a-z])(tree|trees|promote|promoted|stage|reap|pinned|arm|armed|disarm|disarmed|prune|extra|in step|default version)([^a-z]|$)|live\.')
[ -z "$bad" ] && pass "the everyday output has none of netboot's own words" ||
    fail "netboot's own words in the everyday output: $bad"
long=$(grep -v / $T/everyday.out | awk 'length > 80')
[ -z "$long" ] && pass "no line of the everyday output is over 80 columns" ||
    fail "everyday lines over 80 columns: $long"
# 3.0.1: what netboot serves, and netboot.conf, say folder, not tree (the
# served boot.ipxe said "production tree"). The templates, and the
# boot.ipxe of a folder that build made.
bad=$(cd $R/share && grep -nE '(^|[^a-z])(tree|trees)([^a-z]|$)' ipxe/*.in ipxe/embed.ipxe \
    templates/* netboot.conf)
[ -z "$bad" ] && pass "the templates and netboot.conf do not say tree" || fail "tree in: $bad"
bad=$(grep -nE '(^|[^a-z])(tree|trees)([^a-z]|$)' $P/www/boot.ipxe)
[ -z "$bad" ] && pass "the served boot.ipxe does not say tree" || fail "tree in boot.ipxe: $bad"

print "== fish completions (2.11.0)"
F=$R/netboot.fish
if command -v fish > /dev/null 2>&1; then
	fish --no-execute $F && pass "fish reads netboot.fish" || fail "fish --no-execute netboot.fish"
else
	pass "no fish here: netboot.fish not read"
fi
for c in $($N -h all | awk '/^  [a-z]/ { print $1 }'); do
	grep -q -- "-a $c -d" $F || fail "netboot.fish has no command $c"
done
pass "netboot.fish has each command"
grep -q "netboot hosts -1" $F && pass "netboot.fish completes the host names" || fail "netboot.fish: no host names"
# 3.3.0: both lists of OSes are netboot's OSES
want=$(sed -n 's/^OSES="\([^"]*\)".*/\1/p' $N | tr ' ' '\n' | sort)
for w in "add remove" "update verify"; do
	got=$(grep -F -- "__fish_seen_subcommand_from $w' -a '" $F | grep -v 'and not ' | sed "s/.* -a '\([^']*\)'.*/\1/" | tr ' ' '\n' | sort)
	[ -n "$want" ] && [ "$got" = "$want" ] && pass "netboot.fish: the OSes after $w" ||
	    fail "netboot.fish: the OSes after $w: $(print $got), not $(print $want)"
done

# 3.5.0: each option of add (its getopts), -U too
o=$(sed -n 's/^	while getopts \([A-Za-z:]*\) opt; do$/\1/p' $N | grep -F 'A:a:' | tr -d :)
[ -n "$o" ] && pass "add's options: $o" || fail "add's getopts not found"
for c in $(print -r -- "$o" | sed 's/./& /g'); do
	grep -qF -- "__fish_seen_subcommand_from add' -s $c " $F || fail "netboot.fish: no add -$c"
done
pass "netboot.fish: each option of add"

print "== docs/guide.md"
# Each netboot command that the guide gives must be one netboot has
G=$R/docs/guide.md
# (in backticks; after the options -n, -c or -f FILE, -i FILE and -r DIR)
cmds=$(grep -o '`[^`]*netboot [^`]*`' $G | tr -d '`' | awk '{
	for (i = 1; i < NF; i++) if (($i == "netboot" || $i ~ /\/netboot$/) &&
	    (i == 1 || $(i - 1) == "doas")) {
		j = i + 1
		while (j <= NF && $j ~ /^-/) j += ($j ~ /^-[cfirh]$/) ? 2 : 1
		if (j <= NF && $j !~ /^[A-Z]+$/) print $j
	} }' | sort -u)
# The commands, from the help: "  NAME   what it does"
usage=$($N -h all | awk '/^  [a-z]/ { print $1 }')
[ -n "$cmds" ] && pass "the guide gives netboot commands: $(print $cmds)" || fail "no netboot commands in $G"
for c in $cmds; do
	print -r -- "$usage" | grep -qx -- "$c" && pass "guide: netboot $c is in the usage" ||
	    fail "guide: netboot $c is not a netboot command"
done
# Each file and folder of the repository that it names must be there
files=$(grep -oE '(^|[ `(])(share|examples|docs|tests|rehearse|ipxe-build)/[A-Za-z0-9_./-]*[A-Za-z0-9]' $G | sed 's/^[ `(]//' | sort -u)
[ -n "$files" ] && pass "the guide names files of the repository" || fail "no repository files found in $G"
for f in $files; do
	[ -e "$R/$f" ] && pass "guide: $f exists" || fail "guide names $f, which is not in the repository"
done

print "== the site's settings (4.0.0)"
# The example site file works as it is, with a key beside it
X=$T/exsite
mkdir -p $X/keys && cp $R/examples/netboot.conf $X/ && cp $KEYF $X/keys/alice.pub
out=$(NB_CONF=$X/netboot.conf $N -r $ROOT -c $A/dhcpd.conf hosts -1 2>&1); st=$?
[ $st = 0 ] && pass "examples/netboot.conf: netboot runs with it" || fail "examples/netboot.conf: exit $st: $out"
for v in NB_USER NB_KEY_FILE NB_LAN_IF NB_SERVER_PRODUCTION; do
	grep -q "^$v=." $R/examples/netboot.conf || fail "examples/netboot.conf does not set $v"
done
# Each setting of the defaults is in the example
for v in $(sed -n 's/^\(NB_[A-Z_]*\)=.*/\1/p' $R/share/netboot.conf); do
	case $v in NB_SERVER_REHEARSAL|NB_ARM_TIMEOUT|NB_ANSWER_TTL|NB_INSTALL_HOURS) continue ;; esac
	grep -qE "^#?$v=" $R/examples/netboot.conf || fail "examples/netboot.conf lacks $v"
done
pass "examples/netboot.conf: the site's settings"
# The other examples name the same folder and address
for f in httpd.conf rc.conf.local newsyslog.conf; do
	grep -q /var/netboot/ $R/examples/$f || fail "examples/$f does not name /var/netboot"
done
grep -q 'listen on 192.168.10.1 port 80' $R/examples/httpd.conf && grep -q -- '-l 192.168.10.1 ' $R/examples/rc.conf.local &&
    grep -qx 'NB_SERVER_PRODUCTION=192.168.10.1' $R/examples/netboot.conf &&
    pass "examples: one server address" || fail "examples: the server's address differs"
grep -qx '\* \* \* \* \* /usr/local/sbin/netboot reap' $R/examples/crontab && pass "examples/crontab: reap" ||
    fail "examples/crontab: no reap line"
# A site file of its own: other values than the server's
S2=$T/site2
mkdir -p $S2/keys
cp $KEYF $S2/keys/k.pub
s2() {	# s2 [LINE ...]: S2's netboot.conf, with the required lines and LINEs
	{ print "NB_USER=sam"; print "NB_KEY_FILE=keys/k.pub"; print "NB_LAN_IF=em9"
	  print "NB_SERVER_PRODUCTION=192.0.2.1"
	  for l in "$@"; do print -r -- "$l"; done; } > $S2/netboot.conf
}
SN() { (export NB_CONF=$S2/netboot.conf; NA "$@") 2>&1; }
# The folder that netboot serves, for add (the tests before removed it)
ln -s $P $ROOT/serve
s2 "NB_ROOT=$ROOT"
: > $A/log
out=$(SN add -y -n lab30 -m 52:54:00:aa:bb:30 -f bios -o alpine -A no); st=$?
[ $st = 0 ] && pass "site file: add with another site's settings" || fail "site file: add: exit $st: $out"
[ "$(rec lab30 user)" = sam ] && pass "site file: its NB_USER wins over the default" ||
    fail "site file: user $(rec lab30 user), not sam"
[ "$(rec lab30 keyfile)" = "$S2/keys/k.pub" ] &&
    pass "site file: NB_KEY_FILE is relative to the site file's folder" ||
    fail "site file: key file $(rec lab30 keyfile)"
# 4.0.0: no NB_PROXY_URL, no proxy, and -x yes is refused
[ -z "$(rec lab30 proxy)" ] && pass "add: no package proxy when netboot.conf names none" ||
    fail "add: proxy $(rec lab30 proxy) without NB_PROXY_URL"
out=$(SN add -y -n lab31 -m 52:54:00:aa:bb:31 -f bios -o alpine -x yes -A no); st=$?
[ $st != 0 ] && expect "add -x yes with no NB_PROXY_URL is refused" \
    "netboot.conf names no package proxy (NB_PROXY_URL)" "$out" ||
    fail "add -x yes with no proxy: exit $st: $out"
[ ! -f $ROOT/hosts/lab31 ] && pass "add -x yes with no proxy: no record" || fail "add -x yes with no proxy made a record"
expect "site file: its NB_LAN_IF" "on em9" "$(SN -n wake lab30)"
# NB_ROOT: the folder without -r. -r wins. lab30's record (user sam) is
# in NB_ROOT/hosts; hosts -1 would not tell, as it reads dhcpd.conf
out=$(cd $T && NB_CONF=$S2/netboot.conf $N -c $A/dhcpd.conf hosts lab30 2>&1)
expect "site file: NB_ROOT is the folder without -r" "-u sam" "$out"
out=$(NB_CONF=$S2/netboot.conf $N -r $T/no-root -c $A/dhcpd.conf hosts lab30 2>&1)
case $out in *"-u sam"*) fail "site file: -r does not win over NB_ROOT: $out" ;; *) pass "site file: -r wins over NB_ROOT" ;; esac
grep -qx 'NB_ROOT=/var/netboot' $R/share/netboot.conf && pass "the default NB_ROOT is /var/netboot" ||
    fail "the default NB_ROOT is not /var/netboot"
# A whole path for the key file
s2 "NB_ROOT=$ROOT" "NB_KEY_FILE=$KEYF"
out=$(SN hosts lab30); st=$?
[ $st = 0 ] && pass "site file: a whole path for NB_KEY_FILE" || fail "site file: whole key path: exit $st: $out"
s2 "NB_ROOT=$ROOT" "NB_KEY_FILE=keys/none.pub"
expect "site file: a missing key file is named" "no key file $S2/keys/none.pub" "$(SN hosts)"
# 4.1.0: a key that only root could read (doas cp keeps mode 600) said
# "does not hold an ssh public key" to a user
if [ "$(id -u)" != 0 ]; then
	s2 "NB_ROOT=$ROOT"
	chmod 600 $S2/keys/k.pub && chmod u-r $S2/keys/k.pub
	expect "site file: a key that cannot be read says so" \
	    "cannot read $S2/keys/k.pub: it is a public key, so all can read it: doas chmod 644 $S2/keys/k.pub" "$(SN hosts)"
	chmod 644 $S2/keys/k.pub
fi
# Each required setting, missing: netboot stops and names it
for v in NB_USER NB_KEY_FILE NB_LAN_IF NB_SERVER_PRODUCTION; do
	s2 "NB_ROOT=$ROOT"
	grep -v "^$v=" $S2/netboot.conf > $S2/x && mv $S2/x $S2/netboot.conf
	out=$(SN hosts); st=$?
	[ $st != 0 ] && expect "site file without $v: netboot stops" "$S2/netboot.conf does not set $v" "$out" ||
	    fail "site file without $v: exit $st: $out"
done
# No site file: netboot stops and says what to do; the help still works
out=$(NB_CONF=$T/nosite/netboot.conf $N -r $ROOT hosts 2>&1); st=$?
[ $st != 0 ] && expect "no site file: netboot stops" "no $T/nosite/netboot.conf: copy" "$out" ||
    fail "no site file: exit $st: $out"
NB_CONF=$T/nosite/netboot.conf $N -h > /dev/null 2>&1 && pass "no site file: -h works" || fail "no site file: -h fails"
NB_CONF=$T/nosite/netboot.conf $N -V > /dev/null 2>&1 && pass "no site file: -V works" || fail "no site file: -V fails"
# The share folder's netboot.conf has no site value
for v in NB_USER NB_KEY_FILE NB_LAN_IF NB_SERVER_PRODUCTION NB_PROXY_URL NB_ISO_IMAGES; do
	grep -qx "$v=" $R/share/netboot.conf || fail "the default netboot.conf sets $v"
done
pass "the default netboot.conf sets no site value"
s2 "NB_ROOT=$ROOT"
SN remove -ry lab30 > /dev/null
[ ! -f $ROOT/hosts/lab30 ] && pass "site file: the test host is removed" || fail "site file: lab30 left"
rm $ROOT/serve

print "== make install (4.0.0)"
DEST=$T/dest
mkdir -p $DEST/usr/local/share/netboot/old
print old > $DEST/usr/local/share/netboot/old/gone.in
print kept > $DEST/usr/local/share/netboot/netboot.conf.2026-01-01-000000.bak
out=$(cd $R && make install DESTDIR=$DEST 2>&1); st=$?
[ $st = 0 ] && pass "make install DESTDIR" || fail "make install: exit $st: $out"
for f in sbin/netboot man/man8/netboot.8 share/fish/vendor_completions.d/netboot.fish \
    share/examples/netboot/netboot.conf share/examples/netboot/httpd.conf \
    share/netboot/netboot.conf share/netboot/versions.conf share/netboot/os/openbsd.sh \
    share/netboot/ipxe/bin/$NB_IPXE_COMMIT/snponly.efi share/netboot/keys/vendor/ubuntu.asc; do
	[ -f $DEST/usr/local/$f ] || fail "make install: no $f"
done
pass "make install: the script, manual, completions, examples and share files"
[ "$(stat -f %OLp $DEST/usr/local/sbin/netboot)" = 555 ] && pass "make install: netboot is 555" ||
    fail "make install: netboot is $(stat -f %OLp $DEST/usr/local/sbin/netboot)"
cmp -s $R/share/ipxe/bin/$NB_IPXE_COMMIT/undionly.kpxe $DEST/usr/local/share/netboot/ipxe/bin/$NB_IPXE_COMMIT/undionly.kpxe &&
    pass "make install: the iPXE files as they are" || fail "make install: undionly.kpxe differs"
[ -z "$(cd $DEST/usr/local/share/netboot && find . -path './tests*' -o -path './rehearse*' -o -name Makefile)" ] &&
    pass "make install: no tests, rehearse or Makefile in the share folder" || fail "make install: development files in share"
[ ! -e $DEST/usr/local/share/netboot/old/gone.in ] && expect "make install: a dropped share file goes" \
    "removed /usr/local/share/netboot/old/gone.in" "$out" || fail "make install: old/gone.in is still there"
[ -f $DEST/usr/local/share/netboot/netboot.conf.2026-01-01-000000.bak ] && pass "make install: a backup stays" ||
    fail "make install removed a backup"
# The installed netboot finds its share folder, and runs
out=$(NB_SHARE=$DEST/usr/local/share/netboot $DEST/usr/local/sbin/netboot -r $ROOT -c $A/dhcpd.conf hosts -1 2>&1); st=$?
[ $st = 0 ] && pass "make install: the installed netboot runs" || fail "installed netboot: exit $st: $out"

rm -rf "$T"
[ $ok = 1 ] && print "test_netboot: all passed" || print "test_netboot: FAILED"
[ $ok = 1 ]
