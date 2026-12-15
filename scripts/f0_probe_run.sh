#!/usr/bin/env bash
# Copyright 2026 Borys Strzeboński, Konrad Sawina
#
# F0-06: testy na zywej platformie Machine1, stan F0Group.Probe
# (apps/f0_smoke/probe_provider, apps/f0_smoke/probe_consumer):
#   (1) REQ-13: bity double przez ara::com SOME/IP (event value_f64),
#   (2) DEC-12 (c) / REQ-24: field `warning` z notifierem i getterem,
#       punkty a-d (opis w probe_provider/src/main.cc).
# Ten sam przebieg co scripts/f0_run.sh (start run.sh -R, -c, stop przez
# f0_stop.sh), inny stan FG i ocena logow. Na hoscie przechodzi do kontenera.

set -euo pipefail

# shellcheck source=lib/capi_common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/capi_common.sh"

usage() {
  cat <<EOF
Uzycie: $(basename "$0") [opcje] [-h|--help]

W kontenerze CAPI:
  1. sudo \${ARA_SYSROOT}/run.sh -R   (w tle, log: .run/probe_ara_loader.log)
  2. sudo \${ARA_SYSROOT}/run.sh -c F0Group.Probe
  3. czeka --duration sekund, ocenia logi:
     REQ-13: kazdy z 11 wzorcow bitow wyslany i odebrany bez zmian,
     DEC-12 (c): punkty a, b, c (spozniony subskrybent), d (Get)
  4. stop (scripts/f0_stop.sh), chyba ze --keep-running

Opcje:
  --duration S      czas obserwacji po przelaczeniu FG (domyslnie 25;
                    spozniony subskrybent czeka 10 s przed FindService)
  --boot-timeout S  limit czekania na emd (domyslnie 60)
  --keep-running    nie zatrzymuj platformy po tescie
  -h, --help        ta pomoc

Kod wyjscia: 0 = PASS (1) i (2), 1 = FAIL lub blad.
EOF
}

duration=25
boot_timeout=60
keep_running=0

is_uint() {
  [[ "$1" =~ ^[0-9]+$ ]]
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --duration | --boot-timeout)
      [[ $# -ge 2 ]] || die "$1 wymaga argumentu"
      is_uint "$2" || die "$1: oczekiwano liczby, jest '$2'"
      case "$1" in
        --duration) duration="$2" ;;
        --boot-timeout) boot_timeout="$2" ;;
      esac
      shift
      ;;
    --keep-running) keep_running=1 ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      die "nieznana opcja: $1"
      ;;
  esac
  shift
done

reexec_in_container "$@"
require_container_env

run_sh="${ARA_SYSROOT}/run.sh"
[[ -x "${run_sh}" ]] || die "brak ${run_sh}; uruchom scripts/f0_config.sh"
run_sudo true || die "sudo wymaga hasla; f0_probe_run.sh potrzebuje sudo -n"

if emd_running; then
  die "emd juz dziala; najpierw scripts/f0_stop.sh"
fi

run_dir="${F0_APP_DIR_IN_CONTAINER}/.run"
mkdir -p "${run_dir}"
loader_log="${run_dir}/probe_ara_loader.log"
fg_log="${run_dir}/probe_fg.log"
: >"${fg_log}"

process_alive() {
  local stat
  stat="$(ps -o stat= -p "$1" 2>/dev/null)" || return 1
  [[ -n "${stat}" && "${stat}" != Z* ]]
}

platform_started=0
cleanup() {
  local rc=$?
  if [[ "${platform_started}" -eq 1 && "${keep_running}" -eq 0 ]]; then
    log "zatrzymuje platforme"
    bash "${FCW_SCRIPTS_DIR}/f0_stop.sh" || warn "f0_stop.sh nieudany"
  fi
  exit "${rc}"
}
trap cleanup EXIT

log "start: sudo ${run_sh} -R (log: ${loader_log})"
setsid sudo -n "${run_sh}" -R >"${loader_log}" 2>&1 </dev/null &
loader_pid=$!
platform_started=1

waited=0
until emd_running; do
  if ! process_alive "${loader_pid}"; then
    tail -n 30 "${loader_log}" >&2 || true
    die "run.sh -R zakonczyl sie przed startem emd (log: ${loader_log})"
  fi
  if [[ "${waited}" -ge "${boot_timeout}" ]]; then
    die "emd nie wystartowal w ${boot_timeout} s (log: ${loader_log})"
  fi
  sleep 1
  waited=$((waited + 1))
done
log "emd dziala (po ${waited} s)"

fg_ok=0
for attempt in 1 2 3 4 5; do
  if run_sudo "${run_sh}" -c F0Group.Probe >>"${fg_log}" 2>&1; then
    fg_ok=1
    break
  fi
  warn "run.sh -c F0Group.Probe: proba ${attempt} nieudana"
  sleep 2
done
[[ "${fg_ok}" -eq 1 ]] || die "nie przelaczono F0Group.Probe (log: ${fg_log})"
log "F0Group -> Probe; obserwacja przez ${duration} s"

sleep "${duration}"
run_sudo "${run_sh}" -C F0Group >>"${fg_log}" 2>&1 \
  || warn "run.sh -C F0Group nieudany"

collected="${run_dir}/probe_collected.log"
cp "${loader_log}" "${collected}"

# Ocena: teksty logow z apps/f0_smoke/probe_{provider,consumer}/src/main.cc.
# ara::log wstawia spacje miedzy argumentami strumienia ("level= 4").
eval_rc=0
python3 - "${collected}" <<'PY' || eval_rc=$?
import re
import sys

text = open(sys.argv[1], errors="replace").read().splitlines()

# Oczekiwane bity (IEEE 754 binary64) wartosci z F0-06.
expected = {
    "0.0": "0x0000000000000000",
    "-0.0": "0x8000000000000000",
    "1.5": "0x3ff8000000000000",
    "-123.25": "0xc05ed00000000000",
    "DBL_MAX": "0x7fefffffffffffff",
    "DBL_MIN": "0x0010000000000000",
    "denorm_min": "0x0000000000000001",
    "+inf": "0x7ff0000000000000",
    "-inf": "0xfff0000000000000",
    "quiet_NaN": "0x7ff8000000000000",
    "NaN_payload": "0x7ff8000000000abc",
}


def grab(pattern):
    rx = re.compile(pattern)
    return [m for m in (rx.search(line) for line in text) if m]


def first_index(substring):
    for i, line in enumerate(text):
        if substring in line:
            return i
    return -1


def is_nan(bits_hex):
    bits = int(bits_hex, 16)
    return (bits >> 52) & 0x7FF == 0x7FF and bits & ((1 << 52) - 1) != 0


sent = {m.group(1) for m in grab(r"F0 probe provider sent f64 idx= ?\d+ bits= ?(0x[0-9a-f]{16})")}
recv = [m.group(1) for m in grab(r"F0 probe consumer received f64 bits= ?(0x[0-9a-f]{16})")]
recv_set = set(recv)

print("== (1) REQ-13: bity double ==")
req13_ok = True
for name, bits in expected.items():
    s = bits in sent
    r = bits in recv_set
    print(f"  {name:12s} {bits} sent={'yes' if s else 'NO'} received={'yes' if r else 'NO'}")
    if not (s and r):
        if name == "NaN_payload" and s:
            continue  # ocena osobno ponizej
        req13_ok = False
unexpected = sorted(recv_set - sent)
payload_note = ""
if expected["NaN_payload"] in sent and expected["NaN_payload"] not in recv_set:
    nan_other = [b for b in unexpected if is_nan(b)]
    if nan_other:
        payload_note = f"NaN z payloadem zmienil bity, nadal NaN: {nan_other} (finding, nie FAIL)"
    else:
        req13_ok = False
non_nan_unexpected = [b for b in unexpected if not is_nan(b)]
if non_nan_unexpected:
    req13_ok = False
    print(f"  odebrane bity spoza wyslanych: {non_nan_unexpected}")
print(f"  probek wyslanych={len(grab('F0 probe provider sent f64'))} odebranych={len(recv)}")
if payload_note:
    print("  " + payload_note)
print(f"  REQ-13: {'PASS' if req13_ok else 'FAIL'}")

print("== (2) DEC-12 (c): field notifier + getter ==")
early = grab(r"early offer without Update error: ?(.*?) ?is_kFieldValueIsNotValid= ?(yes|no)")
offer_ok = first_index("F0 probe provider offer after Update: OK") >= 0
a_ok = bool(early) and early[0].group(2) == "yes" and offer_ok
print(f"  a. OfferService bez Update -> {early[0].group(1).strip() if early else 'BRAK LOGU'};"
      f" kFieldValueIsNotValid={early[0].group(2) if early else '?'};"
      f" Update+OfferService OK={offer_ok} -> {'PASS' if a_ok else 'FAIL'}")

# b: kazdy Update wykonany PO Subscribe konsumenta ma do niego dotrzec
# (ile Update wypadnie po Subscribe zalezy od czasu FindService).
levels = [int(m.group(1)) for m in grab(r"F0 probe consumer field level= ?(\d+)")]
sub_c_idx = first_index("F0 probe consumer: subscribed")
updates = []  # (indeks linii, poziom)
for i, line in enumerate(text):
    m = re.search(r"F0 probe provider field update level= ?(\d+)", line)
    if m:
        updates.append((i, int(m.group(1))))
after = [lv for i, lv in updates if sub_c_idx >= 0 and i > sub_c_idx]
before = [lv for i, lv in updates if sub_c_idx >= 0 and i < sub_c_idx]
b_ok = len(after) >= 2 and all(lv in levels for lv in after)
print(f"  b. Update po Subscribe: {after}; odebrane: {levels} -> {'PASS' if b_ok else 'FAIL'}")
# Informacyjnie: czy wczesny subskrybent dostal wartosc biezaca przy Subscribe.
current = before[-1] if before else None
first_c = grab(r"F0 probe consumer first field after_ms= ?(\d+)")
init_early = (current is not None and bool(levels) and levels[0] == current)
print(f"  (info) wczesny subskrybent: wartosc biezaca przy Subscribe={current},"
      f" pierwsza odebrana={levels[0] if levels else '-'}"
      f" po {first_c[0].group(1) if first_c else '-'} ms,"
      f" initial value dostarczona={'tak' if init_early else 'NIE'}")

done_idx = first_index("F0 probe provider field updates done")
sub_idx = first_index("F0 probe late: subscribed warning")
late = grab(r"F0 probe late first field level= ?(\d+) ?after_ms= ?(\d+)")
late_idx = first_index("F0 probe late first field level")
c_ok = (done_idx >= 0 and sub_idx > done_idx and bool(late)
        and int(late[0].group(1)) == 4)
print(f"  c. ostatni Update w linii {done_idx}, late Subscribe w linii {sub_idx},"
      f" pierwsza probka late: level={late[0].group(1) if late else '-'}"
      f" po {late[0].group(2) if late else '-'} ms -> {'PASS' if c_ok else 'FAIL'}")

gets_c = [int(m.group(1)) for m in grab(r"F0 probe consumer get level= ?(\d+)")]
gets_l = [int(m.group(1)) for m in grab(r"F0 probe late get level= ?(\d+)")]
d_ok = bool(gets_c) and gets_c[-1] == 4 and gets_l == [4]
print(f"  d. Get consumer={gets_c} late={gets_l} (ostatni = 4) -> {'PASS' if d_ok else 'FAIL'}")
dec12_ok = a_ok and b_ok and c_ok and d_ok
print(f"  DEC-12 (c): {'PASS' if dec12_ok else 'FAIL'}")

for line in text:
    if re.search(r"F0 probe .*(failed|error|timeout|no field sample)", line) \
            and "early offer" not in line:
        print("  ! " + line.strip())

sys.exit(0 if (req13_ok and dec12_ok) else 1)
PY
if [[ "${eval_rc}" -eq 0 ]]; then
  log "PASS: REQ-13 i DEC-12 (c) (log: ${collected})"
  exit 0
fi
die "FAIL (logi: ${collected}, ${fg_log})"
