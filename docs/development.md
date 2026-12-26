# Change netboot and test it

This file is for those who change netboot. docs/guide.md tells you how to
use it.

## The source

| What | Where |
|---|---|
| The script | netboot |
| Its manual | netboot.8 |
| Completions for the fish shell | netboot.fish |
| The files that go to /usr/local/share/netboot | share/ |
| Default settings | share/netboot.conf |
| The versions of the tools, and iPXE's commit and SHA256s | share/versions.conf |
| netboot's own list of versions | share/versions.d |
| What netboot knows of each OS, one file each | share/os |
| The templates of the answer files and boot scripts | share/templates |
| iPXE's boot files, and the script built into them | share/ipxe |
| Examples of the server's settings | examples/ |
| The tests | tests/test_netboot.sh, with its settings in tests/data |
| The rehearsal and the validators | rehearse/ |
| The iPXE build | ipxe-build/build.sh |

The netboot script finds its files in share/ beside it, so you can run
it from the source without an install: `ksh ./netboot -h`. Give it a
settings file with NB_CONF, such as `NB_CONF=tests/data/netboot.conf`.

## Test

On OpenBSD, in the source:

```
make test
```

It checks the script's syntax, then runs tests/test_netboot.sh. The tests
need no root and no network. They make their own folders in /tmp and
remove them. Each line starts with "ok" or "FAIL". The last line gives the
count.

`make lint-man` checks the manual with mandoc.

Each change gets a test that fails without the change.

## Screenshots

`docs/images/screenshots.sh` makes the three screenshots in the README.
It runs this directory's netboot in a tmux pane on a made-up server in a
temporary folder: its settings, dhcpd.conf, leases, logs, and stand-ins
for the downloads, rcctl, dhcpd and unboundtool. The machine's own files
and services are never read or changed, and nothing is downloaded. It
needs dhcptool. Run it on OpenBSD, from the top directory. Run it again
when the output of the home screen, `add` or `watch` changes.

## A version by hand

os add finds a version at the vendor. To add one to netboot's own list:

1. Copy the file of another version of the same OS, such as
   share/versions.d/ubuntu-26.04.1.conf, to the new version's name.
   Change the version, the file name, the URL and the SHA256 in it. Take
   the SHA256 from the vendor's checksum file.
2. Install it: `doas make install`.
3. Serve it: `doas netboot os add ubuntu 24.04.5`. os add downloads the
   files, and checks each one against the SHA256.
4. Check the signatures: `netboot verify ubuntu`. Each line must say
   "verified". If one does not: `doas netboot undo`.

To put the versions that a server serves into the list:
`netboot versions -p DIR` writes the server's files into DIR. Copy them
into share/versions.d, and remove the files that it names "not served".

## A new vendor key

If a vendor changes its key, get the new key from the vendor's website.
Compare its fingerprint with the one that the vendor gives. Then replace
the key file in share/keys/vendor, and change the fingerprint in
share/versions.conf.

## The Proxmox VE node

The iPXE build, the validators and the rehearsal run on a Proxmox VE
node, as root, in a copy of netboot's source. The build and the
validators make an Ubuntu container for each run, and remove it at the
end (`-k` keeps it, to look at a failure). They need the internet.

## iPXE

iPXE's two boot files come with netboot, in share/ipxe/bin, and fetch
copies them into place. A new server needs no build machine.

To build them again, for a new iPXE or a change to share/ipxe/embed.ipxe:

1. Set NB_IPXE_COMMIT and NB_IPXE_SOURCE_DATE_EPOCH in share/versions.conf.
2. On the Proxmox VE node: `sh ipxe-build/build.sh`.
3. Put the two files in share/ipxe/bin, in a folder named after the
   commit, and their SHA256 in share/versions.conf.

With the values in versions.conf, build.sh makes the same files to the
byte.

## Check the answer files

The installers have their own validators for answer files: ksvalidator
for Oracle Linux, Subiquity's autoinstall schema for Ubuntu,
`cloud-init schema`, and `proxmox-auto-install-assistant validate-answer`
for Proxmox VE. They do not run on OpenBSD. Use them after a change to
share/templates, or to the Ubuntu, Oracle Linux or Proxmox VE version.

1. On OpenBSD, in the source, make a folder with each type of host
   waiting to install:

   ```
   mkdir /tmp/nbval
   NB_TEST_KEEP=/tmp/nbval/www ksh tests/test_netboot.sh "$(pwd)"
   tar -C /tmp/nbval -cf /tmp/nbval/tree.tar www cgi
   ```

2. Copy /tmp/nbval/tree.tar and a copy of the source to the Proxmox VE
   node.
3. On the Proxmox VE node: `sh rehearse/validate.sh /root/tree.tar`.
4. Each line must start with "ok". The last line must be "each answer
   file passed".
5. On OpenBSD, remove the folder: `rm -r /tmp/nbval`.

The validators' versions are in share/versions.conf. validate.sh
downloads Subiquity's schema at the commit that versions.conf names
(NB_SUBIQUITY_COMMIT), and checks its SHA256.

## Rehearse

A rehearsal installs each OS on a VM that is not on the LAN, from the
rehearsal folder. Do this before a change goes to the LAN. The cases are
the hosts of rehearse/inventory.

1. On the netboot server, remove the old rehearsal folder:
   `doas rm -r /var/netboot/stage`.
2. Make it: `doas netboot build -e rehearsal /var/netboot/stage`. It
   has the versions that netboot serves. Other versions, whose downloads
   are on the server: `-s DIR`, a folder of their files (OS-VERSION.conf).
3. Serve it in its own tmux window: `doas netboot serve-stage`.
4. On the Proxmox VE node, start a case:
   `NB_REHEARSE_SERVER=192.168.10.1 sh rehearse/rehearse.sh start nb-ubuntu-bios`,
   with the netboot server's address.
5. Watch the VM's console in Proxmox. Stop serve-stage with Ctrl-C.

serve-stage uses ports 6969 and 8080. dhcpd does not change, so no host
on the LAN boots from the rehearsal folder. The VMs use QEMU's own
network, with no device on the LAN.
