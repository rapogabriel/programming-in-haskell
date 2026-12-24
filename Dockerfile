# Image to compile and run the Haskell programs in this repository.
# The code is not copied: the Justfile mounts the repository at /workspace.

# ---- Stage 1: build the libraries and trim GHC ----
# Not part of the final image, but kept in Docker's build cache.
# Same GHC version as the one installed locally via ghcup.
FROM haskell:9.6.7-slim AS builder

ENV CABAL_DIR=/opt/cabal

# Libraries available to all programs. To add another one, include it in
# this list: the Justfile rebuilds the image on the next run.
RUN cabal update \
    && cabal install --lib --package-env=/opt/ghc-env \
        base \
        containers \
        hspec \
        QuickCheck \
    && chmod -R a+rX /opt/cabal /opt/ghc-env

# Removes what compiling and running ordinary programs does not need:
# - profiling libraries (`ghc -prof`) and the debug runtime (`ghc -debug`);
# - external interpreter (`-fexternal-interpreter`);
# - static libraries and interfaces of the `ghc` and `Cabal` packages. The .so
#   files stay: GHC itself uses them. If a library added above depends on
#   `ghc` or `Cabal`, remove the last four patterns;
# - documentation.
RUN find /opt/ghc ! -type d \( \
        -name '*.p_hi' -o -name '*_p.a' \
        -o -name '*_debug.a' \
        -o -name 'ghc-iserv*' \
        -o -name 'libHSghc-9*.a' \
        -o -name 'libHSCabal*.a' \
        -o -path '*-linux-ghc-*/ghc-9*/*hi' \
        -o -path '*-linux-ghc-*/Cabal-*/*hi' \
    \) -delete \
    && rm -rf /opt/ghc/*/share/doc /opt/ghc/*/share/man

# ---- Stage 2: final image ----
# Must be the same Debian release as the base image of stage 1.
FROM debian:bullseye-slim

# What GHC needs to compile and link. Add g++ if a library uses C++.
# Debian 11 is out of support and its mirrors are deleting packages, so this uses
# the snapshot that the base image lists, commented out, in sources.list.
RUN sed -i -e '/^deb /d' -e 's/^# deb /deb /' /etc/apt/sources.list \
    && apt-get -o Acquire::Check-Valid-Until=false update \
    && apt-get install -y --no-install-recommends \
        gcc \
        libc6-dev \
        libffi-dev \
        libgmp-dev \
        libnuma-dev \
        libtinfo-dev \
    && rm -rf /var/lib/apt/lists/*

# The paths must be the same as in stage 1: GHC and the package database
# store absolute paths.
COPY --from=builder /opt/ghc /opt/ghc
COPY --from=builder /opt/cabal/store /opt/cabal/store
COPY --from=builder /opt/ghc-env /opt/ghc-env
# Uncomment if programs are run with `cabal` inside the container:
# COPY --from=builder /usr/local/bin/cabal /usr/local/bin/cabal

# GHC_ENVIRONMENT makes GHC see the installed libraries.
ENV LANG=C.UTF-8 \
    PATH=/opt/ghc/9.6.7/bin:$PATH \
    GHC_ENVIRONMENT=/opt/ghc-env

# The container runs as the host user, who needs a place to write the
# build artifacts.
RUN mkdir -m 1777 /build
ENV HOME=/tmp

WORKDIR /workspace

# Keeps the container alive; programs are run with `docker exec`.
CMD ["sleep", "infinity"]