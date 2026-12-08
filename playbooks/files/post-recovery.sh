#!/bin/bash
# ReaR post-recovery hook: on hardware other than the source platform, replace
# the cloud netplan config with DHCP and disable cloud-init.

set -u

target="${TARGET_FS_ROOT:-/mnt/local}"
vendor="$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null || true)"
source_vendor="$(cat "$(dirname "$0")/source-vendor" 2>/dev/null || true)"

if [ -n "$source_vendor" ] && [ "$vendor" = "$source_vendor" ]; then
    echo "alienable: restoring onto the source platform ($vendor), leaving the cloud config untouched"
    exit 0
fi

if [ ! -d "$target/etc" ]; then
    echo "alienable: no recreated system found at $target, nothing to adapt" >&2
    exit 0
fi

saved="$target/root/alienable-original-network"
mkdir -p "$saved"
for f in "$target"/etc/netplan/*.yaml; do
    [ -e "$f" ] || continue
    mv "$f" "$saved/"
done

cat > "$target/etc/netplan/01-alienable-dhcp.yaml" <<'EOF'
# Written by alienable after restore onto other hardware.
# The original config is in /root/alienable-original-network/.
network:
  version: 2
  ethernets:
    lan:
      match:
        name: "e*"
      dhcp4: true
      dhcp6: true
EOF
chmod 600 "$target/etc/netplan/01-alienable-dhcp.yaml"

mkdir -p "$target/etc/cloud"
touch "$target/etc/cloud/cloud-init.disabled"

echo "alienable: switched network to DHCP and disabled cloud-init (vendor: ${vendor:-unknown})"
exit 0
