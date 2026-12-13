#!/bin/bash
# Rebuilds kmod-xone for the base image's exact kernel with the async-resume patch.
# Runs in the fedora:<release> stage with /kernel-rpms mounted from ublue-os/akmods.
set -euxo pipefail
KVER=$(cat /info/kernel-version)

dnf -y -q install dnf5-plugins rpm-build rpmdevtools kmodtool kmod gcc make xz cpio \
    elfutils-libelf-devel openssl-devel binutils
rpm -ivh --nodeps --nosignature "/kernel-rpms/kernel-devel-${KVER}.rpm"

dnf -y -q copr enable ublue-os/akmods
mkdir -p /src /out && cd /src
dnf -y -q download --destdir=/src akmod-xone
rpm2cpio /src/akmod-xone-*.rpm | cpio -idm --quiet

rpmdev-setuptree
rpm -i --nosignature /src/usr/src/akmods/xone-kmod-*.src.rpm
cp /ctx/xone-async-resume.patch ~/rpmbuild/SOURCES/
cd ~/rpmbuild/SPECS
sed -i '/^Source:/a Patch900: xone-async-resume.patch' xone-kmod.spec
sed -i -E 's/^(Release:\s*)(.*)$/\1\2.asyncresume1/' xone-kmod.spec

jobs=$(nproc); [ "$jobs" -gt 12 ] && jobs=12
rpmbuild -bb xone-kmod.spec \
    --define "kernels ${KVER}" \
    --define "buildforkernels newest" \
    --define "_smp_build_ncpus ${jobs}"

# Confirm the built module carries the patch and matches the base kernel vermagic.
mkdir /check && rpm2cpio ~/rpmbuild/RPMS/x86_64/kmod-xone-*.rpm \
    | (cd /check && cpio -idm --quiet)
MOD=$(find /check -name 'xone_dongle.ko*' | head -n1)
[ -n "$MOD" ] || { echo "xone_dongle module missing from built RPM" >&2; exit 1; }
VERMAGIC=$(modinfo -F vermagic "$MOD")
[[ "$VERMAGIC" == "${KVER} "* ]] \
    || { echo "vermagic mismatch: ${VERMAGIC} vs ${KVER}" >&2; exit 1; }
case "$MOD" in
    *.xz) xz -dc "$MOD" > /check/xone_dongle.ko ;;
    *)    cp "$MOD" /check/xone_dongle.ko ;;
esac
grep -aqF "scheduled async radio resume" /check/xone_dongle.ko \
    || { echo "patch not applied" >&2; exit 1; }

cp ~/rpmbuild/RPMS/x86_64/kmod-xone-*.rpm /out/
ls -l /out
