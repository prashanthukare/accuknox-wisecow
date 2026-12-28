#!/usr/bin/env bash
#
# system_health_monitor.sh
#
# Checks four things on a Linux machine and alerts when a threshold is crossed:
#   1. CPU usage
#   2. Memory usage
#   3. Disk usage
#   4. The top processes eating CPU
#
# Usage:
#   ./system_health_monitor.sh
#   CPU_THRESHOLD=90 MEM_THRESHOLD=85 DISK_THRESHOLD=90 ./system_health_monitor.sh
#   LOG_FILE=/var/log/health.log ./system_health_monitor.sh
#
# Exit codes:
#   0 = everything is under its threshold
#   1 = at least one alert
#
# Only needs bash and the coreutils/ps that every Linux box already has.

set -u

CPU_THRESHOLD="${CPU_THRESHOLD:-80}"
MEM_THRESHOLD="${MEM_THRESHOLD:-80}"
DISK_THRESHOLD="${DISK_THRESHOLD:-80}"
DISK_PATH="${DISK_PATH:-/}"
TOP_N="${TOP_N:-5}"
LOG_FILE="${LOG_FILE:-}"

ALERTS=0

log() {
    printf '%s\n' "$1"
    if [ -n "$LOG_FILE" ]; then
        printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1" >> "$LOG_FILE"
    fi
}

alert() {
    ALERTS=$((ALERTS + 1))
    log "ALERT: $1"
}

# CPU usage in percent.
# /proc/stat counts every CPU tick since boot. Read it twice, one second
# apart, and compare: the busy share is (all ticks - idle ticks) / all ticks.
cpu_usage() {
    local -a first second
    read -r -a first < /proc/stat
    sleep 1
    read -r -a second < /proc/stat

    local first_total=0 second_total=0 i
    for i in 1 2 3 4 5 6 7 8; do
        first_total=$((first_total + ${first[$i]:-0}))
        second_total=$((second_total + ${second[$i]:-0}))
    done

    local total_delta=$((second_total - first_total))
    local idle_delta=$(( ${second[4]:-0} - ${first[4]:-0} ))

    if [ "$total_delta" -le 0 ]; then
        echo 0
        return
    fi
    echo $(( (100 * (total_delta - idle_delta)) / total_delta ))
}

# Memory usage in percent: used = MemTotal - MemAvailable.
mem_usage() {
    local total available
    total=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)
    available=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)
    if [ -z "$total" ] || [ "$total" -eq 0 ]; then
        echo 0
        return
    fi
    echo $(( (100 * (total - available)) / total ))
}

# Disk usage in percent for one mount point.
disk_usage() {
    df -P "$DISK_PATH" | awk 'NR==2 {gsub("%", "", $5); print $5}'
}

main() {
    log "===== system health check on $(hostname) at $(date '+%Y-%m-%d %H:%M:%S') ====="

    local cpu mem disk
    cpu=$(cpu_usage)
    mem=$(mem_usage)
    disk=$(disk_usage)

    log "CPU usage:    ${cpu}% (threshold ${CPU_THRESHOLD}%)"
    log "Memory usage: ${mem}% (threshold ${MEM_THRESHOLD}%)"
    log "Disk usage on ${DISK_PATH}: ${disk}% (threshold ${DISK_THRESHOLD}%)"

    if [ "$cpu" -ge "$CPU_THRESHOLD" ]; then
        alert "CPU usage is ${cpu}%, over the ${CPU_THRESHOLD}% threshold"
    fi
    if [ "$mem" -ge "$MEM_THRESHOLD" ]; then
        alert "Memory usage is ${mem}%, over the ${MEM_THRESHOLD}% threshold"
    fi
    if [ "$disk" -ge "$DISK_THRESHOLD" ]; then
        alert "Disk usage on ${DISK_PATH} is ${disk}%, over the ${DISK_THRESHOLD}% threshold"
    fi

    log ""
    log "Top ${TOP_N} processes by CPU:"
    ps -eo pid,comm,%cpu,%mem --sort=-%cpu | head -n "$((TOP_N + 1))" | while IFS= read -r line; do
        log "  $line"
    done

    log ""
    if [ "$ALERTS" -gt 0 ]; then
        log "Result: ${ALERTS} alert(s)."
        exit 1
    fi
    log "Result: all checks are under their thresholds."
    exit 0
}

main
