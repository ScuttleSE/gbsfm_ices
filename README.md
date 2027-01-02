# gbsfm_ices

The gbs.fm stream: **Icecast2** and **Liquidsoap** in one Docker container.

Liquidsoap plays, in order of priority:

1. `manual_adds` – a request queue, pushed to over telnet
2. the live DJ input (harbor, port 8889, password checked against the database)
3. the gbs.fm playlist (fetched from `gbsfm-web`'s `/next/` view), with an hourly jingle from the `jingles` queue
4. `bees.mp3`, if nothing else is available

It sends the result to Icecast as `/96`, `/128`, `/192`, `/256`, `/320` (MP3) and `/flac` (Ogg FLAC).
Live shows are recorded to `/srv/music/liveshows/`.

## Files

| File | Purpose |
|---|---|
| `ices.liq` | Liquidsoap script |
| `icecast.xml.template` | Icecast config; secrets are filled in from the environment at startup |
| `getsong.py` | Gets the next song path from gbs.fm |
| `streampw.py` | Checks a live DJ password against `playlist_settings.stream_password` |
| `entrypoint.sh` | Renders the config and runs Icecast (as `icecast2`) and Liquidsoap (as uid 1000) |
| `docker-compose.yml` | Service definition (container `ices` on the external `gbsfm` network) |
| `.env.example` | Every setting the container needs. Copy to `.env` |

## Deploy (on the server)

```sh
git clone https://github.com/ScuttleSE/gbsfm_ices.git ~/repos/gbsfm_ices
cd ~/repos/gbsfm_ices
cp .env.example .env && chmod 600 .env   # then fill in the values
liquidsoap-build/build.sh                # builds dist/liquidsoap_*.deb (~10 min)
docker compose up -d --build
```

Update:

```sh
cd ~/repos/gbsfm_ices && git pull && docker compose up -d --build
```

`.env` is git-ignored. Never commit it.

## Things that depend on this container

- **gbsfm-web** calls the telnet interface at `ices:1234`: `320.skip`, `96.remaining`, `jingles.push <path>`.
  The bots use `manual_adds.push <path>`. Liquidsoap 2.4 does not accept ids that start with a digit,
  so the outputs are named `mp3_96` and so on, and `ices.liq` registers `96.skip`/`96.remaining` …
  `320.skip`/`320.remaining` as aliases.
- **gbsfm-web** uses the Icecast admin login (`ICECAST_ADMIN=user:password` in its `.env`) for
  listener counts and metadata updates. Change it in both places.
- **gbsfm-web** `NEXT_PASSWORD` must equal `NEXT_PASSWORD` here.
- **caddy** proxies the mounts to `ices:8000`.

## How the playlist is fetched

Every call to `/next/` **advances** the website's playlist. Liquidsoap must not prefetch:
the script uses `request.dynamic(prefetch=0)` and calls `/next/` once per track,
5 seconds before the current track ends, or right away when a track is skipped.
A watchdog retries every 30 seconds if the queue runs empty.

## Upgrading Liquidsoap

Liquidsoap is our own build against Debian's FFmpeg (for tracker modules), made by
`liquidsoap-build/build.sh` into `dist/`. See `FORMATS.md` for details.

```sh
cd liquidsoap-build && ./build.sh 2.4.8     # ~10 min cold; only replaces dist/ on success
cd .. && docker compose up -d --build
```

A fresh clone has no `dist/` (it is not in git): run `liquidsoap-build/build.sh` before the
first `docker compose up -d --build`.
The runtime image runs `liquidsoap --check` on `ices.liq` while it builds.
When you test, do not let a test container call the real `/next/`. Set `NEXT_URL` to a stub.
