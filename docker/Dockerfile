# syntax=docker/dockerfile:1

# Shirudo PoC image: operator toolchain + QEMU/swtpm test-VM host.
# The Shirudo target is the bpf-next guest VM this container boots,
# not the container itself. The container is disposable.
# Ubuntu 26.04.1 LTS (manifest digest pinned for reproducibility).
FROM ubuntu:26.04@sha256:d66b366dac61b575bee2aef07e9c26e8070096fbe84a3d4d3eb0da069b5d76db

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl gnupg git make pkg-config python3 dpkg-dev jq perl \
    build-essential libelf-dev zlib1g-dev libzstd-dev libc6-dev \
    libcurl4-openssl-dev libtss2-dev libluajit-5.1-dev flex bison \
    autoconf autoconf-archive automake libtool libltdl-dev libtpms-dev systemd \
    qemu-system-x86 qemu-utils swtpm swtpm-tools tpm2-tools \
    libtss2-tcti-swtpm0t64 cloud-image-utils libguestfs-tools \
    dracut-core cryptsetup-bin e2fsprogs openssh-client iproute2 \
    isc-dhcp-client kmod file \
    && rm -rf /var/lib/apt/lists/*

# supermin looks for /lib/modules on the host; a real empty directory is enough,
# because SUPERMIN_MODULES points at the cached Ubuntu kernel modules.
RUN mkdir -p /lib/modules

# clang and LLVM 23 from the project's own installer.
COPY src/shirudo/.github/scripts/install-clang.sh /tmp/install-clang.sh
RUN sh /tmp/install-clang.sh && clang -dumpversion

# OpenSSL 3.5 in an isolated prefix; the host's 3.0 is not used.
ARG OPENSSL_VERSION=3.5.9
RUN set -eu; \
    cd /tmp; \
    curl -fsSL -o openssl.tar.gz \
      "https://github.com/openssl/openssl/releases/download/openssl-${OPENSSL_VERSION}/openssl-${OPENSSL_VERSION}.tar.gz"; \
    tar -xf openssl.tar.gz; \
    cd "openssl-${OPENSSL_VERSION}"; \
    ./Configure --prefix=/opt/openssl-3.5 --openssldir=/etc/ssl \
      --libdir=lib no-docs no-tests; \
    make -j"$(nproc)"; \
    make install_sw; \
    cd /tmp; \
    rm -rf openssl.tar.gz "openssl-${OPENSSL_VERSION}"; \
    LD_LIBRARY_PATH=/opt/openssl-3.5/lib /opt/openssl-3.5/bin/openssl version

ENV PATH=/opt/openssl-3.5/bin:$PATH
ENV PKG_CONFIG_PATH=/opt/openssl-3.5/lib/pkgconfig
ENV LD_LIBRARY_PATH=/opt/openssl-3.5/lib

# The checkout is copied in, so the container owns its build tree.
# Only the results directory is bind-mounted back to the host.
COPY src/shirudo /workspace/shirudo
WORKDIR /workspace/shirudo

CMD ["bash"]
