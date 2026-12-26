# Netboot on this server

netboot starts the hosts on a LAN from the network, and installs an
operating system on them. It runs on an OpenBSD server on that LAN, with
OpenBSD's dhcpd, tftpd and httpd. It can install:

- OpenBSD 8.0 and 7.9
- Ubuntu 26.04.1 server
- Oracle Linux 9.9
- Alpine Linux 3.25.0
- FreeBSD 15.1
- Proxmox VE 9.3
- OpenWrt 25.12.6 (x86_64 PCs and VMs)

These are the versions in netboot's own list (share/versions.d). netboot
can serve others as well.

netboot installs a host's OS at its next netboot, with no questions, and
erases its disk. Or it starts the installer by hand, which asks its usual
questions. A host that does not wait to install starts from its disk.

This guide tells you how to set up the server and use netboot.
docs/development.md tells you how to change netboot and test it. The
paths in this guide are the defaults: netboot keeps its files in
/var/netboot (NB_ROOT in /etc/netboot/netboot.conf).

## Quick start

On the server, as your own user:

| What | Command |
|---|---|
| See where things stand, and what to do next | `netboot` |
| Set up netboot on a new server (first "Set up the server") | `doas netboot init` |
| Set up a host | `doas netboot add` |
| List the hosts | `netboot hosts` |
| Install a host (erases its disk) | `doas netboot install NAME` |
| Start it from here (wake-on-LAN) | `doas netboot wake NAME` |
| Follow its install, to the end | `netboot watch NAME` |
| Cancel an install that has not started | `doas netboot cancel NAME` |
| Serve another OS, or another release | `doas netboot os add alpine` |
| Look for newer versions | `netboot update` |
| Get a newer point release of an OS | `doas netboot update ubuntu` |
| Take back the last change of the versions | `doas netboot undo` |
| Free disk space | `doas netboot clean` |

`netboot -h` lists these commands; `netboot -h all` adds the maintenance
ones. Add `-n` to a command to see what it would do, without a change.

`netboot` with no command is the home screen. As your user (with doas,
it also shows the OS of each host):

```
$ netboot
Serves        OpenBSD 8.0, 7.9; Ubuntu 26.04.1
Checks        all pass
Hosts         lab10   Ubuntu 26.04.1  waits since 4 Dec 14:02
              lab4    OpenBSD 8.0     installed 4 Dec 13:29 (2 min)
Disk          /var: 59% used, 96.9 GB free
Updates       Ubuntu 26.04.2 is out (as of Mon 7 Dec)
Next:         start lab10 from the network (often F12),
              or start it from here: doas netboot wake lab10
```

- Checks: quick ones (dhcpd, tftpd and httpd run, and netboot serves what it
  chose). `doas netboot check` does them all.
- Updates: root's cron looks for newer versions each Monday at 04:00
  (`netboot update`). Only a look of the last 14 days counts.
- Left over (when there is some): a download, or a folder in /tmp, that a
  stopped run left. `doas netboot clean` removes them.
- Running (when there is one): a run of netboot that downloads or changes
  what netboot serves, such as `doas netboot os add oel9` in another window.
  Until it ends, its download is not "left over", and clean and reset
  wait for it.
- Next: the first step that applies, if any.

## Words

| Word | What it means here |
|---|---|
| host | A machine on the LAN that can start from the network (netboot). |
| serve | netboot serves an OS when it has its files, so that hosts can install it. add offers each OS that netboot serves. |
| install | To install a host: its next netboot installs its OS, with no questions, and erases its disk. |
| waits to install | A host after `netboot install`, until its install starts. After 24 hours it no longer waits. |
| release | Ubuntu 26.04, Oracle Linux 9, Alpine 3.25, FreeBSD 15, Proxmox VE 9.3, OpenWrt 25.12 or OpenBSD 8.0. netboot can serve more than one release of an OS. |
| version | A point release of a release: the vendor's build of it, such as Ubuntu 26.04.1, and later 26.04.2. netboot serves one version of each release, and none is a default. OpenBSD has no point releases: its version is its release. |
| cancel | To take back an install before it starts. |

The names before 2.11.0 still work: arm (install), disarm (cancel),
forget (remove), prune (clean), show (hosts). status alone is the home
screen; with an option, hosts.

## Before you start

- A host netboots only when dhcpd gives it a boot file. A new host on the
  LAN gets no boot file, so it does not netboot.
- An unattended install erases the whole disk.
- Secure Boot must be off. The boot files are not signed.
- Ubuntu's installer loads its ISO into memory. For Ubuntu 26.04 the host
  needs 12 GB of memory or more. For 24.04, whose ISO is bigger, it needs
  16 GB. With less, the installer runs out of memory and asks for a
  language: it did not get its answers.
- Each installed host has one user (NB_USER in netboot.conf by default),
  who logs in with an SSH key and uses sudo or doas without a password.
  The user gets a password only if you give one. Root is locked. The time
  zone is the one that netboot.conf gives (NB_TIMEZONE).
- Most commands need root. Use doas.

## How it works

netboot serves the files of one folder, /var/netboot/serve, to the hosts:
the boot scripts, the kernels, the installers and the answer files. Most
of them are hard links to the downloads in /var/netboot/dl. Three rules
keep an install safe while netboot changes that folder:

1. A version's files never change. Ubuntu 26.04.1 stays as it is until
   `doas netboot clean` removes it. A newer point release gets folders of
   its own (26.04.2).
2. A host's own files, its boot script and its answer files, are written
   when you install it. They name the folders of its version.
3. Each change is a rename. netboot writes a new file or folder under a
   hidden name, and then renames it into place. A host that fetches a
   file at that moment gets the old file or the new one, never half of
   each.

So you can add, update and remove versions, and install hosts, at any
time and in any order. One run of netboot at a time changes the folder:
another run waits up to 30 seconds, and then stops and says why.

netboot keeps a list of the changes of the versions: `doas netboot undo`
takes back the last one. A version that the server no longer serves keeps its
files, for undo, until `doas netboot clean`.

## Set up the server

netboot runs on OpenBSD. It needs:

- dhcpd, which gives the LAN its addresses and each host its boot file,
  and unbound, which gives the hosts' names. Both are in OpenBSD.
- The packages curl and sequoia-sq.
- dhcptool and unboundtool. They are not packages: each has a repository
  of its own, p4rol/dhcptool and p4rol/unboundtool. netboot add uses
  them to change dhcpd.conf and unbound.conf.
- Room for its files: about 30 GB for one version of each OS. init shows
  the size of each version, and stops when there is not enough room. A
  default OpenBSD install has a small /var (often under 1 GB), so the
  default folder, /var/netboot, holds no version. Choose a folder on a
  bigger file system, such as /home/netboot. Each folder above it must
  let all users in (as /home does, but not /usr/obj): else `netboot` as
  your user cannot show what it serves.

The examples below use 192.168.10.1 for the server's address on the LAN,
em0 for its LAN port and /home/netboot for netboot's folder. Use your own.

1. Set up dhcpd. /etc/dhcpd.conf must have a subnet for the LAN, such
   as:

   ```
   subnet 192.168.10.0 netmask 255.255.255.0 {
       option routers 192.168.10.1;
       option domain-name-servers 192.168.10.1;
       range 192.168.10.100 192.168.10.199;
   }
   ```

   Then start dhcpd on the LAN port:

   ```
   doas rcctl enable dhcpd
   doas rcctl set dhcpd flags em0
   doas rcctl start dhcpd
   ```

2. Start unbound: `doas rcctl enable unbound`, then
   `doas rcctl start unbound`. For the LAN's hosts to use it,
   /var/unbound/etc/unbound.conf must listen on the server's LAN address
   and let the LAN in (see unbound.conf(5)).
3. Install the packages: `doas pkg_add curl sequoia-sq`. Install dhcptool
   and unboundtool, each from a copy of its source: `doas make install`.
4. Install netboot, from a copy of its source: `doas make install`. It
   installs the script, its manual, its files in /usr/local/share/netboot,
   and examples in /usr/local/share/examples/netboot.
5. Make the folder for your settings, and copy the example settings into
   it. The examples are read-only: install makes copies that you can
   change.

   ```
   doas install -d -m 755 /etc/netboot /etc/netboot/keys
   cd /usr/local/share/examples/netboot
   doas install -m 644 netboot.conf inventory /etc/netboot/
   ```

6. Set the values in /etc/netboot/netboot.conf: the user and the SSH key
   of each installed host (NB_USER, NB_KEY_FILE), the LAN port
   (NB_LAN_IF), the server's address on the LAN (NB_SERVER_PRODUCTION),
   and netboot's folder (NB_ROOT). Put the public key in /etc/netboot/keys
   with mode 644: netboot reads it as any user.
7. Set up httpd, tftpd, slowcgi, cron and newsyslog as the examples in
   /usr/local/share/examples/netboot show. Four files name the server's
   address or netboot's folder: httpd.conf, rc.conf.local, crontab and
   newsyslog.conf. These commands put them in place with your values:

   ```
   A=192.168.10.1 R=/home/netboot
   cd /usr/local/share/examples/netboot
   sed "s|192.168.10.1|$A|; s|/var/netboot|$R|g" httpd.conf |
       doas tee /etc/httpd.conf > /dev/null
   doas httpd -n
   doas rcctl enable tftpd httpd slowcgi
   doas rcctl set tftpd flags -4 -i -v -l $A $R/serve/tftp
   doas rcctl set slowcgi flags -p $R/serve/cgi -s $R/serve/www/run/slowcgi.sock
   sed -n "/^\//s|/var/netboot|$R|p" newsyslog.conf |
       doas tee -a /etc/newsyslog.conf > /dev/null
   ```

   Then add the two lines of the example crontab to root's crontab:
   `doas crontab -e`. Do not start tftpd, httpd or slowcgi: they need the
   folder that init makes, and init starts them.

A new release of netboot: `doas make install` again, then
`doas netboot refresh`. make install replaces the files in
/usr/local/share/netboot, but not your settings in /etc/netboot.

## Set up netboot

When the server is set up, netboot has no downloads and nothing to serve.
Then:

1. Set up netboot: `doas netboot init`.
2. If dhcpd.conf has hosts already, give unbound their names:
   `dhcptool export hosts | doas unboundtool import`. With no hosts,
   there is nothing to import: init leaves this step out.
3. Make each host netboot: `doas netboot add`.

init checks what netboot needs: curl, sq, signify, dhcptool and
unboundtool. Then it looks up the size of each version in its own list,
and shows them in a table before it asks the first question:

```
  VERSION             DOWNLOAD   ON DISK
  OpenBSD 8.0           1.0 GB    1.0 GB
  OpenBSD 7.9           1.0 GB    1.0 GB
  Ubuntu 26.04.1        2.9 GB    3.1 GB
  Oracle Linux 9.9     17.1 GB   17.1 GB  needs 34.1 GB free to unpack it
  Alpine 3.25.0         1.9 GB    3.5 GB
```

ON DISK is what stays on the disk after the download. An ISO image of
that version in the folder that NB_ISO_IMAGES names is used, and is not
downloaded again.

For each version, init asks if the server is to serve it, such as "Serve
Ubuntu 26.04.1? (y/n) [y]". Each host installs one of the versions that
netboot serves: when you set up a host with `netboot add`, you choose which.
Another version, such as Ubuntu 24.04, comes later with `netboot os add`
(see "More than one version").

Then init shows your choices and the total, and asks before it starts.
When the file system of NB_ROOT does not have room for your choices and
2 GB more, init stops and changes nothing: choose fewer versions, or
another NB_ROOT (see "Set up the server").

It downloads and checks each version, makes the folder that netboot
serves and checks it, starts tftpd, httpd and slowcgi, and checks the
server. When that check fails, init says so and exits 1: mend what the
FAIL lines name, then run `doas netboot check`. It shows one line for each
version:

```
3. Download and check (23.8 GB)
  OpenBSD 8.0: downloading and checking, please wait... done.
  OpenBSD 7.9: downloading and checking, please wait... done.
  Ubuntu 26.04.1: downloading and checking, please wait... done.
  Alpine 3.25.0: downloading and checking, please wait... done.
  Oracle Linux 9.9: downloading and checking, please wait... done.
  iPXE boot files: copying and checking... done.
4. What netboot serves
  Making and checking the folder that netboot serves, please wait... done.
  started:    tftpd
  started:    httpd
  started:    slowcgi
  netboot now serves: OpenBSD 8.0, 7.9; Ubuntu 26.04.1; Oracle Linux 9.9;
    Alpine 3.25.0
```

Ubuntu and Oracle sign a small file of checksums: init checks its
signature before it downloads the image. Then the image must have the
SHA256 that the signed file gives. Oracle's DVD is removed when its files
are copied out, because nothing reads it again. When a check fails, the
line says FAILED and why. Run `doas netboot init`
again: what is downloaded stays.

If you saved the host records on the old server (`netboot save`), give
the file to init: `doas netboot init -s /root/netboot-hosts`. init restores
them first. Then it offers the versions that the old netboot served, and
those of netboot's own list for each OS that the old server did not
serve.

## Choose the OSes

netboot serves each OS that init chose. To change that later:

- Serve another OS: `doas netboot os add alpine`. With no version, os add
  takes the newest one in netboot's own list.
- Stop serving one: `doas netboot os remove alpine`. Then free its
  downloads: `doas netboot clean`.

os add shows what the version needs, and asks before it downloads:

```
$ doas netboot os add alpine
Add Alpine 3.25.0 to what netboot serves.
  needs:      1.9 GB to download, 3.5 GB on disk
  Go ahead? (y/n) [y]:
  Alpine 3.25.0: downloading and checking, please wait... done.
netboot now serves: OpenBSD 8.0, 7.9; Ubuntu 26.04.1; Alpine 3.25.0
A host gets Alpine when you choose it in netboot add.
```

netboot serves the new version at once, also while a host waits to install
or installs: the files of that host do not change.

os remove refuses while a host record names the OS, or a host waits to
install it. add and install offer only the versions that netboot serves.

OpenWrt installs from Alpine's netboot files (see "An OpenWrt host"), so
netboot must serve Alpine to serve OpenWrt. os add openwrt refuses without
Alpine. os remove refuses to remove the last Alpine while netboot serves
OpenWrt, and an Alpine version while an OpenWrt host waits to install
from it.

## More than one version

netboot can serve more than one release of an OS, such as Ubuntu 26.04 and
24.04, or OpenBSD 8.0 and 7.9. Each one counts the same.

1. Add one: `doas netboot os add ubuntu 24.04`.
2. Install a new host with it: `doas netboot add`, which asks for the
   version and suggests the newest. Or give it:
   `doas netboot add -o ubuntu -v 24.04`.
3. Give it to a host that add made: `doas netboot install -v 24.04 NAME`.
   This changes the host's record, then asks whether to install the host
   now. Enter installs it later.
4. Stop serving it: `doas netboot os remove ubuntu 24.04`.

os add takes the version from netboot's own list (share/versions.d) when
it has it. Otherwise it finds the version at the vendor and checks its
signature, as update does. For Ubuntu, a release (24.04) gives its newest
point release.

A host record names a release, such as 24.04, not a point release. When
update brings a newer point release of it, the host gets that one at its
next install. netboot serves one point release of each release: os add
refuses a second one, and says to use update.

OpenBSD's boot loaders come from its newest version. They start the other
version's bsd.rd, which is in tftp/openbsd/VERSION.

## Where things are

The paths below are for the default NB_ROOT, /var/netboot. With another
NB_ROOT, the paths in it change to match.

| What | Where |
|---|---|
| The script | /usr/local/sbin/netboot |
| Its manual | `man netboot`: each command and its options. `netboot COMMAND -h` gives the options too |
| Your settings | /etc/netboot/netboot.conf |
| Your machines, for the firmware question of add | /etc/netboot/inventory |
| The SSH keys that hosts get | /etc/netboot/keys |
| Examples of the server's settings | /usr/local/share/examples/netboot |
| Its default settings and templates | /usr/local/share/netboot (from share/ in netboot's source) |
| The vendors' keys, for `verify` | /usr/local/share/netboot/keys/vendor |
| What netboot knows of each OS, one file each | /usr/local/share/netboot/os |
| netboot's own list of versions, which init offers | /usr/local/share/netboot/versions.d |
| One record for each host that `add` made | /var/netboot/hosts (root only) |
| Downloads (ISOs, OpenBSD sets, iPXE) | /var/netboot/dl |
| What netboot serves | /var/netboot/serve |
| One file for each version that netboot serves | /var/netboot/serve/versions |
| The versions that netboot served before, for undo | /var/netboot/serve/versions.old (until clean) |
| The rehearsal folder | /var/netboot/stage |
| httpd logs | /var/netboot/logs |
| tftpd log | /var/log/daemon (each request, from tftpd -v) |
| What netboot did | /var/log/messages (tag netboot) |

tftpd serves /var/netboot/serve/tftp on port 69. httpd serves
/var/netboot/serve/www on port 80. Both listen only on the server's
address on the LAN.

make install replaces the files in /usr/local/share/netboot. Put your
changes in /etc/netboot/netboot.conf, not there: its values come after
the defaults.

## Add a host

One command does all of it: `doas netboot add`.

It asks its questions, shows a summary, and changes nothing until you say
yes. Enter takes the value in brackets. A question with choices shows them
as a list, one on each line, and you type a number:

```
OS to install:
  1  Ubuntu        26.04.1, 24.04.5
  2  Oracle Linux  9.9
  3  Alpine        3.25.0, 3.23.8
  4  OpenBSD       8.0, 7.9
Choice: 1
Ubuntu version:
  1  26.04.1 (default)
  2  24.04.5
Choice [1]:
```

| Question | Default | Notes |
|---|---|---|
| Host name | | lower case, digits and `-` |
| Firmware | BIOS | or UEFI, or detect: see below. A host that netboots already: the firmware of its boot file |
| MAC address | from the detection | or type it, or pick a machine that got an address lately |
| Fixed address | the first free one | |
| OS | | Ubuntu, Oracle Linux, Alpine, OpenBSD, FreeBSD, Proxmox VE or OpenWrt (only those that netboot serves) |
| Version | the newest | asked only when netboot serves more than one of the OS. The record keeps its release (26.04) |
| Ubuntu install | minimized | or standard |
| Disk | the first internal disk | or its name: sda, nvme0n1 (sd0 for OpenBSD; ada0, nda0, vtbd0 for FreeBSD). Proxmox VE: its name only |
| Erase | quick | or full, see below. Proxmox VE: quick only, not asked |
| User | NB_USER | OpenWrt: root only, not asked |
| SSH public key file | NB_KEY_FILE | |
| Password | none: key only | typed twice, not shown. Proxmox VE needs one, for root and the user. OpenWrt needs one, for root |
| Use the package proxy | yes | asked only when netboot.conf names one (NB_PROXY_URL) |
| Update the packages at the end of the install | no | see below. Ubuntu: all the updates, or the security fixes only. OpenWrt: no, not asked |
| Install at its next netboot | yes | this erases the disk |

Then add does each step:

1. It gives the host its fixed address and its boot file in dhcpd.conf.
2. It tests dhcpd.conf, and restarts dhcpd.
3. It gives unbound the host's name, NAME.home.arpa.
4. It writes the host's record in /var/netboot/hosts.
5. With "yes" to the last question, the host waits to install.

To see the summary without a change, add `-n`: `doas netboot -n add`.

### The same add as one command line

After its questions, add shows the same add as one command line. It
shows it also after `-n`, and after the answer n to "Go ahead". Copy it
to make the next host without the questions:

```
The same add as one command line:
doas netboot add -y -n lab4 -m 3c:ec:ef:12:34:56 -a 192.168.10.31 -f uefi \
    -o alpine -v 3.25 -d auto -e full -u alice \
    -k /etc/netboot/keys/alice.pub -p none -x yes -U no -A no
For another host: change -n and -m, and give -a auto.
```

- The line has each value as add decided it: the firmware that it
  detected, and the address that it chose.
- A host with no password: the line has `-p none` and `-y`. It asks
  nothing.
- A host with a password: the line has no `-p` and no `-y`. It asks only
  for the password and "Go ahead". The line never shows the password
  hash: the line goes into your shell's history and your notes.
- `doas netboot hosts NAME` shows the line of a host that has a record,
  with `-A no`.

add (and remove) change /etc/dhcpd.conf on this server. If you keep a
copy of that file somewhere else, copy the server's file there
afterwards.

### Detect the firmware

With "detect", add asks you to start the machine from the network once,
for example with F12. It waits up to 5 minutes for the machine's first
DHCP request on this server's LAN port, and reads its MAC address and its
firmware (BIOS or UEFI) from it. A machine that is new to dhcpd.conf gets
an address but no boot file, so it gives up and starts its disk.

If no request comes, add asks for the firmware and the MAC address.

With "yes" to "Install at its next netboot", that same start may become the
install: add changes dhcpd within seconds, before the firmware asks for
its boot file (pilot, 2026-12-01). The machine then shows the 15-second
warning, where you can still stop it.

### A disk, a password and the proxy

- The first internal disk is the first by name that is not removable and
  not on USB. On a machine with more than one internal disk, give its name.
- The password is kept only as a hash (bcrypt). It goes into the host's
  record and its answer file, and nowhere else. While a host waits to
  install, anyone on the LAN can fetch its answer file. Key only avoids
  that.
- With the proxy, the install and the installed system get their packages
  through the proxy that netboot.conf names (NB_PROXY_URL), such as
  Squid, which caches them. OpenBSD and Alpine then use their mirrors'
  plain HTTP addresses, which the proxy can cache. Both check package signatures.

### Updates at the end of the install

With yes to "Update the packages" (`-U yes`), the install updates the
new system before its first start:

| OS | The update |
|---|---|
| OpenBSD | syspatch, then a kernel linked again with the patches |
| FreeBSD | freebsd-update, then pkg upgrade |
| Oracle Linux | dnf upgrade, with the UEK repository that the installer chooses |
| Alpine | apk upgrade, from Alpine's mirror |
| Ubuntu | all the updates. With no, the security fixes only: Ubuntu's installer always gets those |
| Proxmox VE | all the updates (apt dist-upgrade), at its first start, not in the install |
| OpenWrt | none: OpenWrt updates with a new image. Install the host again with a newer version. `-U yes` stops add |

- The install takes longer. In the rehearsals, Oracle Linux took 4
  minutes more, and FreeBSD 6 minutes more.
- The first start runs the new kernel.
- If the update fails, the install goes on, and the host is installed.
  `netboot hosts` and `netboot watch` show that its update failed. The
  host keeps the log of the update: /var/log/netboot-update.log
  (Oracle Linux: /root/netboot-update.log). Update it by hand.
- The default is no: the install is quicker, and you can do other work
  on the host before its first update.

### Use add in a script

Each question has an option, and `-y` takes the defaults for the rest:

```
doas netboot add -y -n lab1 -m 3c:ec:ef:12:34:56 -f uefi -o ubuntu
```

| Option | Question |
|---|---|
| `-n NAME` | host name |
| `-m MAC` | MAC address |
| `-a ADDRESS` or `auto` | fixed address (`auto`: the first free one) |
| `-f bios`, `uefi` or `detect` | firmware (default: bios) |
| `-o ubuntu`, `oel9`, `alpine`, `openbsd`, `freebsd`, `proxmox` or `openwrt` | OS |
| `-v VERSION` | version, or its release (24.04) |
| `-s minimized` or `standard` | Ubuntu install |
| `-d DISK` or `auto` | disk |
| `-e quick` or `full` | erase (default: quick) |
| `-u USER`, `-k KEYFILE` | user and key |
| `-p HASH` or `none` | password, as a hash from `encrypt -b a` |
| `-x yes` or `no` | proxy |
| `-U yes` or `no` | update the packages at the end of the install |
| `-A yes` or `no` | install at its next netboot |

### Set the firmware

- BIOS: put the network first in the boot order, or use the one-time boot
  menu (often F12).
- UEFI: keep the disk first. Use the one-time boot menu to netboot. With
  the network first, the firmware takes some minutes to get to the disk
  after the menu: it tries IPv6 and HTTP boot first.

### Install by hand

A host that does not wait to install starts from its disk at once, also
when it netboots first.

To install Ubuntu, Oracle Linux, Alpine, FreeBSD, Proxmox VE or OpenWrt by hand: `doas netboot
install -i NAME`. For OpenWrt, Alpine's live system starts: log in as
root, and write the image that the screen names to the disk (it is
gzipped). At its next netboot the host shows a warning, then starts the
installer with no answer file and no erase script. The installer asks its
usual questions, the disk too. When the host has fetched its script, it no
longer waits to install, and netboot does not follow the install further:
`netboot hosts` shows "by hand".

On an OpenBSD host, the boot loader starts the local disk after 5 seconds.
To install by hand, type `boot tftp:bsd.rd` at the `boot>` prompt. For
another version that netboot serves, such as 7.9: `boot
tftp:openbsd/7.9/bsd.rd`. The boot loader shows these lines.

## Install a host again

A host that add made keeps its record. To install it again with the same
answers: `doas netboot install NAME`. It shows what it erases and what it
installs, and asks you to type the host's name. To change an answer, run
add again with the same name. It keeps the host's MAC and address. To
give it another version that netboot serves:
`doas netboot install -v 24.04 NAME`.

`netboot hosts` lists the hosts: each one's OS, address, and where its
install is. `netboot hosts NAME` shows one host.

A host that has not started its install within 24 hours no longer waits
to install: a reboot days later does not erase its disk. NB_INSTALL_HOURS
in /etc/netboot/netboot.conf changes the hours; 0 is no limit.

To start a host from this server, if its network card and firmware have
wake-on-LAN on: `doas netboot wake NAME`, or `doas netboot install -w
NAME` to install it and start it in one step.

The rehearsals use an inventory file, not records: `doas netboot -i
FILE install NAME`, with lines `NAME OS DISK [ERASE [UPDATE]]`
(/etc/netboot/inventory by default).

### How the disk is erased

Before a Linux or FreeBSD installer touches the disk, it gets the host's
erase script from this server (hosts/MAC.erase.sh) and runs it. If the script cannot be
fetched, or fails, the install stops and the disk is not partitioned.

The script finds the disk (the first internal disk, or the one you
named). It switches off LVM, RAID and swap on the disk, and stops if
something still uses it. Then it erases the disk, as the Erase answer
says:

| Erase | What it does | When |
|---|---|---|
| quick | zeroes the first 16 MiB of each partition there now, and the first and last 16 MiB of the disk. For FreeBSD, also the last 16 MiB of each partition, where ZFS keeps two of its labels | the default |
| full | zeroes the whole disk | before the disk goes to someone else, or after an install that stops on old data |

A quick erase takes seconds. It removes what makes an installer use the
old disk: partition tables, LVM, RAID and ZFS labels. It is not a wipe:
old data deeper in the disk stays. A full erase of a 32 GB disk takes
under a minute; on a large hard disk it can take hours. Old data broke
two installs in the pilot, before there was an erase script.

OpenBSD's installer has no step before it partitions the disk. It has not
had a problem with old data.

Proxmox VE's installer has no such step either, but it erases the disk
itself before it partitions it: old LVM and ZFS labels, the first 16 MiB
of each partition, and the partition table. That is a quick erase, so
add does not ask: a Proxmox VE host has no full erase. It touches only
the disk that you named.

### What happens

1. The host shows a warning for 15 seconds: the OS, the host and the disk.
2. The installer starts and gets its answer file from this server. A Linux or
   FreeBSD installer then erases the disk.
3. Each minute, root's cron runs `netboot reap`. When the httpd log
   shows that the installer got its answer files, the host no longer
   waits to install.
4. The install ends and the host restarts. It no longer waits to install,
   so iPXE, or OpenBSD's boot loader, starts the new system on the disk.

This happens only once. If the installer does not get all its answer
files, the host no longer waits 2 hours after the install started.

An install takes 2 to 20 minutes. Alpine is the fastest and Ubuntu is the
slowest.

A FreeBSD host needs at least 2 GB of RAM: its installer runs from RAM.
In a rehearsal, 1.5 GB was enough and 1 GB was not.

A Proxmox VE host needs at least 6 GB of RAM with BIOS, and 8 GB with
UEFI: iPXE loads the installer's whole ISO (1.8 GB) into RAM. With less,
the host stops 2 to 3 seconds after its kernel starts ("Initramfs
unpacking failed").

An OpenWrt host needs at least 1 GB of RAM for the install. In a
rehearsal, 768 MB was enough and 512 MB was not.

### After the install

- Log in: `ssh USER@NAME.home.arpa`.
- Ubuntu and Oracle Linux use sudo. OpenBSD, Alpine and FreeBSD use doas.
- FreeBSD is on ZFS, on the whole disk, with 2 GB of swap. It starts with
  BIOS and with UEFI.
- Proxmox VE is on ZFS (rpool), on the disk that you named. Its web page
  is https://NAME.home.arpa:8006: log in as the user or as root, realm
  "Linux PAM", with the password. The user has sudo and the web page's
  Administrator role. root logs in with SSH with the key only. The
  enterprise repositories are off, and no-subscription is on.
- Proxmox VE makes the user and does the rest at its first start, 1 to 4
  minutes after the install. It calls home at the end of that. Its log:
  /root/netboot-firstboot.log.
- Packages and updates come from each OS's own mirrors on the internet,
  not from this server, through Squid if you said yes to the proxy.

### An OpenWrt host

OpenWrt has no installer. Its host gets Alpine's netboot files from
the server. Alpine's live system erases the disk, writes OpenWrt's image to it,
checks the SHA256 of what is on the disk, and puts the host's settings on
the image. Then the host starts OpenWrt from its disk, which reads the
settings at its first start, and calls home.

OpenWrt's own settings make a router: a DHCP server and IPv6 router
advertisements on its LAN port. On the server's LAN, those would give other
hosts wrong addresses. So the host's settings make it a client on one
port:

- Its port with the host's MAC gets its address from this server's DHCP server
  (its fixed address). It has no WAN.
- Its DHCP, DHCPv6 and router advertisement servers are off.
- SSH takes the key only: `ssh root@NAME.home.arpa`. The web page (LuCI)
  is http://NAME.home.arpa: log in as root, with the password.
- With the proxy, apk in a shell gets its packages through the server's Squid.
- It uses only the first 120 MB of the disk.

If the write or its check fails, Alpine zeroes the start of the disk, so
the host does not start OpenWrt's own settings. `netboot watch` then
stops at "erases its disk".

Make it a router only when you take it off the server's LAN. Do not reset it
on this server's LAN (`firstboot`, or the reset in LuCI): that brings back
OpenWrt's own settings, with its DHCP server. Unplug it first, or install
it again.

## Watch an install

`netboot watch NAME` follows a host's install as it goes, and says when a
step does not come:

```
$ netboot watch lab10
lab10: installs Ubuntu 26.04.1 (UEFI), erases the first internal disk
  10:02:11  got its address, 192.168.10.30
  10:02:12  loaded its boot file
  10:02:14  started its install
  10:02:16  loaded the installer
  10:03:40  fetched its answer files: installing
  10:03:52  erases its disk
  10:14:52  the install has finished: it starts from its disk
  10:16:30  answers on SSH: ssh alice@lab10
Installed in 13 min.
```

- Its address and boot file come from /var/log/daemon (dhcpd and tftpd),
  which root and the group wheel can read. The other steps are its
  requests to httpd.
- Each installer calls home as its last step: it asks the server for
  /done?NAME. That never stops an install.
- With no NAME, `netboot watch` lists the hosts that have an install to
  follow and asks which one: its number or its name. An install that goes
  on comes first, and the first of them is the default.
- Ctrl-C stops the watching, not the install.
- For a host whose install has ended, watch shows its last install, from
  the history.

reap writes each step of each install to /var/netboot/history: when the
host waits to install, when its install begins, when it fetches its answer
files, when it calls home, and when it answers on SSH. Each step has the
time of its request in httpd's log, not the time that reap ran (once a
minute), so a short install shows how long it really took. `netboot hosts` and
the home screen show where each install is: waits, started, installing,
installed (and how long it took), stalled (no call home within 3 hours) or
cancelled.

For the whole picture, start the dashboard as your own user:
`mon_tmux.sh netboot`.

The NETBOOT window has four panes:

- httpd requests: the time, the client, the status, the size, the program
  and the file. Green is a file sent, yellow is a file not found.
- pfrate: the traffic of the pf labels TFTP and Netboot.
- tftpd and netboot: each TFTP request, and each install, start and cancel.
- health: dhcpd, tftpd and httpd, the hosts that wait to install, and the
  hosts that have a boot file.

A "nak: File not found" from tftpd is usually not a problem. OpenBSD's boot
loader asks for files that it can do without, such as etc/random.seed.

## Stop an install

During the 15-second warning:

- iPXE (Linux hosts): press `c`. The host then starts from its disk.
  The install is cancelled at once.
- OpenBSD: type `boot hd0a:/bsd` at the `boot>` prompt. Then run
  `doas netboot cancel NAME`.

Before the host starts: `doas netboot cancel NAME`.

After the installer started, the disk is already being erased. Let the
install finish, then install again.

## Take a host out of netboot

`doas netboot remove NAME` cancels the host's install, takes away its
boot file and deletes its record. The host keeps its fixed address and its
name.

`doas netboot remove -r NAME` also removes the host from dhcpd.conf and
from unbound.

## New versions

A new version is one of two kinds:

- A newer point release of a release that netboot serves, such as Ubuntu
  26.04.2 for 26.04. update serves it in place of the old one.
- A new release, such as OpenBSD 8.1 or Ubuntu 28.04. os add serves it
  beside the others. No host gets it until you give it to the host.

1. See what is new: `netboot update`, for each OS that netboot serves. Root's
   cron does this each Monday at 04:00, and the home screen (`netboot`)
   says when a newer version is out, with the command that gets it.
2. A newer point release: `doas netboot update ubuntu`.
3. A new release: `doas netboot os add openbsd 8.1`. Then give it to a
   host: `doas netboot install -v 8.1 NAME`.
4. Test the servers: `doas netboot probe -l`.

`netboot update` with no OS only looks: it downloads the vendors' lists and
signatures, and nothing more. A look that fails says why: a signature that
is not good is news. As root, it keeps what it found in
/var/netboot/updates, for the home screen; `-n` keeps nothing.

update finds the newest point release of each release that netboot serves,
and checks the vendor's signature first. Then it checks the space, and
asks before it downloads the version. Then it serves it in place of the
old one:

```
$ doas netboot update ubuntu
Ubuntu 26.04.2 is out. netboot serves 26.04.1.
  signature:  good: SHA256SUMS, signed by 843938DF228D22F7B3742BC0D94AA3F0EFE21092
  needs:      2.9 GB to download, 3.1 GB on disk
Hosts that install Ubuntu 26.04 get 26.04.2 from now on.
lab10, which waits to install, keeps 26.04.1.
  Go ahead? (y/n) [y]:
  Ubuntu 26.04.2: downloading and checking, please wait... done.
netboot now serves: OpenBSD 8.0, 7.9; Ubuntu 26.04.2; Oracle Linux 9.9;
  Alpine 3.25.0
Back to 26.04.1: doas netboot undo
```

A host that waits to install keeps the files that it was given, with the
old point release. A host that you install later gets the new one.

| OS | update serves | A new release |
|---|---|---|
| Ubuntu | the newest point release of each series that netboot serves | `os add ubuntu 28.04` |
| Oracle Linux | the newest update of Oracle Linux 9 | none: Oracle Linux 10 is another family, with another kickstart |
| Alpine | the newest point release of each branch that netboot serves | `os add alpine 3.26` |
| OpenBSD | none: syspatch updates an installed host | `os add openbsd 8.1` |
| FreeBSD | the newest minor release of each major release that netboot serves (15.2 in place of 15.1) | `os add freebsd 16.0` |
| Proxmox VE | none: each version is a release of its own, and apt updates an installed host | `os add proxmox 9.4` (an older one too, such as 9.1) |
| OpenWrt | the newest release of each series that netboot serves (25.12.7 in place of 25.12.6). A host gets it when you install it again | `os add openwrt 26.1` |

If you have the ISO image of a newer point release already, such as one
in the folder that NB_ISO_IMAGES names, give it to import. It needs the vendor's name of the
file. Its SHA256 must be the one that the vendor signed:

```
doas netboot import /var/iso/OracleLinux-R9-U9-x86_64-dvd.iso
```

import links the file into /var/netboot/dl/iso, so it is not downloaded
again. Then it goes on as update does.

### Where the versions are

Each version that netboot serves has a file of its own in
/var/netboot/serve/versions, such as ubuntu-26.04.1.conf: its file names,
URLs and SHA256s. netboot's own list has versions in the same way, in
/usr/local/share/netboot/versions.d. init offers those to a new server.

- See what netboot serves: `netboot versions`. It also says when the
  own list has other versions.
- Each version, served or not, in its own list or not, and how many
  host records name its release: `doas netboot versions -l`.

### How verify checks the signatures

fetch checks each download against the SHA256 in its version's file. verify
makes sure that each SHA256 is the vendor's: it checks the vendor's
signature with sq (the sequoia-sq package) and the vendor's key in
/usr/local/share/netboot/keys/vendor.

| OS | What the vendor signs |
|---|---|
| Ubuntu | SHA256SUMS, in SHA256SUMS.gpg |
| Oracle Linux | the checksum file, clearsigned. Only the signed text counts |
| Alpine | each image, in its .asc. verify reads the images that fetch keeps |
| OpenBSD | the sets, in SHA256.sig. verify uses signify, as fetch does |
| FreeBSD | the SHA256 of the ISO image, in the release announcement (announce.asc), clearsigned. Only the signed text counts. fetch checks the dist sets against the MANIFEST in the image |
| Proxmox VE | SHA256SUMS, in SHA256SUMS.asc |
| OpenWrt | sha256sums, in sha256sums.asc. fetch also keeps the size and SHA256 of each image unpacked, which the install checks on the disk |

Each key file must hold only the key that versions.conf names
(NB_UBUNTU_SIGNER, NB_OEL_SIGNER, NB_ALPINE_SIGNER, NB_FREEBSD_SIGNER,
NB_PROXMOX_SIGNER, NB_OPENWRT_SIGNER). verify does not need
root. `netboot verify ubuntu` checks one OS.

For OpenBSD, fetch and verify use the key of the new release in
/etc/signify. Each OpenBSD release has the key of the next one. iPXE has
no vendor signature: ipxe-build/build.sh makes the same files again
(docs/development.md).

## Roll back

`doas netboot undo` takes back the last change of the versions: an os
add, an os remove, an update or an import.

1. See what it would do: `doas netboot undo -n`.
2. Do it: `doas netboot undo`.
3. Test: `doas netboot probe -l`.

| The last change | What undo does |
|---|---|
| os add | the server stops serving that version |
| os remove | netboot serves the version again |
| update or import | netboot serves the old point release again, in place of the new one |

Run `undo` again to make the change again. undo refuses when
`doas netboot clean` has removed the files that it needs, or while a host
waits to install the version that it would take out.

A new release of netboot itself: to go back, install the release before
with `doas make install`, then run `doas netboot refresh`.

## Clean up

A version's folders take little room: they are hard links to the files in
/var/netboot/dl. The downloads are large (about 29 GB for one version of
each OS).

1. See what would go: `netboot clean -n`.
2. Remove it: `doas netboot clean`.

clean removes the versions that netboot served before, when nothing needs
them: undo does not need the version, and no host waits to install it.
`netboot versions -l` shows them as "before". clean also removes the
downloads that no version that stays uses. It asks first. update offers
the same when the disk has no room for a new version.

clean also removes what a stopped run left (the home screen lists it under
"Left over"): a download that no version uses, such as the .part of an
init that was stopped, a hidden folder in /var/netboot/serve, and a
folder /tmp/netboot-* that has not changed for a day. A download that was
written in the last 2 minutes stays, as a run may be downloading it. To go
on with a stopped download instead, run the command that downloads that
version again, such as `doas netboot os add oel9`: it goes on from where
it stopped.

While another run of netboot downloads or changes what netboot serves (such
as an os add in another window), clean stops and says so: run it again
when that run has ended.

## Start again

`doas netboot reset` takes netboot back, part by part. It asks about each
part, from the least to the most drastic, and shows what each holds now:

1. Cancel the installs that wait to start.
2. Take the hosts out of netboot: their boot files and records.
3. Also remove those hosts from dhcpd.conf and unbound.
4. Remove the rehearsal folder and the versions that netboot served before.
5. Remove what netboot serves, and its versions: no host can netboot until
   `netboot init`.
6. Remove the downloads.
7. Empty the logs.

reset does not ask about a part that has nothing to do. Then it shows what
it will do, and you type `reset`. It saves the host records first, to
/root/netboot-hosts.STAMP.

If you keep part 5, netboot serves the same files as before. reset then
tells you what netboot serves and what is next. Without the downloads (part
6), run `doas netboot fetch` before `os add`, `update` or `build`. To start
again, reset part 5, then run `doas netboot init`.

- See what it would do: `doas netboot reset -n -a`.
- Choose every part, and still type `reset`: `doas netboot reset -a`.
- Every part, with no question: `doas netboot reset -ay`.

With every part, the server is as before `netboot init`. To start
again: `doas netboot init -s /root/netboot-hosts.STAMP`. reset never
touches /etc/netboot, the files that make install installs, the folder
of ISO images or the dhcpd.conf backups.

## Keep the hosts for a new server

/etc/dhcpd.conf has the hosts: keep a copy of it. Their records (the OS,
the disk, the password hash and the proxy of each) are only on this
server, in
/var/netboot/hosts.

1. Save them: `doas netboot save /root/netboot-hosts`. The file also
   holds the versions that netboot serves.
2. Copy the file to a safe place. It holds the password hashes.
3. On the new server, after "Set up the server":
   `doas netboot init -s netboot-hosts`.
   init restores the records, and offers the saved versions.

On a server that is set up, `doas netboot restore netboot-hosts` puts back
the records only. It names each saved version that netboot does not serve,
with the os add that serves it.

## Check the server

The home screen (`netboot`) does the quick checks: dhcpd, tftpd and httpd
run, and netboot serves what it chose.

`doas netboot check` checks this server: the folder that netboot serves,
tftpd and httpd, the reap job, the boot file of each host, the vendors'
keys, and that netboot's own files in the folder are up to date.

newsyslog turns the httpd logs over by size: access.log at 1 MB and
error.log at 250 KB, 7 of each. They are not compressed, as reap reads the
end of access.log.0.

## Problems

| What you see | What to do |
|---|---|
| The host does not netboot | `dhcptool hosts -b` lists the hosts that have a boot file. Check the firmware's boot order. |
| add finds no request | The machine did not start from the network in 5 minutes. Give the firmware and the MAC address when add asks. |
| The host starts from its disk, but does not install | The host does not wait to install: `netboot hosts`. |
| install refuses the host | Read the message: the record, the boot file or the fixed address. |
| The host installs again at each start | Its wait to install did not end. Check root's cron: `doas crontab -l`. Then `doas netboot cancel NAME`. |
| The installer cannot get its answer file | The host stopped waiting too soon: `grep netboot /var/log/messages`. Install it again. |
| The console shows "netboot erase: stopped" | Read the line before it. "is still in use" or "is mounted": something in the installer uses the disk. "is not zero": the disk did not take the zeros after 30 seconds. "no internal disk": name the disk with add. Cancel, look at the disk, install again. |
| A Linux installer stops before it partitions the disk | The erase script did not come: `grep erase.sh /var/netboot/logs/access.log`. Arm the host again. |
| A UEFI host waits minutes before its disk | Its network is first in the boot order. Put the disk first. |
| "another run of netboot changes /var/netboot/serve now" | Wait for that run to end (the home screen shows it under "Running"), then run the command again. |
| "netboot's own files are older than netboot" | `doas netboot refresh`. |
| init stops: "not enough space for /var/netboot" | Choose fewer versions, or set NB_ROOT in /etc/netboot/netboot.conf to a folder on a bigger file system, and change the other three files to match (see "Set up the server"). |
| init or check: "httpd does not run" | Read the end of /var/log/daemon. "failed to open log file": httpd.conf's logdir must be NB_ROOT/logs. |
