FROM ubuntu:22.04@sha256:076e7bf82319619f28dd0aa9c02ab34b055ad37100395b4f49a2ffba04fb5e11

ARG DEBIAN_FRONTEND=noninteractive
RUN dpkg --add-architecture i386 \
 && apt-get update \
 && apt-get install -y --no-install-recommends \
      autoconf automake bash bc bison build-essential ca-certificates chrpath \
      cpio curl debianutils diffstat dos2unix file flex gawk gcc-multilib \
      git gnupg gzip iproute2 iputils-ping libegl1-mesa libncurses5-dev \
      libselinux1 libssl-dev libtinfo5 libtool locales make net-tools \
      openssh-client patch pax perl python-is-python3 python3 python3-git \
      python3-jinja2 python3-pexpect python3-pip rsync screen socat sudo \
      tar texinfo time unzip wget xterm xz-utils zlib1g-dev zlib1g:i386 \
      libstdc++6:i386 libsdl1.2-dev zstd \
 && locale-gen en_US.UTF-8 \
 && ln -sf /bin/bash /bin/sh \
 && rm -rf /var/lib/apt/lists/*

ARG EDA_UID=1000
ARG EDA_GID=1000
RUN groupadd --gid "$EDA_GID" eda \
 && useradd --uid "$EDA_UID" --gid "$EDA_GID" --create-home --shell /bin/bash eda \
 && printf 'eda ALL=(ALL) NOPASSWD:ALL\n' > /etc/sudoers.d/eda \
 && chmod 0440 /etc/sudoers.d/eda \
 && mkdir -p /workspace /cache /opt/amd \
 && chown eda:eda /workspace /cache

COPY load-env.sh verify-env.sh install-petalinux.sh /usr/local/bin/
RUN chmod 0755 /usr/local/bin/load-env.sh /usr/local/bin/verify-env.sh /usr/local/bin/install-petalinux.sh
ENV LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 HOME=/home/eda AMD_EDA_ROOT=/opt/amd
USER eda
WORKDIR /workspace
CMD ["bash", "-l"]
