# syntax=docker/dockerfile:1
#
# Builds Liquidsoap from opam against Debian trixie's own FFmpeg (which has libopenmpt),
# and packs it into a .deb. Nothing here runs the stream: use ./build.sh, which writes
# the .deb to ../dist/ for the runtime Dockerfile to install.
#
# The savonet Docker image and .debs have FFmpeg compiled into the binary, without
# libopenmpt. This build links the system libav* libraries dynamically instead.

ARG DEBIAN=trixie

FROM debian:${DEBIAN} AS build
ARG LIQUIDSOAP_VERSION=2.4.7
ARG PKG_REVISION=gbsfm1
ARG OPAMJOBS=4
# Optional Liquidsoap features, as opam packages. ices.liq needs: ffmpeg (decoding),
# lame (%mp3), ogg + flac (%ogg(%flac)). samplerate is a better resampler.
# output.icecast, harbor, telnet and process.* are built in.
ARG FEATURES="ffmpeg lame ogg flac samplerate"

# The opam switch lives at a fixed path, and the .deb installs it at the same path, because
# the binary has the location of its standard library (share/liquidsoap-lang) compiled in.
ENV OPAMROOT=/opt/liquidsoap/opam \
    OPAMYES=1 \
    OPAMCONFIRMLEVEL=unsafe-yes \
    OPAMROOTISOK=1 \
    OPAMJOBS=${OPAMJOBS} \
    DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      opam ocaml build-essential pkg-config m4 git ca-certificates curl unzip rsync \
      dpkg-dev file

# Debian's OCaml compiler (ocaml-system) saves compiling OCaml itself.
RUN opam init --bare --disable-sandboxing --no-setup \
 && opam switch create default ocaml-system

# Dependencies first (slow, cached), then Liquidsoap and its features.
# Liquidsoap and the features must be installed in ONE command: installed separately, opam
# picks the newest bindings (e.g. ffmpeg 2.x), then silently removes them again to fit
# Liquidsoap's version limits, and Liquidsoap is built without that feature.
# opam installs the needed Debian -dev packages (libavformat-dev, libmp3lame-dev, ...) itself.
# nice: keep the stream on the same machine responsive while this compiles.
RUN nice -n 19 opam install --deps-only liquidsoap.${LIQUIDSOAP_VERSION} ${FEATURES}
RUN nice -n 19 opam install liquidsoap.${LIQUIDSOAP_VERSION} ${FEATURES}

# Pack the .deb. Depends is worked out from the binary's shared libraries by dpkg-shlibdeps.
RUN set -eux; \
    P="$OPAMROOT/default"; \
    "$P/bin/liquidsoap" --version | head -1; \
    # (no "! cmd" checks: set -e ignores negated commands)
    if ldd "$P/bin/liquidsoap" | grep 'not found'; then exit 1; fi; \
    "$P/bin/liquidsoap" --build-config > /tmp/build-config; \
    grep -E '^ *- (FFmpeg|Ffmpeg|MP3|Flac \(ogg\)) *:' /tmp/build-config; \
    if grep -E '^ *- (FFmpeg|Ffmpeg|Flac \(ogg\)) *: *no' /tmp/build-config; then exit 1; fi; \
    grep -qE '^ *- MP3 *: *yes' /tmp/build-config; \
    ldd "$P/bin/liquidsoap" | grep -q libavformat; \
    mkdir -p /pkg/DEBIAN /pkg/usr/bin "/pkg$P/bin" "/pkg$P/share"; \
    cp "$P/bin/liquidsoap" "/pkg$P/bin/"; \
    for d in liquidsoap-lang liquidsoap; do \
      if [ -d "$P/share/$d" ]; then cp -a "$P/share/$d" "/pkg$P/share/"; fi; \
    done; \
    ln -s "$P/bin/liquidsoap" /pkg/usr/bin/liquidsoap; \
    mkdir -p /tmp/shlibs/debian; cd /tmp/shlibs; \
    printf 'Source: liquidsoap\n\nPackage: liquidsoap\nArchitecture: any\n' > debian/control; \
    DEPENDS="$(dpkg-shlibdeps -O -e "/pkg$P/bin/liquidsoap" 2>/dev/null | sed -n 's/^shlibs:Depends=//p')"; \
    ARCH="$(dpkg --print-architecture)"; \
    VERSION="${LIQUIDSOAP_VERSION}-${PKG_REVISION}"; \
    printf '%s\n' \
      "Package: liquidsoap" \
      "Version: ${VERSION}" \
      "Architecture: ${ARCH}" \
      "Maintainer: gbs.fm <noreply@gbs.fm>" \
      "Depends: ${DEPENDS}" \
      "Section: sound" \
      "Priority: optional" \
      "Description: Liquidsoap ${LIQUIDSOAP_VERSION}, linked against the system FFmpeg" \
      " Built from opam for gbs.fm with: ${FEATURES}." \
      > /pkg/DEBIAN/control; \
    cat /pkg/DEBIAN/control; \
    mkdir -p /out; \
    dpkg-deb --root-owner-group --build /pkg "/out/liquidsoap_${VERSION}_${ARCH}.deb"

# Smoke test: install the .deb on a clean Debian and type-check a script that uses the
# features ices.liq needs. If this fails, the build fails and no .deb is written.
FROM debian:${DEBIAN} AS test
COPY --from=build /out/ /out/
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends /out/*.deb \
 && ldd /usr/bin/liquidsoap | grep libavformat \
 && ldd "$(ldd /usr/bin/liquidsoap | awk '/libavformat/ {print $3}')" | grep libopenmpt \
 && printf '%s\n' \
      'settings.init.allow_root := true' \
      's = sine()' \
      'output.icecast(%mp3(bitrate=96), host="localhost", password="x", mount="a", s)' \
      'output.icecast(%ogg(%flac), host="localhost", password="x", mount="b", s)' \
      'output.file(%mp3(bitrate=320, id3v2=true), "/tmp/x.mp3", s)' \
      > /tmp/t.liq \
 && liquidsoap --check /tmp/t.liq \
 && touch /out/.tested

# File extensions for the website: everything Liquidsoap hands to FFmpeg, sorted into the
# categories in extension-categories.txt (which also lists what to leave out: video,
# subtitles, images, playlists). Writes extensions.json (by category) and extensions.txt (flat).
COPY extension-categories.txt categorize.awk /tmp/
# "ram" is not in Liquidsoap's default list; ices.liq adds it (keep the two in step).
RUN printf '%s\n' \
      'settings.init.allow_root := true' \
      'list.iter(print, [...settings.decoder.file_extensions.ffmpeg(), "ram"])' \
      'shutdown()' \
      > /tmp/ext.liq \
 && liquidsoap /tmp/ext.liq 2>/dev/null | grep -E '^[A-Za-z0-9+_]+$' | sort -u > /tmp/all.txt \
 && test -s /tmp/all.txt \
 && awk -v FLAT=/out/extensions.txt -f /tmp/categorize.awk \
      /tmp/extension-categories.txt /tmp/all.txt > /out/extensions.json \
 && echo "extensions: $(wc -l < /tmp/all.txt) total, $(wc -l < /out/extensions.txt) for the website" \
 && grep -qx s3m /out/extensions.txt && grep -qx mp3 /out/extensions.txt

# Output stage: only the .deb. ./build.sh exports this to ../dist/.
FROM scratch AS out
COPY --from=test /out/ /
