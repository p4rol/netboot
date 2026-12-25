# Changes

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
