#!/usr/bin/env bash
#
# app_health_checker.sh
#
# Checks whether an application is up by calling its URL and looking at the
# HTTP status code. Retries a few times before calling it down, so a single
# slow response does not raise a false alarm.
#
# Usage:
#   ./app_health_checker.sh http://localhost:4499
#   URL=https://wisecow.local EXPECTED_STATUS=200 RETRIES=5 ./app_health_checker.sh
#   CURL_OPTS=-k ./app_health_checker.sh https://wisecow.local   # self-signed certificate
#
# Exit codes:
#   0 = up (expected status code received)
#   1 = down (wrong status code, or no answer at all)

set -u

URL="${1:-${URL:-http://localhost:4499}}"
EXPECTED_STATUS="${EXPECTED_STATUS:-200}"
RETRIES="${RETRIES:-3}"
TIMEOUT="${TIMEOUT:-5}"
SLEEP_BETWEEN="${SLEEP_BETWEEN:-2}"
# Extra curl flags, for example "-k" to accept a self-signed certificate.
CURL_OPTS="${CURL_OPTS:-}"

attempt=1
while [ "$attempt" -le "$RETRIES" ]; do
    # %{http_code} prints 000 when curl cannot connect at all.
    # shellcheck disable=SC2086
    status=$(curl -s -o /dev/null -w '%{http_code}' --max-time "$TIMEOUT" $CURL_OPTS "$URL" 2>/dev/null || true)
    status="${status:-000}"

    if [ "$status" = "$EXPECTED_STATUS" ]; then
        echo "UP: $URL returned HTTP $status (attempt $attempt of $RETRIES)"
        exit 0
    fi

    echo "DOWN: $URL returned HTTP $status, expected $EXPECTED_STATUS (attempt $attempt of $RETRIES)"
    attempt=$((attempt + 1))
    if [ "$attempt" -le "$RETRIES" ]; then
        sleep "$SLEEP_BETWEEN"
    fi
done

echo "DOWN: $URL did not return HTTP $EXPECTED_STATUS after $RETRIES attempts"
exit 1
