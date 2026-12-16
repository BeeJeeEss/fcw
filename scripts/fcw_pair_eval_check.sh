#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# F2-13: czy ocena (scripts/lib/fcw_pair_eval.py) wykrywa bledy. Bierze log
# przebiegu restart z PASS, robi zepsute kopie i sprawdza, ze kazda daje FAIL:
#   no-recovery  po restarcie Providera brak "Koniec degradacji",
#   exit-code    Consumer konczy sie kodem 1 zamiast 0,
#   empty-log    pusty ara_loader.log.
# Kontrola: niezmieniona kopia ma dac PASS. Dziala na hoscie i w kontenerze.

set -euo pipefail

usage() {
  cat <<EOF
Uzycie: $(basename "$0") RUN_DIR SCENARIUSZ.expected.csv [OUT_DIR]

RUN_DIR: katalog przebiegu --case restart z ara_loader.log (PASS).
OUT_DIR: gdzie zapisac wyniki (domyslnie katalog tymczasowy, usuwany).
Kod wyjscia: 0 = kontrola PASS i kazda zepsuta kopia FAIL, 1 = inaczej.
EOF
}

[[ $# -ge 2 && $# -le 3 ]] || {
  usage >&2
  exit 1
}
run_dir="$1"
expected="$2"
eval_py="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/fcw_pair_eval.py"
[[ -f "${run_dir}/ara_loader.log" ]] || {
  echo "brak ${run_dir}/ara_loader.log" >&2
  exit 1
}

work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT
out="${3:-${work}/out}"
mkdir -p "${out}"

# make_copy NAZWA: katalog z kopia logu do zepsucia.
make_copy() {
  mkdir -p "${work}/$1"
  cp "${run_dir}/ara_loader.log" "${work}/$1/ara_loader.log"
  printf '%s' "${work}/$1"
}

# edit PLIK PYTHON_WYRAZENIE: zamiana tekstu (zmienna t) w miejscu.
edit() {
  python3 -I -c '
import sys
path = sys.argv[1]
with open(path, encoding="utf-8", errors="replace") as f:
    t = f.read()
before = t
t = eval(sys.argv[2], {"re": __import__("re"), "t": t})
if t == before:
    sys.exit("edycja nic nie zmienila")
with open(path, "w", encoding="utf-8") as f:
    f.write(t)
' "$1" "$2"
}

control="$(make_copy control)"

broken_recovery="$(make_copy no-recovery)"
# Zostaje tylko pierwszy powrot (start), kolejne znikaja.
edit "${broken_recovery}/ara_loader.log" \
  '(lambda i: t[:i] + t[i:].replace("Koniec degradacji", "Koniec bez zmian"))(t.index("Koniec degradacji") + 17)'

broken_code="$(make_copy exit-code)"
edit "${broken_code}/ara_loader.log" \
  're.sub(r"(fcw_consumer_process \{ \d+ \} Terminated with exit code \{ )0( \})", r"\g<1>1\g<2>", t)'

broken_empty="$(make_copy empty-log)"
: >"${broken_empty}/ara_loader.log"

fails=0
# check NAZWA KATALOG OCZEKIWANY_KOD
check() {
  local rc=0
  python3 -I "${eval_py}" restart "$2" --expected "${expected}" \
    >"${out}/$1.txt" 2>&1 || rc=$?
  local verdict
  verdict="$(grep -E '^(WYNIK|FAIL)' "${out}/$1.txt" | tail -n 1)"
  if [[ "${rc}" -eq "$3" ]]; then
    echo "OK   $1: kod ${rc} (oczekiwany $3): ${verdict}"
  else
    echo "ZLE  $1: kod ${rc} (oczekiwany $3): ${verdict}"
    fails=$((fails + 1))
  fi
  grep -E '^ +- ' "${out}/$1.txt" | sort | uniq -c | head -n 3 || true
}

check control "${control}" 0
check no-recovery "${broken_recovery}" 1
check exit-code "${broken_code}" 1
check empty-log "${broken_empty}" 1

if [[ "${fails}" -eq 0 ]]; then
  echo "WYNIK: PASS (ocena wykrywa wszystkie zepsute kopie)"
  exit 0
fi
echo "WYNIK: FAIL (${fails} niezgodnych)"
exit 1
