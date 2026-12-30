#!/bin/bash
# Start Icecast and Liquidsoap. If either one exits, stop the other and exit,
# so Docker's restart policy brings the whole container back.
set -euo pipefail

required=(ICECAST_SOURCE_PASSWORD ICECAST_RELAY_PASSWORD ICECAST_ADMIN_USER ICECAST_ADMIN_PASSWORD
          NEXT_PASSWORD DB_HOST DB_NAME DB_USER DB_PASSWORD)
missing=0
for var in "${required[@]}"; do
  if [ -z "${!var:-}" ]; then
    echo "entrypoint: required environment variable $var is not set" >&2
    missing=1
  fi
done
[ "$missing" -eq 0 ] || exit 1

export ICECAST_HOSTNAME="${ICECAST_HOSTNAME:-gbs.fm}"

# Render the Icecast config. Only the listed variables are substituted.
envsubst '$ICECAST_SOURCE_PASSWORD $ICECAST_RELAY_PASSWORD $ICECAST_ADMIN_USER $ICECAST_ADMIN_PASSWORD $ICECAST_HOSTNAME' \
  < /app/icecast.xml.template > /etc/icecast2/icecast.xml
chown root:icecast /etc/icecast2/icecast.xml
chmod 640 /etc/icecast2/icecast.xml

setpriv --reuid=icecast2 --regid=icecast --init-groups \
  icecast2 -c /etc/icecast2/icecast.xml &
icecast_pid=$!

# Give Icecast a moment to listen before Liquidsoap connects (outputs are fallible, so this is only cosmetic).
for _ in $(seq 1 50); do
  (exec 3<>/dev/tcp/127.0.0.1/8000) 2>/dev/null && break
  sleep 0.2
done

HOME=/app setpriv --reuid=liq --regid=liq --init-groups \
  liquidsoap /app/ices.liq &
liquidsoap_pid=$!

stop_all() {
  kill -TERM "$liquidsoap_pid" "$icecast_pid" 2>/dev/null || true
}
trap stop_all TERM INT

status=0
wait -n "$icecast_pid" "$liquidsoap_pid" || status=$?
echo "entrypoint: a process exited (status $status), stopping the container" >&2
stop_all
wait || true
exit "$status"
