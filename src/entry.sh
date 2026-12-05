#!/usr/bin/env sh

echo 'testing file'
/usr/bin/rsnapshot -D -c /srv/rsnapshot.conf configtest || { echo 'configtest failed, exiting'; exit 1; }

if [ ! -d /out/snapshots/daily.0 ]; then
  echo 'no daily.0 found, running initial daily'
  (cd /srv && /usr/bin/rsnapshot -c /srv/rsnapshot.conf daily) || true
else
  echo 'daily.0 exists, skipping initial run'
fi

echo 'starting crond'
exec /usr/sbin/crond -f -l 0
