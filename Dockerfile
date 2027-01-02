# gbs.fm stream: Icecast2 + Liquidsoap in one container.
# Base is the official Liquidsoap image (Debian trixie). Bump the tag to upgrade.
FROM savonet/liquidsoap:v2.4.7

LABEL org.opencontainers.image.source="https://github.com/ScuttleSE/gbsfm_ices" \
      org.opencontainers.image.description="gbs.fm stream (Icecast2 + Liquidsoap)"

USER root

# icecast2: the streaming server
# python3-pymysql: pure-Python MySQL client for the DJ password check (no compiler needed)
# ffmpeg: system FFmpeg with libopenmpt, used by ices.liq to decode tracker modules and .ram
# gettext-base: envsubst, used to render icecast.xml from the template at startup
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      icecast2 ffmpeg python3 python3-pymysql gettext-base ca-certificates \
 && rm -rf /var/lib/apt/lists/* \
 # Liquidsoap runs as uid 1000 so it can write to /srv/music/liveshows (owned by 1000 on the host)
 && useradd --uid 1000 --user-group --no-create-home --home-dir /app --shell /usr/sbin/nologin liq \
 && mkdir -p /app/.cache && chown liq:liq /app/.cache

WORKDIR /app
COPY bees.mp3 icecast.xml.template ices.liq getsong.py streampw.py /app/
COPY --chmod=755 entrypoint.sh /app/entrypoint.sh

EXPOSE 8000 8889

HEALTHCHECK --interval=30s --timeout=5s --start-period=30s \
  CMD python3 -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/status-json.xsl', timeout=4)"

ENTRYPOINT ["/app/entrypoint.sh"]
