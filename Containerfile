# Bazzite (deck, NVIDIA) with two patches:
# 1. NetworkManager rebuilt with nm-keep-wowlan-on-wake.patch
# 2. kmod-xone rebuilt with xone-async-resume.patch
# CI passes the base digest, its Fedora release, and its kernel flavor/version.
ARG BASE_IMAGE=ghcr.io/ublue-os/bazzite-deck-nvidia:stable
ARG FEDORA=45
ARG KERNEL_FLAVOR=ogc
ARG KERNEL_VERSION=7.3.5-ogc3.1.fc45.x86_64

FROM scratch AS ctx
COPY build_files /
COPY system_files /system_files

FROM ghcr.io/ublue-os/akmods:${KERNEL_FLAVOR}-${FEDORA}-${KERNEL_VERSION} AS akmods

# Which NetworkManager, kernel, and pkg-config-pinned libs the base ships.
FROM ${BASE_IMAGE} AS info
RUN mkdir /info \
    && rpm -q --qf '%{NAME}-%{VERSION}-%{RELEASE}' NetworkManager > /info/nm-nvr \
    && rpm -q --qf '%{VENDOR}' NetworkManager > /info/nm-vendor \
    && rpm -q --qf '%{NAME}-%{VERSION}-%{RELEASE}\n' glib2.x86_64 | head -n1 > /info/glib2-nvr \
    && (rpm -q --qf '%{NAME}-%{VERSION}-%{RELEASE}\n' ppp.x86_64 | head -n1 > /info/ppp-nvr || true) \
    && rpm -q --qf '%{VERSION}-%{RELEASE}.%{ARCH}' kernel-core > /info/kernel-version

FROM registry.fedoraproject.org/fedora:${FEDORA} AS nm
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=bind,from=info,source=/info,target=/info \
    /ctx/build-nm.sh

FROM registry.fedoraproject.org/fedora:${FEDORA} AS xone
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=bind,from=info,source=/info,target=/info \
    --mount=type=bind,from=akmods,source=/kernel-rpms,target=/kernel-rpms \
    /ctx/build-xone.sh

FROM ${BASE_IMAGE}
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=bind,from=nm,source=/out,target=/nm \
    --mount=type=bind,from=xone,source=/out,target=/xone \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/install.sh
RUN bootc container lint
