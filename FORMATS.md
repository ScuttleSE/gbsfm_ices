# Audio formats and the Liquidsoap build

Updated 2027-01-02.

## Why we build Liquidsoap ourselves

savonet's Docker image and their Debian/Ubuntu `.deb`s have FFmpeg compiled into the
`liquidsoap` binary, and that FFmpeg has no libopenmpt. Tracker modules
(`.s3m/.xm/.it/.mod` ...) failed with:

```
[decoder:2] Error while checking file's content: Avutil.Error(Invalid data found when processing input)
```

Installing another FFmpeg next to it does not help, because Liquidsoap never loads it.

So `liquidsoap-build/` compiles Liquidsoap with opam against **Debian's own FFmpeg**
(linked dynamically; Debian's libavformat includes libopenmpt) and packs it into a `.deb`.
The runtime `Dockerfile` installs that `.deb` on plain `debian:trixie`.

## Files

| Path | What it is |
|------|------------|
| `liquidsoap-build/Dockerfile` | Build image: opam build, `.deb` packing, smoke test, extension list |
| `liquidsoap-build/build.sh` | Runs the build; result goes to `dist/` |
| `liquidsoap-build/extension-categories.txt` | Categories (and exclusions) for the website's list of file types |
| `liquidsoap-build/categorize.awk` | Turns Liquidsoap's extension list into the categorized JSON |
| `dist/liquidsoap_<version>-gbsfm1_amd64.deb` | The package the runtime image installs (not in git) |
| `dist/extensions.json` | Playable file types by category, for the website (**in git**) |
| `dist/extensions.txt` | The same, flat, one per line (not in git) |
| `dist/previous/` | The files from the build before, for rollback |

## Upgrading Liquidsoap

```sh
cd liquidsoap-build && ./build.sh 2.4.8        # ~10 min cold; only replaces dist/ on success
cd .. && docker compose up -d --build          # installs the new .deb, restarts the stream
```

- The version must exist in opam (usually a few days after the GitHub release).
- The build fails (and `dist/` stays as it was) if FFmpeg, MP3 encoding or Ogg/FLAC come
  out disabled, if the binary does not link Debian's libavformat, if libavformat does not
  link libopenmpt, or if a test script using `%mp3`, `%ogg(%flac)` and `output.icecast`
  does not type-check. The runtime image also runs `liquidsoap --check` on `ices.liq`.
- `uncategorized: ...` in the build log means new extensions: sort them into
  `extension-categories.txt` if you want.
- Commit `dist/extensions.json` if it changed: the website's list of file types comes from it.
- Rollback: move the files in `dist/previous/` back into `dist/`, then `docker compose up -d --build`.
- New Debian release: change `DEBIAN=trixie` in `liquidsoap-build/Dockerfile` and
  `FROM debian:trixie` in `Dockerfile` together, then rebuild both.

## .ram

RealAudio `.ram` is not in Liquidsoap's default list of extensions and MIME types for
FFmpeg, so `ices.liq` adds `ram` and `audio/x-pn-realaudio`. The build adds `ram` to the
website list too. Keep the two in step.

## Tested

Real playback (a few seconds decoded, checked for non-silence) of one library file per
format, with the runtime image and the settings from `ices.liq`, all OK:
mp3, flac, mp4, m4a, ogg, webm, opus, vqf, mp2, ra, ram, xm, s3m, it, mod, wma.

## History and alternatives

- First fix (PR #2): savonet image + Debian `ffmpeg` CLI + a `decoder.add` hook in
  `ices.liq` that converted tracker modules and `.ram` to a temporary WAV. Replaced by this build.
- Alpine: savonet's Alpine `.apk` also links the system FFmpeg, but as of 2027-01 it needs
  Alpine edge (FFmpeg 9) plus libshine from edge/testing. (An earlier note said `.ram`
  failed there; that test was probably broken by a too-short timeout and the missing
  `ram` extension setting above.)
- Debian's own `liquidsoap` package links the system FFmpeg, but trixie has 2.3.2 and
  `ices.liq` needs 2.4.
