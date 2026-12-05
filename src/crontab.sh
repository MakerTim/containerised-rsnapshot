# do daily/weekly/monthly maintenance
# larger intervals run before smaller ones (rsnapshot docs): yearly -> monthly -> weekly -> daily
# the higher levels only rotate (fast), daily does the actual rsync
# min   hour    day     month   weekday command
*       *       *       *       *       (echo "$(date)") >> /proc/1/fd/1
0       0       1       1       *       (cd /srv; /usr/bin/rsnapshot -c /srv/rsnapshot.conf yearly) >> /proc/1/fd/1
10      0       1       *       *       (cd /srv; /usr/bin/rsnapshot -c /srv/rsnapshot.conf monthly) >> /proc/1/fd/1
# weekly on day 1, 8, 15, 22, 29 of the month (intentional, not a fixed weekday)
20      0       */7     *       *       (cd /srv; /usr/bin/rsnapshot -c /srv/rsnapshot.conf weekly) >> /proc/1/fd/1
30      0       *       *       *       (cd /srv; /usr/bin/rsnapshot -c /srv/rsnapshot.conf daily) >> /proc/1/fd/1
