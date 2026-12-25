#!/bin/sh
# netboot: tell the boot server once that OpenWrt runs from the disk with
# netboot's settings (netboot watch and hosts), then remove this file. It
# tries for 5 minutes: the address may come after rc.local.
i=0
while [ $i -lt 60 ]; do
	uclient-fetch -q -T 10 -O /dev/null "http://@SERVER@/done?@NAME@" && break
	i=$((i + 1))
	sleep 5
done
rm -f /etc/netboot-done.sh
