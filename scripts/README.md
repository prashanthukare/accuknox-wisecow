# Scripts

Two small operational scripts, both in Bash so they run on any Linux box with
`bash`, `curl`, `ps` and `df`. Nothing else to install.

## system_health_monitor.sh

Checks CPU, memory and disk usage, prints the top processes by CPU, and raises
an alert when any value crosses its threshold.

- CPU comes from `/proc/stat`: it reads the counters twice, one second apart, and
  compares busy ticks against total ticks.
- Memory comes from `/proc/meminfo`: `MemTotal - MemAvailable` as a percentage.
- Disk comes from `df` for one mount point (`/` by default).
- Processes come from `ps`, sorted by CPU.

Thresholds are environment variables with defaults of 80%. Exit code is 0 when
everything is fine and 1 when there is at least one alert, so a cron job or a
pipeline can react to it.

```bash
# normal run, defaults
./scripts/system_health_monitor.sh

# stricter thresholds, and also append to a log file
CPU_THRESHOLD=90 MEM_THRESHOLD=85 DISK_THRESHOLD=90 \
  LOG_FILE=/tmp/health.log ./scripts/system_health_monitor.sh

# run every 5 minutes from cron
*/5 * * * * /path/to/scripts/system_health_monitor.sh >> /var/log/health.out 2>&1
```

Sample output:

```
===== system health check on ubuntu at 2026-12-28 09:20:01 =====
CPU usage:    12% (threshold 80%)
Memory usage: 41% (threshold 80%)
Disk usage on /: 63% (threshold 80%)

Top 5 processes by CPU:
    PID COMMAND         %CPU %MEM
   1234 python3          4.1  1.2
   ...

Result: all checks are under their thresholds.
```

## app_health_checker.sh

Calls a URL, reads the HTTP status code, and reports the app as UP or DOWN. It
retries a few times before giving up, so one slow response does not raise a
false alarm. Exit code is 0 when the app is up and 1 when it is down.

```bash
# default: http://localhost:4499, expects HTTP 200, 3 attempts
./scripts/app_health_checker.sh

# a specific URL
./scripts/app_health_checker.sh http://localhost:4499

# through the TLS Ingress with the self-signed certificate
CURL_OPTS=-k ./scripts/app_health_checker.sh https://wisecow.local

# a 204 from a different app, 5 attempts, 10 second timeout
EXPECTED_STATUS=204 RETRIES=5 TIMEOUT=10 ./scripts/app_health_checker.sh https://example.com/api/health
```

Sample output:

```
DOWN: https://wisecow.local returned HTTP 000, expected 200 (attempt 1 of 3)
UP: https://wisecow.local returned HTTP 200 (attempt 2 of 3)
```

`HTTP 000` is what curl reports when it cannot connect at all, which usually
means the app is not running, the port is wrong, or the certificate was
rejected (use `CURL_OPTS=-k` for the self-signed one).
