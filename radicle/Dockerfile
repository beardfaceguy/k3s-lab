# Radicle seed node image, built from Radicle's own prebuilt Linux binaries.
# Radicle publishes no container image, so we make one. Works on amd64 (x86 boxes) and arm64 (Pis with a 64-bit OS).
#
# Build and push both architectures in one go (see radicle/README.md):
#   docker buildx build --platform linux/amd64,linux/arm64 -t ghcr.io/beardfaceguy/radicle-seed:1.11.0 --push radicle/
#
# To upgrade: change the two versions, and RADICLE_SHA256_* to the checksums in the release post
# (https://radicle.dev/download links to it). radicle-httpd is checked against the .sha256 file next to it.

ARG DEBIAN=debian:trixie-slim

FROM ${DEBIAN} AS download
ARG TARGETARCH
ARG RADICLE_VERSION=1.11.0
ARG RADICLE_HTTPD_VERSION=0.32.0
# From https://radicle.dev/2026/12/23/radicle-1.11.0 ("Checksums")
ARG RADICLE_SHA256_AMD64=91b92c9d44c801b5c3c414dd73ea5f7c2da5f066aaf21e45dcba4fcac1a22c5a
ARG RADICLE_SHA256_ARM64=f6b57651fd547f7b613cc51a7b32d8cf08ed675a6a2efc6bc75fe489d4dd51ca
ARG FILES=https://files.radicle.dev/releases

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl xz-utils \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /dl
RUN set -eux; \
    case "${TARGETARCH}" in \
      amd64) target=x86_64-unknown-linux-musl;  sum="${RADICLE_SHA256_AMD64}" ;; \
      arm64) target=aarch64-unknown-linux-musl; sum="${RADICLE_SHA256_ARM64}" ;; \
      *) echo "Radicle ships no binaries for ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    rad="radicle-${RADICLE_VERSION}-${target}.tar.xz"; \
    httpd="radicle-httpd-${RADICLE_HTTPD_VERSION}-${target}.tar.xz"; \
    curl -fsSLO "${FILES}/${RADICLE_VERSION}/${rad}"; \
    echo "${sum}  ${rad}" | sha256sum -c -; \
    curl -fsSLO "${FILES}/radicle-httpd/${RADICLE_HTTPD_VERSION}/${httpd}"; \
    curl -fsSLO "${FILES}/radicle-httpd/${RADICLE_HTTPD_VERSION}/${httpd}.sha256"; \
    echo "$(cut -d' ' -f1 "${httpd}.sha256")  ${httpd}" | sha256sum -c -; \
    mkdir -p /out; \
    tar -xJf "${rad}"   --strip-components=1 -C /out; \
    tar -xJf "${httpd}" --strip-components=1 -C /out; \
    ls -l /out/bin

FROM ${DEBIAN}
# git: the node shells out to it to serve and fetch repos. tini: a proper PID 1 so SIGTERM stops the node cleanly.
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates git tini \
 && rm -rf /var/lib/apt/lists/* \
 && groupadd --gid 1000 seed \
 && useradd --uid 1000 --gid 1000 --home-dir /home/seed --create-home --shell /usr/sbin/nologin seed
COPY --from=download /out/bin/ /usr/local/bin/

# The node's keys, config and repos all live here. Mount a volume on it.
ENV RAD_HOME=/radicle
RUN mkdir -p /radicle && chown seed:seed /radicle
USER seed
WORKDIR /home/seed
EXPOSE 8776 8080
ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["radicle-node"]
