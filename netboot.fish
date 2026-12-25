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
# fish completions for netboot(8). make install puts this file in
# /usr/local/share/fish/vendor_completions.d, where fish finds it.

function __netboot_hosts
    # The hosts that netboot, from dhcpd.conf: no root needed
    netboot hosts -1 2>/dev/null
end

complete -c netboot -f

# The options before the command
complete -c netboot -n __fish_use_subcommand -s n -d 'check only: say what would change'
complete -c netboot -n __fish_use_subcommand -s v -d 'show the detail of each step'
complete -c netboot -n __fish_use_subcommand -s h -d 'show the help (-h all: every command)'
complete -c netboot -n __fish_use_subcommand -s V -d 'show the version'
complete -c netboot -n __fish_use_subcommand -s f -r -F -d 'the dhcpd.conf'
complete -c netboot -n __fish_use_subcommand -s i -r -F -d 'the inventory'
complete -c netboot -n __fish_use_subcommand -s r -r -a '(__fish_complete_directories)' -d 'the netboot folder'

# The everyday commands
complete -c netboot -n __fish_use_subcommand -a init -d 'set up netboot on a new server'
complete -c netboot -n __fish_use_subcommand -a add -d 'set up a host to install from this server'
complete -c netboot -n __fish_use_subcommand -a install -d "install a host's OS at its next netboot (erases its disk)"
complete -c netboot -n __fish_use_subcommand -a cancel -d 'cancel an install that has not started'
complete -c netboot -n __fish_use_subcommand -a watch -d "follow a host's install to the end"
complete -c netboot -n __fish_use_subcommand -a wake -d 'start a host over the network (wake-on-LAN)'
complete -c netboot -n __fish_use_subcommand -a hosts -d 'list the hosts, or show one'
complete -c netboot -n __fish_use_subcommand -a remove -d 'take a host out of netboot'
complete -c netboot -n __fish_use_subcommand -a os -d 'add or remove an OS, or a version, that netboot serves'
complete -c netboot -n __fish_use_subcommand -a update -d 'look for newer versions; with an OS, get its newest'
complete -c netboot -n __fish_use_subcommand -a undo -d 'take back the last change of the versions that netboot serves'
complete -c netboot -n __fish_use_subcommand -a clean -d 'remove old versions that nothing needs, and unused downloads'

# The maintenance commands
complete -c netboot -n __fish_use_subcommand -a build -d 'make a folder to serve (a rehearsal one) from the downloads'
complete -c netboot -n __fish_use_subcommand -a check -d 'find mistakes in a folder to serve, or (with none) on this server'
complete -c netboot -n __fish_use_subcommand -a fetch -d 'download the OS versions and check them'
complete -c netboot -n __fish_use_subcommand -a import -d 'get a new OS version from an ISO image'
complete -c netboot -n __fish_use_subcommand -a probe -d 'fetch each file of a folder and compare'
complete -c netboot -n __fish_use_subcommand -a reap -d "notice the installs that have started (cron)"
complete -c netboot -n __fish_use_subcommand -a refresh -d "make netboot's own files that netboot serves again"
complete -c netboot -n __fish_use_subcommand -a reset -d 'take netboot back, part by part'
complete -c netboot -n __fish_use_subcommand -a restore -d 'put back the host records that save wrote'
complete -c netboot -n __fish_use_subcommand -a save -d 'write the host records into one file'
complete -c netboot -n __fish_use_subcommand -a serve-stage -d 'serve a folder on the test ports'
complete -c netboot -n __fish_use_subcommand -a verify -d "check the downloads against the vendors' signatures"
complete -c netboot -n __fish_use_subcommand -a versions -d 'show the versions that netboot serves'

# Host names, for the commands that take one (and their old names)
complete -c netboot -n '__fish_seen_subcommand_from install cancel watch wake hosts remove arm disarm forget show' -a '(__netboot_hosts)'

# The OSes
complete -c netboot -n '__fish_seen_subcommand_from os; and not __fish_seen_subcommand_from add remove' -a 'add remove'
complete -c netboot -n '__fish_seen_subcommand_from os; and __fish_seen_subcommand_from add remove' -a 'openbsd ubuntu oel9 alpine freebsd proxmox openwrt'
complete -c netboot -n '__fish_seen_subcommand_from update verify' -a 'openbsd ubuntu oel9 alpine freebsd proxmox openwrt'

# Files and folders
complete -c netboot -n '__fish_seen_subcommand_from save restore import init' -F
complete -c netboot -n '__fish_seen_subcommand_from build check' -a '(__fish_complete_directories)'
complete -c netboot -n '__fish_seen_subcommand_from build' -s s -r -a '(__fish_complete_directories)' -d 'the versions: a folder of OS-VERSION.conf files'
complete -c netboot -n '__fish_seen_subcommand_from build' -s e -x -a 'production rehearsal' -d 'production (the default) or rehearsal'

# The options of the everyday commands
complete -c netboot -n '__fish_seen_subcommand_from add' -s y -d 'take the default answers, and do not ask first'
complete -c netboot -n '__fish_seen_subcommand_from add' -s n -x -d 'its host name'
complete -c netboot -n '__fish_seen_subcommand_from add' -s m -x -d 'its MAC address'
complete -c netboot -n '__fish_seen_subcommand_from add' -s a -x -a 'auto' -d 'its fixed address, or auto'
complete -c netboot -n '__fish_seen_subcommand_from add' -s f -x -a 'bios uefi detect' -d 'its firmware'
complete -c netboot -n '__fish_seen_subcommand_from add' -s o -x -a 'openbsd ubuntu oel9 alpine freebsd proxmox openwrt' -d 'the OS'
complete -c netboot -n '__fish_seen_subcommand_from add' -s v -x -d "the OS's version"
complete -c netboot -n '__fish_seen_subcommand_from add' -s s -x -a 'minimized standard' -d 'Ubuntu: minimized or standard'
complete -c netboot -n '__fish_seen_subcommand_from add' -s d -x -a 'auto' -d 'the disk, or auto'
complete -c netboot -n '__fish_seen_subcommand_from add' -s e -x -a 'quick full' -d 'how the disk is erased'
complete -c netboot -n '__fish_seen_subcommand_from add' -s u -x -d 'the user on the new host'
complete -c netboot -n '__fish_seen_subcommand_from add' -s k -r -F -d "that user's SSH public key"
complete -c netboot -n '__fish_seen_subcommand_from add' -s p -x -a 'none' -d 'a bcrypt password hash, or none'
complete -c netboot -n '__fish_seen_subcommand_from add' -s x -x -a 'yes no' -d "use the server's Squid for packages"
complete -c netboot -n '__fish_seen_subcommand_from add' -s U -x -a 'yes no' -d 'update the packages at the end of the install'
complete -c netboot -n '__fish_seen_subcommand_from add' -s A -x -a 'yes no' -d 'install it now'
complete -c netboot -n '__fish_seen_subcommand_from install arm' -s i -d 'by hand: the installer asks its questions'
complete -c netboot -n '__fish_seen_subcommand_from install arm' -s v -x -d 'first give it this version (its record changes)'
complete -c netboot -n '__fish_seen_subcommand_from install arm' -s w -d 'also start it now (wake-on-LAN)'
complete -c netboot -n '__fish_seen_subcommand_from install arm' -s y -d 'do not ask first'
complete -c netboot -n '__fish_seen_subcommand_from remove forget' -s r -d 'also remove it from dhcpd.conf and unbound'
complete -c netboot -n '__fish_seen_subcommand_from remove forget' -s y -d 'do not ask first'
complete -c netboot -n '__fish_seen_subcommand_from hosts status' -s 1 -d 'only the names'
complete -c netboot -n '__fish_seen_subcommand_from hosts status' -s c -d 'CSV'
complete -c netboot -n '__fish_seen_subcommand_from init' -s s -r -F -d 'first restore what save wrote'
complete -c netboot -n '__fish_seen_subcommand_from init os update import undo clean prune reset' -s y -d 'do not ask first'
complete -c netboot -n '__fish_seen_subcommand_from init os update import undo clean prune reset refresh' -s n -d 'only say what would change'
complete -c netboot -n '__fish_seen_subcommand_from reset' -s a -d 'every part'
complete -c netboot -n '__fish_seen_subcommand_from versions' -s l -d 'the whole table'
complete -c netboot -n '__fish_seen_subcommand_from versions' -s p -d "the server's versions, for the repository"
