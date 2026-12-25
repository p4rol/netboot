# Security

## Reporting a vulnerability

Please report a vulnerability privately: on GitHub, open the repository's
Security tab and choose "Report a vulnerability". Do not open a public
issue for it. Say which version you used (`netboot -V`), what you did, and
what happened.

## Supported versions

Only the latest release gets security fixes.

## What netboot can do

netboot is a script for OpenBSD's `ksh`, and it is not setuid. The
commands that change the server need root: run them with doas(1). The
others run as an ordinary user.

- An install erases the whole disk of its host, with no question. A host
  installs only while it waits to install: after `netboot install`, for
  24 hours at most (NB_INSTALL_HOURS), and only once.
- A host netboots only when dhcpd.conf gives it a boot file. netboot
  changes dhcpd.conf only through dhcptool, which keeps a backup before
  each change.
- `add`, `install`, `remove`, `reset` and the other changes show what
  they do, and ask first. `-n` shows it with no change.
- Host records are in ROOT/hosts, which only root can read.

## What the hosts on the LAN can get

tftpd and httpd serve the hosts with no authentication, as a netboot
needs. Each machine on the LAN can fetch what they serve.

- While a host waits to install, its answer file is there to fetch. It
  has the user's SSH public key, and the password hash (bcrypt) if you
  gave a password. A host with a key and no password avoids that.
- slowcgi runs one script, for Proxmox VE's installer, as www in a
  chroot that holds only that script, the programs it uses and the answer
  files of the Proxmox VE hosts that wait to install.
- The boot files are not signed: Secure Boot must be off on the hosts.

## What netboot downloads

netboot downloads each OS from its vendor, and checks it before it
serves it:

- Each download must have the SHA256 in its version's file.
- `netboot verify` checks that each SHA256 is the vendor's, with the
  vendor's signature: sq(1) and the keys in share/keys/vendor, or
  signify(1) for OpenBSD.
- iPXE's boot files come with netboot, with their SHA256 in
  share/versions.conf. ipxe-build/build.sh builds them again, the same to
  the byte.
