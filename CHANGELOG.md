# Changes

## 4.1.1 (2026-12-26)

- The comments and tests no longer name the phases, decisions and tests
  of netboot's development plan, which is not in this repository. The
  release numbers stay.
- The sample httpd log lines use the time zone +0000.
- Some templates have new comments, so their files change too: after
  `doas make install`, run `doas netboot refresh`.
- init's last step, which says whether dhcpd.conf has hosts, reads the
  dhcpd.conf of `-c`, as each other use of dhcptool does. It read
  /etc/dhcpd.conf.
- The README shows three screenshots: the home screen, `add` and
  `watch`. `docs/images/screenshots.sh` makes them on a made-up server.

## 4.1.0 (2026-12-25)

A test of the guide on a new OpenBSD server found these.

- init checks the room before it downloads, with `-n` too. On a new
  server the folder of NB_ROOT was not there yet, so there was no check:
  init filled /var, then said that it could not download. Now it measures
  the nearest folder above NB_ROOT, and stops before it changes anything.
- A download that cannot be written, such as on a full file system, says
  so. Before 4.1.0 it said "cannot download".
- init makes NB_ROOT/logs, httpd's logdir. Before 4.1.0 nothing made it,
  and httpd stopped just after it started.
- init starts slowcgi too, when it is enabled.
- init shows a service as started only when it runs. When its check of
  the server fails, init says so and exits 1. Before 4.1.0 it said
  "Netboot is set up" and exited 0.
- init shows the step `dhcptool export hosts | doas unboundtool import`
  only when dhcpd.conf has hosts. With none, unboundtool stops.
- probe does not use a proxy (http_proxy). A host that netboot installed
  has the package proxy in doas.conf, and probe of the server's own
  address went through it.
- A key file that the user cannot read says so, and how to mend it.
  Before 4.1.0 it said that the file did not hold an SSH public key.
- The home screen says "make room: doas netboot clean" only when clean has
  something to remove.
- The home screen of a user who cannot open the folder of NB_ROOT, or one
  above it, says so. Before 4.1.0 it said that netboot served nothing yet,
  and that init was next.
- The guide's "Set up the server" has every step: dhcpd and unbound, the
  packages, dhcptool and unboundtool from their repositories, a folder
  with room for NB_ROOT, settings files that can be changed, the key's
  mode, and commands that put the four example files in place with your
  address and folder.

## 4.0.0 (2026-12-25)

netboot has a repository of its own, and is free software under the ISC
licence. Before 4.0.0 it was part of a server's private setup, and this
list starts here.

- Your settings are in `/etc/netboot`: `netboot.conf`, `inventory` and
  `keys/`. `/usr/local/share/netboot/netboot.conf` has the defaults, and
  `/etc/netboot/netboot.conf` sets the values of your site. netboot stops
  and names a value that the site file must set but does not.
- netboot keeps its files in the folder that NB_ROOT names, by default
  `/var/netboot`. `-r` still gives another one.
- `make install` installs netboot, its manual, its files, the examples
  and the completions for the fish shell. A file of the share folder that
  the release no longer has is removed; a backup (`*.bak`) stays.
- `/usr/local/share/examples/netboot` has the settings of the server:
  `netboot.conf`, `inventory`, `httpd.conf`, `rc.conf.local`, `crontab`
  and `newsyslog.conf`.
- add gives each host the boot server that netboot.conf names
  (NB_SERVER_PRODUCTION). Before 4.0.0, dhcptool took this machine's
  address on the host's subnet.
- With no package proxy in netboot.conf (NB_PROXY_URL), add does not ask
  about one, and `-x yes` stops.
- fetch replaces iPXE's boot files in `dl` when their SHA256 is not the
  one in versions.conf, and the share folder has the pinned files. Before
  4.0.0 it kept the old files and stopped. The folders that netboot made
  before keep the files that they have.
- `migrate`, `promote` and the link `/usr/local/sbin/netboot.sh` are no
  longer there. They moved a server from netboot 2.14.0 and before.
- The Ubuntu schema for `rehearse/validate.sh` is no longer in the
  repository: validate.sh downloads it at the commit in versions.conf,
  and checks its SHA256.
- `LICENSE` has the licence, and each script, the manual and the Makefile
  start with its notice. `tests/test_licence.sh` checks that they do.
  `share/ipxe/bin` has iPXE's own licence files.
- `SECURITY.md` says how to report a vulnerability. The manual names the
  author.
