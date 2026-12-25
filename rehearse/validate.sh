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
# validate.sh - check netboot's answer files with the installers' own
# validators, in a throwaway container on the Proxmox VE node
#
# Usage (on the Proxmox VE node, as root, in a copy of the source):
#   sh rehearse/validate.sh [-k] TREE.tar
#
# TREE.tar is a tar file with a tree's www folder at its top (www/), with
# hosts armed, and its cgi folder (cgi/: Proxmox VE's answer files).
# test_netboot.sh makes one, with each type of host (docs/development.md,
# "Check the answer files"). The validators:
#   kickstart    ksvalidator -v RHEL9 (pykickstart)
#   autoinstall  Subiquity's autoinstall-schema.json (jsonschema), which
#                the container downloads at NB_SUBIQUITY_COMMIT and checks
#                against NB_AUTOINSTALL_SCHEMA_SHA256 (it is GPL-3.0, so
#                netboot does not carry a copy)
#   cloud-config cloud-init schema
#   Proxmox VE   proxmox-auto-install-assistant validate-answer
# Their versions are in versions.conf. The container is made for the check
# and destroyed after it; -k keeps it, to look at a failure. The exit
# status is 0 when each answer file passes.
# Needs: pct and pveam (Proxmox), and the internet for apt, pip and the
# schema.
set -eu

keep=0
if [ "${1:-}" = -k ]; then
	keep=1
	shift
fi
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../share/versions.conf"
. "$here/container.sh"
ct=${NB_VALIDATE_CT:-9191}

say() { echo "validate.sh: $*"; }
die() { say "$*"; exit 1; }

[ $# = 1 ] || die "usage: sh rehearse/validate.sh [-k] TREE.tar"
tree=$1
[ -f "$tree" ] || die "no file $tree"
tar -tf "$tree" | grep -q '^\(\./\)\{0,1\}www/' ||
    die "$tree has no www/ folder at its top"

ct_make nb-validate
say "installing the validators"
pct exec "$ct" -- sh -c 'apt-get -q update >/dev/null &&
    DEBIAN_FRONTEND=noninteractive apt-get -yq install python3-venv cloud-init curl >/dev/null'
# Proxmox's package, by its SHA256; apt takes its libraries from Ubuntu
pct exec "$ct" -- sh -c "curl -fsS -o /root/aia.deb '$NB_PROXMOX_AIA_URL' &&
    echo '$NB_PROXMOX_AIA_SHA256  /root/aia.deb' | sha256sum -c --quiet &&
    DEBIAN_FRONTEND=noninteractive apt-get -yq install /root/aia.deb >/dev/null" ||
    die "cannot install proxmox-auto-install-assistant ($NB_PROXMOX_AIA_URL)"
pct exec "$ct" -- python3 -m venv /opt/nbtools
pct exec "$ct" -- /opt/nbtools/bin/pip install -q \
    "pykickstart==$NB_PYKICKSTART_VERSION" \
    "jsonschema==$NB_JSONSCHEMA_VERSION" "PyYAML==$NB_PYYAML_VERSION"
pct exec "$ct" -- sh -c 'cloud-init --version 2>&1;
    /opt/nbtools/bin/pip list 2>/dev/null | grep -iE "^(pykickstart|jsonschema|pyyaml) ";
    dpkg-query -W proxmox-auto-install-assistant'

pct exec "$ct" -- mkdir -p /root/check
schema_url=https://raw.githubusercontent.com/canonical/subiquity/$NB_SUBIQUITY_COMMIT/autoinstall-schema.json
pct exec "$ct" -- sh -c "curl -fsS -o /root/check/autoinstall-schema.json '$schema_url' &&
    echo '$NB_AUTOINSTALL_SCHEMA_SHA256  /root/check/autoinstall-schema.json' | sha256sum -c --quiet" ||
    die "autoinstall-schema.json: not the one in versions.conf, or cannot get it ($schema_url)"
pct push "$ct" "$tree" /root/check/tree.tar
pct push "$ct" "$here/validate-answers.sh" /root/check/validate-answers.sh
pct exec "$ct" -- tar -C /root/check -xf /root/check/tree.tar
say "checking the answer files"
st=0
pct exec "$ct" -- env NB_TOOLS=/opt/nbtools sh /root/check/validate-answers.sh \
    /root/check/www /root/check/autoinstall-schema.json || st=$?
if [ $st = 0 ]; then
	say "each answer file passed"
else
	say "an answer file failed (exit $st)"
fi
exit $st
