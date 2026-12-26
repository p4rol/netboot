# netboot

netboot installs an operating system on the hosts of a LAN, over the
network. It runs on an OpenBSD server on that LAN, with OpenBSD's own
dhcpd, tftpd and httpd. A host that waits to install starts from the
network at its next start, and installs with no questions. Other hosts
start from their disks.

It installs:

- OpenBSD
- Ubuntu server
- Oracle Linux 9
- Alpine Linux
- FreeBSD
- Proxmox VE
- OpenWrt (x86_64 PCs and VMs)

It is one script for OpenBSD's `ksh`. It downloads each OS from its
vendor, checks it, and serves it to the hosts. The manual, `netboot(8)`,
gives every command and option. [docs/guide.md](docs/guide.md) tells you
how to set up the server and use netboot.

## Example

`netboot` alone shows where things stand, and what to do next:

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

`doas netboot add` sets up a host: its fixed address and boot file in
dhcpd.conf, its name in unbound, the OS, the disk and the user. Then the
host installs at its next netboot:

```
$ doas netboot install lab10
$ doas netboot wake lab10
$ netboot watch lab10
```

## Commands

| Command | What it does |
|---|---|
| `netboot` | shows where things stand, and what to do next |
| `netboot init` | sets up netboot on a new server |
| `netboot add` | sets up a host |
| `netboot hosts` | lists the hosts |
| `netboot install NAME` | installs a host at its next netboot (erases its disk) |
| `netboot wake NAME` | starts a host from here (wake-on-LAN) |
| `netboot watch NAME` | follows an install, to the end |
| `netboot cancel NAME` | cancels an install that has not started |
| `netboot os add OS` | serves another OS, or another release |
| `netboot update` | looks for newer versions, and gets them |
| `netboot undo` | takes back the last change of the versions |
| `netboot clean` | frees disk space |

`netboot -h all` lists the maintenance commands too. `-n` shows what a
command would do, with no change.

## What it does with your files

- An install erases the whole disk of its host. A host installs only
  after `netboot install`, within 24 hours, and only once.
- netboot changes `/etc/dhcpd.conf` and unbound only through dhcptool and
  unboundtool, which keep their own backups.
- Its own files are in one folder, `/var/netboot` by default. Your
  settings are in `/etc/netboot`.
- `netboot undo` takes back the last change of what netboot serves.

## Limits

- The server runs OpenBSD, with dhcpd for the LAN.
- The hosts are x86_64 PCs and VMs, with BIOS or UEFI. Secure Boot must be
  off: the boot files are not signed.
- Ubuntu's installer needs 12 GB of memory or more on the host.

## Install

netboot needs the packages curl and sequoia-sq, and two tools that each
have a repository of their own:
[dhcptool](https://github.com/p4rol/dhcptool) and
[unboundtool](https://github.com/p4rol/unboundtool).

1. Run `make test`.
2. Run `doas make install`.
3. Set up the server as [docs/guide.md](docs/guide.md) says, in "Set up
   the server": dhcpd and unbound, a folder with room for netboot's files
   (about 30 GB for one version of each OS), the settings in
   `/etc/netboot`, and httpd, tftpd and slowcgi from the examples.
4. Run `doas netboot init`.

The script goes in `/usr/local/sbin`, the manual in `/usr/local/man`, and
netboot's files in `/usr/local/share/netboot`. The examples go in
`/usr/local/share/examples/netboot`, and the completions for the fish
shell in `/usr/local/share/fish/vendor_completions.d`.

netboot is tested on OpenBSD 8.0.

## Development

`make test` runs the tests. `make lint-man` checks the manual. Every bug
fix comes with a test that fails without it.

[docs/development.md](docs/development.md) tells you how to change
netboot and test it, rehearse the installs, and build iPXE.
[CHANGELOG.md](CHANGELOG.md) lists the changes in each release.

## Bugs

Report bugs in [GitHub Issues](https://github.com/p4rol/netboot/issues).
Report a vulnerability privately, as [SECURITY.md](SECURITY.md) describes.

## Licence

netboot is free software under the ISC licence, the licence OpenBSD
prefers for new code: see [LICENSE](LICENSE). Each script has the same
notice, and `make test` checks that it does.

iPXE's boot files in `share/ipxe/bin` are iPXE's, under the GNU General
Public License, version 2 or later:
see [share/ipxe/bin/README.md](share/ipxe/bin/README.md).
