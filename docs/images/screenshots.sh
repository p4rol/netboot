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
# Make the screenshots in the README: run the netboot of this directory in
# a tmux(1) pane on a made-up server and draw what the pane shows as SVG.
# Everything is in a new temporary folder: the settings, dhcpd.conf, the
# leases, the logs, and stand-ins for the downloads, rcctl, dhcpd and
# unboundtool. The files and services of the machine are never read or
# changed, nothing is downloaded, and times are in UTC. It needs dhcptool
# (it runs on the made-up dhcpd.conf) and tmux. Run it from the top
# directory, on OpenBSD:
#
#   sh docs/images/screenshots.sh
set -eu
export TZ=UTC
top=$(pwd)
[ -f "$top/netboot" ] && [ -d "$top/share" ] ||
    { echo "run it in the top directory of netboot" >&2; exit 1; }
command -v dhcptool > /dev/null || { echo "it needs dhcptool" >&2; exit 1; }
out=$top/docs/images
d=$(mktemp -d)
sock=netboot-shots-$$
# KEEP=1: the folder stays, to look at it (the script prints its name)
trap 'tmux -L "$sock" kill-server 2>/dev/null || true
    [ -n "${KEEP:-}" ] || rm -rf "$d"' EXIT
mkdir -p "$d/etc/keys" "$d/bin" "$d/root/logs" "$d/tmp" "$d/home"

# The settings: a made-up user, key and LAN
cat > "$d/etc/netboot.conf" <<EOF
NB_USER=alice
NB_KEY_FILE=keys/alice.pub
NB_LAN_IF=em0
NB_SERVER_PRODUCTION=192.168.10.1
NB_ROOT=$d/root
EOF
echo "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMadeUpKeyForTheScreenshotsOnly0000 alice@laptop" \
    > "$d/etc/keys/alice.pub"
cp "$top/examples/inventory" "$d/etc/inventory"

cat > "$d/dhcpd.conf" <<'EOF'
option domain-name "home.arpa";
use-host-decl-names on;
option domain-name-servers 192.168.10.1;

subnet 192.168.10.0 netmask 255.255.255.0 {
	option routers 192.168.10.1;
	range 192.168.10.100 192.168.10.200;

	host printer {
		hardware ethernet 00:00:5e:00:53:10;
		fixed-address 192.168.10.5;
	}
	host nas {
		hardware ethernet 00:00:5e:00:53:05;
		fixed-address 192.168.10.6;
	}
}
EOF
: > "$d/dhcpd.leases"
: > "$d/daemon.log"
: > "$d/root/logs/access.log"

# Stand-ins. rcctl: each service runs. dhcpd -n: the file is good.
# unboundtool: it takes the names. df: a server with room. ps: no other
# run of netboot. tcpdump: no machine asks for an address (add -m gives
# it). ssh-keyscan: the host answers when $d/sshup is there. doas: runs
# the command as it is (the pictures show what you type). dhcptool: the
# real one, on the made-up files only.
cat > "$d/bin/rcctl" <<'EOF'
#!/bin/sh
[ "$1" = check ] && echo "$2(ok)"
exit 0
EOF
printf '#!/bin/sh\nexit 0\n' > "$d/bin/dhcpd"
printf '#!/bin/sh\ncat > /dev/null 2>&1 || true\nexit 0\n' > "$d/bin/unboundtool"
cat > "$d/bin/df" <<'EOF'
#!/bin/sh
echo "Filesystem  1024-blocks       Used   Available Capacity Mounted on"
echo "/dev/sd1a     484411048  130791400   329399096    28%   /srv"
EOF
printf '#!/bin/sh\nexit 0\n' > "$d/bin/ps"
printf '#!/bin/sh\nsleep 1\n' > "$d/bin/tcpdump"
cat > "$d/bin/keyscan" <<EOF
#!/bin/sh
[ -f "$d/sshup" ] || exit 0
for a; do :; done
echo "\$a ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIStandIn"
EOF
printf '#!/bin/sh\nexec "$@"\n' > "$d/bin/doas"
cat > "$d/bin/dhcptool-files" <<EOF
#!/bin/sh
# dhcptool on the made-up leases too (leases, add and check read them)
case \$1 in
leases|add|check) c=\$1; shift; exec dhcptool "\$c" -l "$d/dhcpd.leases" "\$@" ;;
esac
exec dhcptool "\$@"
EOF
cat > "$d/bin/netboot" <<EOF
#!/bin/sh
# The made-up clock (NB_NOW), from the file now
[ ! -s "$d/now" ] || { NB_NOW=\$(cat "$d/now"); export NB_NOW; }
exec env NB_SHARE="$top/share" NB_CONF="$d/etc/netboot.conf" \\
    NB_RCCTL="$d/bin/rcctl" NB_DHCPD="$d/bin/dhcpd" \\
    NB_UNBOUNDTOOL="$d/bin/unboundtool" NB_DHCPTOOL="$d/bin/dhcptool-files" \\
    NB_DF="$d/bin/df" NB_PS="$d/bin/ps" NB_TCPDUMP="$d/bin/tcpdump" \\
    NB_DETECT_SECONDS=1 NB_KEYSCAN="$d/bin/keyscan" \\
    NB_DAEMON_LOG="$d/daemon.log" NB_TMPDIR="$d/tmp" NB_LOGGER=true \\
    NB_SAVE_DIR="$d/tmp" NB_WATCH_ROUNDS=1 NB_WATCH_SECONDS=0 \\
    ksh "$top/netboot" -r "$d/root" -c "$d/dhcpd.conf" -i "$d/etc/inventory" "\$@"
EOF
chmod 755 "$d"/bin/*

# The downloads: a stand-in for each file of each version of
# share/versions.d, where fetch puts it; then the folder to serve
. "$top/share/versions.conf"
D=$d/root/dl
put() { mkdir -p "$(dirname "$D/$1")"; echo "stand-in for $1" > "$D/$1"; }
for f in "$top"/share/versions.d/*.conf; do
	( . "$f"
	  n=${f##*/}; n=${n%.conf}; os=${n%%-*}; v=${n#*-}
	  o=openbsd/$v/amd64 s=$(echo "$v" | tr -d .)
	  case $os in
	  openbsd) for x in pxeboot BOOTX64.EFI bsd.rd SHA256.sig base$s.tgz index.txt; do
		put $o/$x; done ;;
	  ubuntu) put ubuntu/$v/ubuntu-$v-live-server-amd64.iso
		put ubuntu/$v/casper/vmlinuz; put ubuntu/$v/casper/initrd ;;
	  oel9) put oel9/$v/.treeinfo; put oel9/$v/images/pxeboot/vmlinuz
		put oel9/$v/images/pxeboot/initrd.img ;;
	  alpine) for x in netboot/vmlinuz-lts netboot/initramfs-lts \
	      netboot/modloop-lts apks/x86_64/APKINDEX.tar.gz; do put alpine/$v/$x; done ;;
	  freebsd) for x in install.iso dists/MANIFEST dists/base.txz dists/kernel.txz; do
		put freebsd/$v/$x; done ;;
	  proxmox) for x in boot/vmlinuz boot/initrd.img tree/.cd-info \
	      tree/pve-installer.squashfs; do put proxmox/$v/$x; done ;;
	  openwrt) for x in $NB_OPENWRT_BIOS $NB_OPENWRT_UEFI; do
		put openwrt/$v/$x
		echo "126353408 $(echo "raw $x" | sha256)" > "$D/openwrt/$v/$x.raw"
	  done ;;
	  esac )
done
put ipxe/$NB_IPXE_COMMIT/undionly.kpxe
put ipxe/$NB_IPXE_COMMIT/snponly.efi
PATH=$d/bin:$PATH netboot build "$d/root/serve" > /dev/null

T() { tmux -L "$sock" -f /dev/null "$@"; }
T new-session -d -x 92 -y 80 -c "$d" "env -i HOME=$d/home TERM=xterm LANG=C TZ=UTC \
    PATH=$d/bin:/bin:/usr/bin:/sbin:/usr/sbin:/usr/local/bin:/usr/local/sbin \
    PS1='\$ ' sh"
T set-option -g status off
sleep 1

# Type a line and press Enter; an empty line is Enter alone.
type() {
	[ -z "$1" ] || T send-keys -l "$1"
	T send-keys Enter
	sleep "${2:-1}"
}

# The pane as SVG, without the last prompt and the blank lines after it.
# The made-up folders show as the defaults: /etc/netboot, /var/netboot.
svg() {
	T capture-pane -p -J | sed "s|$d/etc|/etc/netboot|g; s|$d/root|/var/netboot|g; s|$d/dhcpd.conf|/etc/dhcpd.conf|g" |
	    awk -v title="$1" '
	function esc(s) {
		gsub(/&/, "\\&amp;", s)
		gsub(/</, "\\&lt;", s)
		gsub(/>/, "\\&gt;", s)
		gsub(/ /, "\\&#160;", s)	# spaces that no renderer joins
		return s
	}
	function expand(s,	r, i, c) {
		r = ""
		for (i = 1; i <= length(s); i++) {
			c = substr(s, i, 1)
			if (c == "\t")
				do r = r " "; while (length(r) % 8)
			else
				r = r c
		}
		return r
	}
	{ line[NR] = expand($0); if ($0 != "" && $0 != "$ ") n = NR }
	END {
		cols = 0
		for (i = 1; i <= n; i++)
			if (length(line[i]) > cols)
				cols = length(line[i])
		cw = 8.45; lh = 19; pad = 20; bar = 34
		w = int(2 * pad + cols * cw + 0.5)
		h = bar + 18 + (n - 1) * lh + pad
		printf "<svg xmlns=\"http://www.w3.org/2000/svg\" " \
		    "width=\"%d\" height=\"%d\" viewBox=\"0 0 %d %d\" " \
		    "role=\"img\">\n", w, h, w, h
		printf "<title>%s</title>\n", esc(title)
		printf "<rect width=\"%d\" height=\"%d\" rx=\"8\" " \
		    "fill=\"#1f2328\"/>\n", w, h
		printf "<circle cx=\"20\" cy=\"17\" r=\"6\" fill=\"#ff5f56\"/>\n"
		printf "<circle cx=\"40\" cy=\"17\" r=\"6\" fill=\"#ffbd2e\"/>\n"
		printf "<circle cx=\"60\" cy=\"17\" r=\"6\" fill=\"#27c93f\"/>\n"
		printf "<g font-family=\"ui-monospace, SFMono-Regular, Menlo, " \
		    "Consolas, &quot;Liberation Mono&quot;, monospace\" " \
		    "font-size=\"14\" fill=\"#e6edf3\">\n"
		for (i = 1; i <= n; i++) {
			y = bar + 18 + (i - 1) * lh
			s = line[i]
			if (s ~ /^\$ /)
				printf "<text x=\"%d\" y=\"%d\"><tspan " \
				    "fill=\"#7ee787\">$</tspan><tspan " \
				    "font-weight=\"bold\">%s</tspan></text>\n",
				    pad, y, esc(substr(s, 2))
			else if (s != "")
				printf "<text x=\"%d\" y=\"%d\">%s</text>\n",
				    pad, y, esc(s)
		}
		printf "</g>\n</svg>\n"
	}'
}

# The clock: lab10 is set up 18 minutes before now, then installs
now=$(date +%s)
t0=$((now - 1100))
clock() { echo $((t0 + $1)) > "$d/now"; }

# add: lab10, UEFI, Ubuntu, the defaults, then install it
clock 0
type clear
type 'doas netboot add' 2
type lab10
type 2
type 00:00:5e:00:53:30
type ''
type 1
for a in disk-type disk erase user key password updates; do type ''; done
type y 3
type lab10 3
svg "doas netboot add asks for a new host, shows a summary, and sets it up" \
    > "$out/add.svg"

# Its install, as the logs would have it: 13 minutes, then SSH
ip=192.168.10.2 mac=00:00:5e:00:53:30 m=00-00-5e-00-53-30
fn=$(awk '/host lab10/,/}/' "$d/dhcpd.conf" | sed -n 's/.*filename "\(.*\)";/\1/p')
v=$(sed -n 's/^NB_UBUNTU_VERSION=//p' "$top/share/versions.conf")
v=${v:-$(ls "$top/share/versions.d" | sed -n 's/^ubuntu-\(.*\)\.conf$/\1/p' | sort | tail -1)}
sl() { echo "$(date -r $((t0 + $1)) '+%b %e %H:%M:%S') server $2" >> "$d/daemon.log"; }
hl() { echo "netboot $ip - - [$(date -r $((t0 + $1)) '+%d/%b/%Y:%H:%M:%S') +0000]" \
    "\"GET /$2 HTTP/1.1\" 200 0 \"\" \"$3\"" >> "$d/root/logs/access.log"; }
sl 140 "dhcpd[1]: DHCPACK on $ip to $mac via em0"
sl 141 "tftpd[2]: $ip: read request for '$fn'"
hl 143 hosts/$m.ipxe iPXE/2.0.0
hl 145 ubuntu/$v/casper/vmlinuz iPXE/2.0.0
hl 230 ubuntu/hosts/$m/user-data Cloud-Init
hl 231 ubuntu/hosts/$m/meta-data Cloud-Init
hl 242 hosts/$m.erase.sh curl/8.5.0
hl 920 "done?lab10" curl/8.5.0
clock 930
PATH=$d/bin:$PATH netboot reap > /dev/null
touch "$d/sshup"
clock 1000
type clear
type 'netboot watch lab10' 3
svg "netboot watch follows the install of a host to its end" > "$out/watch.svg"

# The home screen: lab10 installed, lab11 waits, and a newer Alpine
clock 1010
PATH=$d/bin:$PATH netboot reap > /dev/null
clock 1050
PATH=$d/bin:$PATH netboot add -y -n lab11 -m 00:00:5e:00:53:31 -f uefi \
    -o alpine -A yes > /dev/null 2>&1
printf 'checked_epoch=%s\npoint_alpine=3.25.1\n' "$now" > "$d/root/updates"
clock 1100
type clear
type netboot 2
svg "netboot with no command: what it serves, its hosts, and what to do next" \
    > "$out/home.svg"

echo "wrote $out/home.svg, $out/add.svg and $out/watch.svg"
