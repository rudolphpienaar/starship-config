# Managed by this repository.
# Shared Starship runtime used by ordinary installs and Home Manager.

# Android's Starship username module requires an exported USER. Resolve it
# at shell startup so installs remain portable between users and machines.
if [[ -z "${USER:-}" ]]; then
  USER=$(id -un 2>/dev/null) || USER=${LOGNAME:-}
fi
export USER

export STARSHIP_PILLS=${STARSHIP_PILLS:-"on"}
export STARSHIP_LAYOUT=${STARSHIP_LAYOUT:-"2line"}

_apply_starship_config() {
  if [[ "$STARSHIP_PILLS" == "off" ]]; then
    export STARSHIP_CONFIG="$HOME/.config/starship-nopills.toml"
  else
    export STARSHIP_CONFIG="$HOME/.config/starship-${STARSHIP_LAYOUT}.toml"
  fi
}

tp() {
  if [[ "$STARSHIP_PILLS" == "on" ]]; then
    STARSHIP_PILLS="off"
    echo "Pills: OFF"
  else
    STARSHIP_PILLS="on"
    echo "Pills: ON (Layout: ${STARSHIP_LAYOUT})"
  fi
  _apply_starship_config
}

tl() {
  if [[ "$STARSHIP_PILLS" != "on" ]]; then
    echo "Cannot toggle layout: pills are currently toggled OFF. Turn them on with 'tp'."
    return 1
  fi

  if [[ "$STARSHIP_LAYOUT" == "3line" ]]; then
    STARSHIP_LAYOUT="2line"
  else
    STARSHIP_LAYOUT="3line"
  fi

  echo "Layout: ${STARSHIP_LAYOUT}"
  _apply_starship_config
}

_apply_starship_config
command -v starship &>/dev/null && eval "$(starship init zsh)"

# Keep one pipe per metric. Only consume completed samples at prompt time.
typeset -gA _starship_fd _starship_next
typeset -g _starship_disk_dir
_starship_refresh_status() {
  emulate -L zsh
  [[ $STARSHIP_PILLS == on ]] || return 0
  local metric fd color value prefix
  for metric in ram disk load; do
    prefix=STARSHIP_${(U)metric}
    fd=${_starship_fd[$metric]-}
    if [[ $metric == disk && $_starship_disk_dir != "$PWD" ]]; then
      unset STARSHIP_DISK_OK STARSHIP_DISK_WARN STARSHIP_DISK_CRIT
      _starship_next[disk]=0
    fi
    if [[ -n $fd ]]; then
      zselect -t 0 -r "$fd" || continue
      if read -r -u "$fd" color value &&
         [[ $color == (OK|WARN|CRIT) && -n $value ]] &&
         [[ $metric != disk || $_starship_disk_dir == "$PWD" ]]; then
        unset ${prefix}_OK ${prefix}_WARN ${prefix}_CRIT
        export "${prefix}_${color}=$value"
      fi
      exec {fd}<&-
      unset "_starship_fd[$metric]"
    fi
    (( SECONDS >= ${_starship_next[$metric]:-0} )) || continue
    [[ $metric == disk ]] && _starship_disk_dir=$PWD
    exec {fd}< <("$HOME/.config/starship-system-status.sh" "$metric" sample </dev/null 2>/dev/null)
    _starship_fd[$metric]=$fd
    _starship_next[$metric]=$(( SECONDS + 5 ))
  done
  return 0
}

if [[ -o interactive ]] && zmodload zsh/zselect; then
  autoload -Uz add-zsh-hook
  add-zsh-hook precmd _starship_refresh_status
  _starship_refresh_status
fi
