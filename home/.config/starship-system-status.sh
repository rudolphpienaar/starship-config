#!/bin/sh
# Managed by this repository.
# Print compact system values for Starship's status pills.

# Avoid searching network-mounted PATH entries for awk and df on each prompt.
PATH=/usr/bin:/bin:$PATH

human_bytes() {
  awk -v bytes="$1" 'BEGIN {
    split("B KiB MiB GiB TiB", units, " ")
    unit = 1
    while (bytes >= 1024 && unit < 5) {
      bytes /= 1024
      unit++
    }
    if (unit == 1) printf "%d%s\n", bytes, units[unit]
    else if (bytes >= 10) printf "%.0f%s\n", bytes, units[unit]
    else printf "%.1f%s\n", bytes, units[unit]
  }'
}

ram_values() {
  if [ -r /proc/meminfo ]; then
    total=
    available=
    while read -r key amount units; do
      case $key in
        MemTotal:) total=$amount ;;
        MemAvailable:) available=$amount ;;
      esac
      [ -n "$total" ] && [ -n "$available" ] && break
    done < /proc/meminfo
    [ -n "$total" ] && [ -n "$available" ] || return 1
    printf '%s %s\n' "$((available * 1024))" "$((total * 1024))"
    return
  fi

  if command -v vm_stat >/dev/null 2>&1 && command -v sysctl >/dev/null 2>&1; then
    total_bytes=$(sysctl -n hw.memsize 2>/dev/null) || return 1
    available_bytes=$(vm_stat | awk '
      NR == 1 {
        page_size = $8
        gsub(/[^0-9]/, "", page_size)
      }
      /^Pages (free|inactive|speculative):/ {
        pages = $NF
        gsub(/[^0-9]/, "", pages)
        available += pages
      }
      END {
        if (page_size && available) printf "%.0f\n", page_size * available
        else exit 1
      }
    ') || return 1
    printf '%s %s\n' "$available_bytes" "$total_bytes"
    return 0
  fi

  return 1
}

free_disk_value() {
  # POSIX df reports capacity as an integer percentage in its fifth column.
  used_percent=$(df -Pk . 2>/dev/null | awk 'NR == 2 { gsub(/%/, "", $5); print $5 }')
  case $used_percent in
    ''|*[!0-9]*) return 1 ;;
  esac
  printf '%s\n' "$((100 - used_percent))"
}

load_value() {
  if [ -r /proc/loadavg ]; then
    read -r average rest < /proc/loadavg || return 1
    printf '%s\n' "$average"
    return
  fi

  if command -v sysctl >/dev/null 2>&1; then
    sysctl -n vm.loadavg 2>/dev/null | awk '{ gsub(/[{}]/, ""); print $1; exit }'
    return
  fi

  return 1
}

# Sample once so the color and displayed value always agree.
request=${1:-}
mode=${2:-}
metric=${request%-state}
case $metric in
  ram)
    values=$(ram_values) || exit 1
    value=${values% *}
    total=${values#* }
    ;;
  disk) value=$(free_disk_value) || exit 1 ;;
  load) value=$(load_value) || exit 1 ;;
  *) exit 2 ;;
esac
[ -n "$value" ] || exit 1

state=$(awk -v total="${total:-}" -v value="$value" -v metric="$metric" 'BEGIN {
  if (metric == "ram") {
    if (total <= 0) exit 1
    value = value * 100 / total
  }
  if (metric == "load")
    print (value > 10 ? "red" : value > 5 ? "yellow" : "normal")
  else
    print (value < 5 ? "red" : value < 15 ? "yellow" : "normal")
}') || exit 1

case $request in
  *-state) [ "$state" = "$mode" ]; exit $? ;;
esac
if [ "$metric" = ram ]; then
  value="$(human_bytes "$value")/$(human_bytes "$total")"
fi
if [ "$mode" = sample ]; then
  case $state in
    normal) color=OK ;;
    yellow) color=WARN ;;
    red) color=CRIT ;;
  esac
  printf '%s %s\n' "$color" "$value"
else
  printf '%s\n' "$value"
fi
