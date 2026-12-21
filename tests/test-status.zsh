#!/usr/bin/env zsh
# Run with zsh -f tests/test-status.zsh
set -eu
repo=${0:A:h:h}
export HOME=$(mktemp -d)
trap 'rm -rf -- "$HOME"' EXIT
mkdir "$HOME/.config"
cd "$HOME"
cat > .config/starship-system-status.sh <<'SH'
#!/bin/sh
[ "$2" = sample ] || exit 1
case $1 in
  ram) echo "OK 8GiB/10GiB" ;;
  load) echo "WARN 7.12" ;;
  disk)
    if [ "$PWD" = "$HOME" ]; then
      sleep 2
      echo "CRIT 3"
    else
      echo "OK 80"
    fi ;;
esac
SH
chmod +x .config/starship-system-status.sh
export STARSHIP_PILLS=on
source "$repo/home/.config/starship-theme.zsh"
zmodload zsh/zselect
_starship_refresh_status
for metric in ram load; do
  zselect -t 300 -r "$_starship_fd[$metric]"
done
_starship_refresh_status
[[ $STARSHIP_RAM_OK == 8GiB/10GiB && $STARSHIP_LOAD_WARN == 7.12 ]]
[[ -n ${_starship_fd[disk]-} && -z ${STARSHIP_DISK_CRIT-} ]]
cd .config
zselect -t 500 -r "$_starship_fd[disk]"
_starship_refresh_status
[[ -z ${STARSHIP_DISK_CRIT-} ]]
zselect -t 300 -r "$_starship_fd[disk]"
_starship_refresh_status
[[ $STARSHIP_DISK_OK == 80 ]]
for layout in starship starship-2line starship-3line; do
  output=$(STARSHIP_CONFIG="$repo/home/.config/$layout.toml" TERM=xterm starship prompt)
  [[ $output == *8GiB/10GiB* && $output == *7.12* && $output == *80%* ]]
done
