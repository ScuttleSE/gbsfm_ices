# Audio formats: tracker modules and .ram

Written 2027-01-02.

## The problem

After the move to `savonet/liquidsoap:v2.4.7`, `.s3m/.xm/.it/.mod` files and RealAudio
`.ram` files stopped playing. Each one was skipped with:

```
[decoder:2] Error while checking file's content: Avutil.Error(Invalid data found when processing input)
Could not resolve request ...s3m: file could not be decoded with the correct content.
```

Cause: savonet compiles its own FFmpeg straight into the `liquidsoap` binary (static
linking), and that FFmpeg is built without `--enable-libopenmpt`. Installing another
FFmpeg in the image does not change this, because Liquidsoap never loads it. The old
setup used a distro FFmpeg, which has libopenmpt.

## What we did (current setup)

- `Dockerfile`: installs Debian's `ffmpeg`, which includes libopenmpt.
- `ices.liq`: a `decoder.add(name="SYSFFMPEG", ...)` hook near the top. For `.ram` and
  tracker extensions (`mod s3m xm it mptm stm 669 mtm med okt far ult umx`) it runs the
  system `/usr/bin/ffmpeg` to convert the file to a temporary WAV when the request is
  resolved. Liquidsoap deletes the WAV after the track. All other formats use the
  built-in decoder as before.

Tested with real playback of one library file per format. All of these play:
mp3, flac, mp4, m4a, ogg, webm, opus, vqf, mp2, ra, ram, xm, s3m, it, mod, wma.

Notes:
- Conversion takes about a second for a normal module, and the next song is prepared
  5 s before the current one ends, so it is not noticeable. After a skip, a module may
  start about a second later than other files.
- Very long modules take longer. The hook gives up after 60 s, and the song is skipped.
- Temporary WAVs use about 10 MB per minute of audio in `/tmp` inside the container.
- If a module fails, the log shows `system ffmpeg failed: ...`.

To add another extension, add it to `file_extensions` in the hook.

## Option 1 (for later): Alpine + savonet's .apk

Savonet's release assets include Alpine `.apk` packages. Unlike the Docker image and the
Debian/Ubuntu `.deb`s, those link the **system** FFmpeg (check `.PKGINFO`: `depend =
so:libavformat.so.NN`). Alpine's FFmpeg has libopenmpt, so tracker modules work without
the hook.

Tested 2027-01-02 with `liquidsoap-2.4.7-r2-ocaml4.14.2-x86_64.apk`:
- It needs `libavformat.so.63` (FFmpeg 9), which only **Alpine edge** has (3.23 has FFmpeg 8).
- It also needs `libshine`, which is only in edge's `testing` repository.
- On edge + testing, everything played **except `.ram`** (cause not investigated).

Not used yet, because edge/testing is a moving target: an FFmpeg bump on edge can break a
rebuild until savonet publishes a matching `.apk`.

Move to it when a **stable** Alpine release provides the FFmpeg version the current
`.apk` needs, and libshine is available outside testing. Before switching:
- sort out `.ram` (or keep a small hook just for it)
- port the Dockerfile to Alpine: icecast, python3 + pymysql, gettext/envsubst, uid 1000 user
- the hook in `ices.liq` can then be removed (or reduced to `.ram`)

Options that were ruled out:
- Debian's own `liquidsoap` package links the system FFmpeg, but it is 2.3.2 in trixie,
  and `ices.liq` does not compile on 2.3.
- Compiling Liquidsoap with opam against the system FFmpeg would work, but it means a long
  build and an OCaml toolchain to maintain.
