# gbs.fm stream: Icecast2 + Liquidsoap in one container.
#
# Liquidsoap comes from our own .deb in dist/, built by liquidsoap-build/build.sh against
# Debian's FFmpeg (which has libopenmpt, for tracker modules). Build it first:
#   liquidsoap-build/build.sh 2.4.7 && docker compose up -d --build
# Keep the Debian release here the same as in liquidsoap-build/Dockerfile.
FROM debian:trixie

LABEL org.opencontainers.image.source="https://github.com/ScuttleSE/gbsfm_ices" \
      org.opencontainers.image.description="gbs.fm stream (Icecast2 + Liquidsoap)"

# dist/ must hold exactly one liquidsoap_*.deb (build.sh takes care of that).
COPY dist/liquidsoap_*.deb /tmp/

# liquidsoap_*.deb: pulls in Debian's FFmpeg libraries (libavformat61, libopenmpt, ...)
# icecast2: the streaming server
# python3-pymysql: pure-Python MySQL client for the DJ password check (no compiler needed)
# gettext-base: envsubst, used to render icecast.xml from the template at startup
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      /tmp/liquidsoap_*.deb icecast2 python3 python3-pymysql gettext-base ca-certificates \
 && rm -rf /var/lib/apt/lists/* /tmp/liquidsoap_*.deb \
 # Liquidsoap runs as uid 1000 so it can write to /srv/music/liveshows (owned by 1000 on the host)
 && useradd --uid 1000 --user-group --no-create-home --home-dir /app --shell /usr/sbin/nologin liq \
 && mkdir -p /app/.cache && chown liq:liq /app/.cache

WORKDIR /app
COPY bees.mp3 icecast.xml.template ices.liq getsong.py streampw.py /app/
COPY --chmod=755 entrypoint.sh /app/entrypoint.sh

# Type-check the script at build time, and fill Liquidsoap's cache so it starts quickly.
RUN HOME=/app setpriv --reuid=liq --regid=liq --init-groups liquidsoap --check /app/ices.liq

EXPOSE 8000 8889

HEALTHCHECK --interval=30s --timeout=5s --start-period=30s \
  CMD python3 -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/status-json.xsl', timeout=4)"

ENTRYPOINT ["/app/entrypoint.sh"]
