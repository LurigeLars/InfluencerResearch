FROM node:26.14.0-trixie-slim

ARG CAMOUFOX_VERSION=159.0
ARG CAMOUFOX_RELEASE=beta.43
ARG CAMOUFOX_ARCH=x86_64
ARG CAMOUFOX_SHA256=9315ff337b730b697a17298b37575945036a2607b888759e900bc31f7f910cb2

ENV NODE_ENV=production \
    CAMOFOX_SKIP_DOWNLOAD=1 \
    CAMOUFOX_EXECUTABLE=/opt/camoufox/camoufox-bin

RUN apt-get update \
    && apt-get -y upgrade \
    && apt-get install -y --no-install-recommends \
        build-essential \
        ca-certificates \
        curl \
        fonts-liberation \
        fonts-noto-color-emoji \
        fontconfig \
        git \
        libasound2 \
        libdbus-glib-1-2 \
        libegl1 \
        libgbm1 \
        libgl1-mesa-dri \
        libgtk-3-0 \
        libx11-xcb1 \
        libxcomposite1 \
        libxcursor1 \
        libxdamage1 \
        libxfixes3 \
        libxi6 \
        libxrandr2 \
        libxrender1 \
        libxss1 \
        libxt6 \
        libxtst6 \
        python3 \
        unzip \
        xvfb \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY runtime/camofox/fork.json runtime/camofox/install-fork.sh /tmp/camofox-fork/

# Install the pinned Camofox fork commit with the fork's own package-lock.json at
# the path the Compose services start (node_modules/@askjo/camofox-browser).
# Lifecycle scripts are disabled; only better-sqlite3 is built from source.
RUN sh /tmp/camofox-fork/install-fork.sh /tmp/camofox-fork/fork.json /app/node_modules/@askjo/camofox-browser \
    && node -e "const path=require('node:path');const {createRequire}=require('node:module');const fromCamofox=createRequire(path.join(process.cwd(),'node_modules/@askjo/camofox-browser/package.json'));fromCamofox('impit');fromCamofox('express-rate-limit');" \
    && rm -rf /tmp/camofox-fork /root/.npm

# The npm package's postinstall fetch is intentionally not used because it is
# dynamic. Bake the exact reviewed Camoufox Linux bundle and verify its release digest.
RUN mkdir -p /opt/camoufox \
    && curl -fL -o /tmp/camoufox.zip "https://github.com/daijro/camoufox/releases/download/v${CAMOUFOX_VERSION}-${CAMOUFOX_RELEASE}/camoufox-${CAMOUFOX_VERSION}-${CAMOUFOX_RELEASE}-lin.${CAMOUFOX_ARCH}.zip" \
    && echo "${CAMOUFOX_SHA256}  /tmp/camoufox.zip" | sha256sum -c - \
    && (unzip -q /tmp/camoufox.zip -d /opt/camoufox || true) \
    && rm -f /tmp/camoufox.zip \
    && printf '{"version":"%s","release":"%s"}\n' "${CAMOUFOX_VERSION}" "${CAMOUFOX_RELEASE}" > /opt/camoufox/version.json \
    && test -x /opt/camoufox/camoufox-bin \
    && test -f /opt/camoufox/properties.json \
    && test -f /opt/camoufox/version.json \
    && test -d /opt/camoufox/fontconfig \
    && chmod -R a+rX /opt/camoufox

# Camoufox beta.43 already ships the upstream Juggler fix Playwright 1.64 needs
# (camofox-browser #142), so the SHA256-verified official browser is used unmodified.

COPY runtime/camofox/camofox.config.json /app/node_modules/@askjo/camofox-browser/camofox.config.json

# Build-only tools and the npm/corepack CLIs are not needed by the running server.
# Removing them keeps vulnerable package-manager transitive dependencies (for
# example tar/pacote) out of the final runtime image.
# DSA-6682-1: refresh OpenSSL in the final runtime layer, including cached builds.
# Require the Debian stable-security fix without pinning out future updates.
RUN apt-get update \
    && apt-get install -y --no-install-recommends --only-upgrade openssl libssl3t64 \
    && dpkg --compare-versions "$(dpkg-query -W -f='${Version}' openssl)" ge '3.5.10-1~deb13u1' \
    && dpkg --compare-versions "$(dpkg-query -W -f='${Version}' libssl3t64)" ge '3.5.10-1~deb13u1' \
    && apt-get purge -y --auto-remove build-essential curl git unzip \
    && rm -rf /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/corepack \
        /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack \
    && rm -rf /var/lib/apt/lists/* /root/.npm

USER node
EXPOSE 9377
CMD ["node", "--max-old-space-size=192", "/app/node_modules/@askjo/camofox-browser/server.js"]
