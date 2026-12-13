#!/bin/bash
# Rebuilds the base image's exact Fedora NetworkManager with the wake patch.
# Runs in the fedora:<release> stage; RPMs land in /out.
set -euxo pipefail
NVR=$(cat /info/nm-nvr)
VENDOR=$(cat /info/nm-vendor)
[ "$VENDOR" = "Fedora Project" ] || { echo "base NetworkManager comes from '$VENDOR', not Fedora: fetch that SRPM instead" >&2; exit 1; }

dnf -y -q install rpm-build rpmdevtools dnf-plugins-core koji cpio
mkdir -p /src /out && cd /src
# Koji keeps every build; the updates repo only keeps the newest one.
koji download-build --arch=src "$NVR" || dnf -y -q download --source "$NVR"
rpmdev-setuptree
rpm -i "$NVR.src.rpm"
cp /ctx/nm-keep-wowlan-on-wake.patch ~/rpmbuild/SOURCES/
cd ~/rpmbuild/SPECS
sed -i '/^Source1:/a Patch900: nm-keep-wowlan-on-wake.patch' NetworkManager.spec
sed -i -E 's/^(Release:\s*)(.*)$/\1\2.wowlan1/' NetworkManager.spec
dnf -y -q builddep NetworkManager.spec

# Match buildroot glib2 and ppp to the base image so NetworkManager.spec's
# pkg-config-derived Requires: lines never outpace the base image.
pin_from_koji() {
    local pkg=$1 nvr=$2 cur f name
    [ -n "$nvr" ] || return 0
    cur=$(rpm -q --qf '%{NAME}-%{VERSION}-%{RELEASE}\n' "${pkg}.x86_64" 2>/dev/null | head -n1 || true)
    [ "$cur" = "$nvr" ] && return 0
    mkdir -p "/tmp/pin-$pkg"
    (cd "/tmp/pin-$pkg" && koji download-build --arch=x86_64 "$nvr")
    local rpms=()
    for f in "/tmp/pin-$pkg"/*.rpm; do
        name=$(rpm -qp --qf '%{NAME}' "$f")
        if rpm -q "$name" >/dev/null 2>&1; then
            rpms+=("$f")
        fi
    done
    [ "${#rpms[@]}" -gt 0 ] && rpm -Uvh --oldpackage --nosignature --nodeps "${rpms[@]}"
}
pin_from_koji glib2 "$(cat /info/glib2-nvr)"
pin_from_koji ppp "$(cat /info/ppp-nvr 2>/dev/null || true)"

jobs=$(nproc); [ "$jobs" -gt 12 ] && jobs=12
rpmbuild -bb NetworkManager.spec --nocheck --define "_smp_build_ncpus $jobs"
# The daemon must carry the patch's log message, or the patch didn't apply.
mkdir /check && rpm2cpio ~/rpmbuild/RPMS/x86_64/NetworkManager-1.*.x86_64.rpm \
    | (cd /check && cpio -idm --quiet)
grep -rq "kept its connection over suspend" /check/usr/*bin/NetworkManager \
    || { echo "patch not applied" >&2; exit 1; }
cp ~/rpmbuild/RPMS/*/*.rpm /out/
ls -l /out
