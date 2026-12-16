#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# F3-13 (D-046): wspolne funkcje podgladu na zywo (scripts/fcw_live.sh,
# scripts/fcw_log_color.sh). Tylko do `source` po lib/capi_common.sh.
# Strumien pliku z kontenera konczy sie po pojawieniu sie pliku stopu
# (sciezka wzgledem repo, widoczna z hosta i z kontenera), wiec w kontenerze
# nie zostaje proces tail po zamknieciu podgladu.

# shellcheck disable=SC2034  # zmienne uzywane przez skrypty wolajace

fcw_live_dir_rel="build/fcw_live"
fcw_live_view_py="${FCW_SCRIPTS_DIR}/lib/fcw_live_view.py"

# fcw_container_sh SKRYPT [ARG...]: bash -c SKRYPT w kontenerze CAPI
# (bezposrednio, gdy juz w kontenerze).
fcw_container_sh() {
  local script="$1"
  shift
  if in_capi_container; then
    bash -c "${script}" fcw_live "$@"
  else
    command -v devcontainer >/dev/null 2>&1 \
      || die "brak 'devcontainer' na hoscie; uruchom skrypt w kontenerze CAPI"
    devcontainer exec --workspace-folder "${CAPI_ROOT_HOST}" \
      bash -c "${script}" fcw_live "$@"
  fi
}

# Tresc dla fcw_container_sh: $1 plik, $2 plik stopu (sciezka w kontenerze).
# tail -F czeka na plik, gdy go jeszcze nie ma, i idzie za nowym plikiem.
fcw_live_stream_script='
f="$1"; stop="$2"
tail -n +1 -F -- "$f" 2>/dev/null &
t=$!
while [ ! -e "$stop" ] && kill -0 "$t" 2>/dev/null; do sleep 0.3; done
kill "$t" 2>/dev/null
wait "$t" 2>/dev/null
exit 0
'

# fcw_live_stream PLIK STOP_REL: strumien PLIKU z kontenera na stdout do
# czasu utworzenia ${FCW_ROOT}/STOP_REL.
fcw_live_stream() {
  fcw_container_sh "${fcw_live_stream_script}" "$1" \
    "${FCW_IN_CONTAINER}/$2"
}
