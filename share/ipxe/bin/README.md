# iPXE's boot files

Each folder here holds the two iPXE boot files that netboot serves:
undionly.kpxe (BIOS) and snponly.efi (UEFI). The folder's name is the
commit of iPXE that they come from.

They are iPXE, not netboot: netboot's licence does not cover them. iPXE
is free software under the GNU General Public License, version 2 or
later. Some of its files have the Unmodified Binary Distribution Licence.
COPYING, COPYING.GPLv2 and COPYING.UBDL here are iPXE's own licence
files, from the same commit.

The source of these files:

- iPXE at the commit that names the folder,
  https://github.com/ipxe/ipxe/tree/COMMIT
- with share/ipxe/embed.ipxe built in, and share/ipxe/console.h as the
  one change to iPXE's settings
- built with ipxe-build/build.sh, which gives the same files to the byte
  (docs/development.md, "iPXE")

Each release of netboot also has a tar file of iPXE's source at that
commit.
