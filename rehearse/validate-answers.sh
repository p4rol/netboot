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
# validate-answers.sh - check the Linux answer files of a netboot tree with
# the installers' own validators. rehearse/validate.sh runs it in a
# throwaway container on the Proxmox VE node, which has them; netboot check cannot run them on this server.
#
# Usage: sh validate-answers.sh WWW_DIR SCHEMA
#   WWW_DIR  a copy of a tree's www folder, with hosts armed; Proxmox VE's
#            answer files are in the cgi folder beside it
#   SCHEMA   Subiquity's autoinstall-schema.json
# Needs: NB_TOOLS (default /opt/nbtools), a python3 venv with pykickstart,
# jsonschema and pyyaml; cloud-init; and proxmox-auto-install-assistant.
set -u
www=$1
schema=$2
tools=${NB_TOOLS:-/opt/nbtools}
py=$tools/bin/python3
fails=0
n=0

# The kickstart includes /tmp/netboot-disk.ks, which its %pre writes in the
# installer (from erase.sh's disk): here, a sample of it
inc=/tmp/netboot-disk.ks made=0
if [ ! -e $inc ]; then
	printf 'ignoredisk --only-use=vda\nclearpart --all --initlabel --drives=vda\nbootloader --boot-drive=vda\n' > $inc
	made=1
fi
for ks in $(find "$www" -name '*.ks'); do
	n=$((n + 1))
	if out=$("$tools/bin/ksvalidator" -v RHEL9 "$ks" 2>&1); then
		echo "ok    kickstart ${ks#$www/}"
	else
		echo "FAIL  kickstart ${ks#$www/}:"; echo "$out" | sed 's/^/      /'
		fails=$((fails + 1))
	fi
done
[ $made = 0 ] || rm -f $inc

for ud in $(find "$www" -name user-data); do
	n=$((n + 1))
	if out=$("$py" - "$ud" "$schema" 2>&1 <<'EOF'
import json, sys, yaml, jsonschema
try:
    doc = yaml.safe_load(open(sys.argv[1]))
except yaml.YAMLError as e:
    print("not valid YAML:", str(e).replace("\n", " "))
    sys.exit(1)
schema = json.load(open(sys.argv[2]))
ai = doc["autoinstall"]
v = jsonschema.Draft7Validator(schema)
errors = sorted(v.iter_errors(ai), key=lambda e: list(e.path))
for e in errors:
    print("/".join(map(str, e.path)) or "(top)", ":", e.message)
sys.exit(1 if errors else 0)
EOF
	); then
		echo "ok    autoinstall ${ud#$www/}"
	else
		echo "FAIL  autoinstall ${ud#$www/}:"; echo "$out" | sed 's/^/      /'
		fails=$((fails + 1))
	fi
	# The user-data inside autoinstall is cloud-config for the new system.
	# If it cannot be taken out (the file is not valid YAML), that check
	# fails too: cloud-init passed the empty file that was left (the Proxmox VE node,
	# 2026-12-01)
	if ! out=$("$py" -c 'import sys, yaml
try:
    d = yaml.safe_load(open(sys.argv[1]))["autoinstall"]["user-data"]
except Exception as e:
    sys.exit(type(e).__name__ + ": " + str(e).replace("\n", " "))
print("#cloud-config"); print(yaml.safe_dump(d))' \
	    "$ud" 2>&1 > /tmp/validate-cc.$$); then
		echo "FAIL  cloud-config ${ud#$www/}:"
		echo "      cannot take autoinstall/user-data out: $out"
		fails=$((fails + 1))
	elif out=$(cloud-init schema -c /tmp/validate-cc.$$ 2>&1); then
		echo "ok    cloud-config ${ud#$www/}"
	else
		echo "FAIL  cloud-config ${ud#$www/}:"; echo "$out" | sed 's/^/      /'
		fails=$((fails + 1))
	fi
	rm -f /tmp/validate-cc.$$
done

# Proxmox VE (3.6.0): the answer files that its installer gets by POST
cgi=$(dirname "$www")/cgi
for t in $(find "$cgi" -name '*.toml' 2>/dev/null); do
	n=$((n + 1))
	if out=$(proxmox-auto-install-assistant validate-answer "$t" 2>&1); then
		echo "ok    proxmox ${t#$cgi/}"
	else
		echo "FAIL  proxmox ${t#$cgi/}:"; echo "$out" | sed 's/^/      /'
		fails=$((fails + 1))
	fi
done

[ $n -gt 0 ] || { echo "FAIL  no answer files in $www"; exit 1; }
echo "validate-answers: $n files, $fails checks failed"
[ $fails = 0 ]
