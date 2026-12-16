#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# F3-13 (D-046): kolorowy podglad logu ara (ara_loader.log) na zywo.
# Error i Fatal na czerwono, Warn na zolto, Debug i Verbose przygaszone.
# Kolory tylko na terminalu; NO_COLOR albo wyjscie do pliku lub potoku
# wylacza kolory. Tylko odczyt: bez blokady build/container.lock.
set -euo pipefail

# shellcheck source=lib/capi_common.sh
source "$(dirname "$0")/lib/capi_common.sh"
# shellcheck source=lib/fcw_live_common.sh
source "${FCW_SCRIPTS_DIR}/lib/fcw_live_common.sh"

usage() {
  cat <<EOF
Uzycie: $(basename "$0") [--no-follow] [--min-level POZIOM] [--no-color] [PLIK|-]

PLIK: log ara (np. kopia z fcw_logs); "-" = stdin. Bez PLIKU: log biezacego
przebiegu w kontenerze (/dev/shm/fcw_run/ara_loader.log, a gdy go nie ma,
config/fcw/.run/ara_loader.log).

  --no-follow         wypisz plik i zakoncz (domyslnie: na zywo jak tail -F)
  --min-level POZIOM  pokaz wpisy od POZIOMU wzwyz: Fatal, Error, Warn, Info,
                      Debug, Verbose (domyslnie Verbose, czyli wszystko;
                      wiersze bez formatu ara traktowane jak Info)
  --no-color          bez kolorow
  -h, --help          ta pomoc
EOF
}

follow=1
min_level="Verbose"
color="auto"
file=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-follow) follow=0 ;;
    --min-level)
      [[ $# -ge 2 ]] || die "$1 wymaga argumentu"
      min_level="$2"
      shift
      ;;
    --no-color) color="never" ;;
    -h | --help)
      usage
      exit 0
      ;;
    -) file="-" ;;
    -*)
      usage >&2
      die "nieznana opcja: $1"
      ;;
    *) file="$1" ;;
  esac
  shift
done

color_cmd=(python3 "${fcw_live_view_py}" color --min-level "${min_level}"
  --color "${color}")

if [[ "${file}" == "-" ]]; then
  exec "${color_cmd[@]}"
fi
if [[ -n "${file}" ]]; then
  [[ -f "${file}" ]] || die "brak pliku: ${file}"
  if [[ "${follow}" -eq 0 ]]; then
    exec "${color_cmd[@]}" <"${file}"
  fi
  tail -n +1 -F -- "${file}" | "${color_cmd[@]}"
  exit 0
fi

# Bez PLIKU: log w kontenerze. Plik stopu zamyka tail w kontenerze po Ctrl+C.
current='f=/dev/shm/fcw_run/ara_loader.log
[ -f "$f" ] || f="$1/config/fcw/.run/ara_loader.log"
[ -f "$f" ] || { echo "brak logu: /dev/shm/fcw_run i $1/config/fcw/.run" >&2; exit 1; }
echo "$f"'
src="$(fcw_container_sh "${current}" "${FCW_IN_CONTAINER}" </dev/null)" \
  || die "brak logu biezacego przebiegu"
if [[ "${follow}" -eq 0 ]]; then
  # stderr devcontainer bez EPIPE przy np. "| head" (blad pliku byl wyzej)
  fcw_container_sh 'cat -- "$1"' "${src}" </dev/null 2>/dev/null \
    | "${color_cmd[@]}" || true
  exit 0
fi
stop_rel="${fcw_live_dir_rel}/color-$$.stop"
mkdir -p "${FCW_ROOT}/${fcw_live_dir_rel}"
rm -f "${FCW_ROOT}/${stop_rel}"
finish() {
  trap '' INT TERM HUP
  touch "${FCW_ROOT}/${stop_rel}"
  sleep 1
  rm -f "${FCW_ROOT}/${stop_rel}"
}
trap finish EXIT
trap ':' INT
fcw_live_stream "${src}" "${stop_rel}" </dev/null | "${color_cmd[@]}" || true
