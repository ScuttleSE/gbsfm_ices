# gbs.fm stream (Liquidsoap 2.4)
#
# Source priority: manual adds > live DJ > gbs.fm playlist (with hourly jingle) > bees.
# The telnet server (port 1234, only reachable on the docker network) is used by
# gbsfm-web and the bots: "jingles.push <uri>", "manual_adds.push <uri>",
# "320.skip", "96.remaining". Keep those ids stable.

settings.harbor.bind_addrs := ["0.0.0.0"]
settings.server.telnet := true
settings.server.telnet.bind_addr := "0.0.0.0"
settings.log.file := false
settings.log.stdout := true
settings.log.level := 3

# The FFmpeg built into the savonet Liquidsoap binary has no libopenmpt, so it cannot
# read tracker modules (and fails on RealAudio .ram). Convert those to a temporary WAV
# with the system ffmpeg (Debian's, which has libopenmpt) when the request is resolved.
# The WAV is deleted after the track. Everything else uses the built-in decoder.
# (Alpine's liquidsoap .apk links the system FFmpeg and would make this unnecessary,
# but as of 2027-01 it needs Alpine edge + testing.)
decoder.add(name="SYSFFMPEG", description="Formats the bundled FFmpeg lacks, via system ffmpeg",
  file_extensions=["ram","mod","s3m","xm","it","mptm","stm","669","mtm","med","okt","far","ult","umx"],
  fun (~rlog, ~maxtime:_, f) -> begin
    o = file.temp("sysffmpeg", ".wav")
    r = process.run(timeout=60., "/usr/bin/ffmpeg -nostdin -loglevel error -y -i #{process.quote(f)} -vn -c:a pcm_s16le #{process.quote(o)}")
    if r.status == "exit" and r.status.code == 0 then o.{temporary=true}
    else rlog("system ffmpeg failed: #{r.stderr}") file.remove(o) null end
  end)

icecast_password = environment.get("ICECAST_SOURCE_PASSWORD")

# Ask gbs.fm for the next song. Each call ADVANCES the website's playlist
# (it marks the returned song as now playing), so call it exactly once per track.
def get_request() =
  result = process.read.lines(timeout=10., "python3 /app/getsong.py")
  log("next song: #{result}")
  uri = list.hd(default="", result)
  if uri == "" then null else request.create(uri) end
end

# Live DJ login. The password goes to the checker as an environment variable,
# never as part of a shell command line. Because env is non-empty the process does not
# inherit our environment, so pass everything it needs explicitly.
def auth_gbsfm(params) =
  ret = process.read.lines(
    timeout=10.,
    env=[
      ("PATH", "/usr/bin:/bin"),
      ("STREAM_PASSWORD", params.password),
      ("DB_HOST", environment.get("DB_HOST")),
      ("DB_NAME", environment.get("DB_NAME")),
      ("DB_USER", environment.get("DB_USER")),
      ("DB_PASSWORD", environment.get("DB_PASSWORD"))
    ],
    "/usr/bin/python3 /app/streampw.py"
  )
  ok = list.hd(default="", ret) == "true"
  log("live login from #{params.address} (user #{params.user}): #{if ok then 'accepted' else 'rejected' end}")
  ok
end

# Jingles, an internal playlist we interact with via telnet
jingles = request.queue(id="jingles")

# Manual adds that will play immediately
manual_adds = request.queue(id="manual_adds")

# Live source
live = input.harbor("gbsfm_live", port=8889, auth=auth_gbsfm)

# Website playlist source. prefetch=0 means Liquidsoap never fetches on its own
# (the default prefetches one track ahead, which would advance the website early).
# Instead we fetch 5 seconds before the current track ends, or right away when a
# track is skipped (allow_partial), and add the result. Same timing as the 2.2 setup.
gbsfm = request.dynamic(id="gbsfm", prefetch=0, fun () -> null)

def queue_next() =
  r = get_request()
  if null.defined(r) then
    if not gbsfm.add(null.get(r)) then
      log.important("Error while queueing next request!")
    end
  else
    log.important("No next song from gbs.fm")
  end
end

gbsfm.on_position(synchronous=false, remaining=true, allow_partial=true, position={5.},
  fun (_, _) -> queue_next())

# First song, once the scheduler is running (so the fetch timeout applies)
thread.run(queue_next)

# If a fetch failed and nothing is queued, the playlist would stay silent (bees) forever.
# Retry every 30 seconds in that case.
thread.run(delay=30., every=30., fun () ->
  if not gbsfm.is_ready() and list.is_empty(gbsfm.queue()) then
    log.important("gbs.fm source is empty, fetching next song")
    queue_next()
  end
)

# Fallback
beees = single("/app/bees.mp3")

# Play a jingle at the top of the hour
gbsfm2 = switch([(predicate.activates({0m-5m}), jingles), ({true}, gbsfm)])

# Put them all together
radio = fallback(track_sensitive=false, [manual_adds, live, gbsfm2, beees])

# Liquidsoap 2.4 rejects ids starting with a digit, so outputs are named mp3_96 etc.
def stream(enc, (mount:string)) =
  output.icecast(
    enc,
    id=if mount == "flac" then "flac" else "mp3_#{mount}" end,
    fallible=true,
    host="localhost",
    port=8000,
    password=icecast_password,
    mount=mount,
    radio
  )
end

stream(%mp3(bitrate=96), "96")
stream(%mp3(bitrate=128), "128")
stream(%mp3(bitrate=192), "192")
stream(%mp3(bitrate=256), "256")
stream(%mp3(bitrate=320), "320")
stream(%ogg(%flac), "flac")

# Telnet names from Liquidsoap 2.2 (output ids "96".."320") still used by gbsfm-web:
# "320.skip" (skipsong.sh) and "96.remaining" (remaining.py). They act on the radio source,
# exactly like the old per-output commands did.
list.iter(
  fun (name) -> begin
    server.register(namespace=name, description="Skip the current track.", "skip",
      fun (_) -> begin radio.skip() "Done" end)
    server.register(namespace=name, description="Seconds left in the current track.", "remaining",
      fun (_) -> string(radio.remaining()))
  end,
  ["96", "128", "192", "256", "320"]
)

# Record live DJ shows. The filename is evaluated each time the file is opened.
output.file(
  %mp3(bitrate=320, id3v2=true),
  id="output_file",
  fallible=true,
  {"/srv/music/liveshows/GBSFM_live_show Recorded On #{time.string('%Y%m%d%H%M%S')}.mp3"},
  live
)
