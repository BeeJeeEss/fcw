# Copyright 2026 Borys Strzeboński, Konrad Sawina
"""F2-16 (M-060): dopisuje do listy Recover FcwSM powrot do Initial i Sleep.

Uzycie: python3 -I fcw_sm_patch.py STATE_MACHINE_JSON [--sleep S] [--early-start]
  --sleep S       Sleep S sekund przed SetFunctionGroupState (odstep miedzy
                  probami wznowienia; z ARXML Sleep ma 0 s, DEFAULT_SLEEP_TIME_S
                  w sm/src/utils/include/ara/sm/define.h:64)
  --early-start   StartStateMachine w tej samej grupie co SetFunctionGroupState
                  (przed Sync). Nieudane wznowienie nie zostawia wtedy FcwSM
                  w Recover z bledem (SM odrzucalby kolejne awarie z tym samym
                  executionError). fcw_deploy.sh uzywa --sleep 1 --early-start.

ara-gen przepisuje z ARXML tylko `type` i dane SetFunctionGroupState
(isoft/ara-gen/generator/parser/state_builder.py), wiec pozycji
CtrlAgentStateMachine z polami startStateMachineFQN i initialState
(sm/sm/src/smd/src/config/state_machine_config.cpp, typ CtrlAgentStateMachine)
nie da sie opisac w ARXML. Skrypt zmienia wdrozony manifest, nie zrodla CAPI.
Jest powtarzalny: usuwa stare pozycje CtrlAgentStateMachine i Sleep z tej
listy i dopisuje je od nowa. Kod 1, gdy nie ma listy Recover albo jej ksztalt jest inny.
"""

import argparse
import json
import os
import sys

LIST_SUFFIX = "/FcwSM_Recover_ActionItemList"
SM_SUFFIX = "/FcwSM"
INITIAL_STATE = "Initial"


def fail(msg):
    sys.stderr.write("[fcw_sm_patch] BLAD: %s\n" % msg)
    sys.exit(1)


def main():
    parser = argparse.ArgumentParser(add_help=True)
    parser.add_argument("path")
    parser.add_argument("--sleep", type=float, default=0.0)
    parser.add_argument("--early-start", action="store_true")
    args = parser.parse_args()
    if not 0.0 <= args.sleep <= 60.0:
        fail("--sleep poza zakresem 0..60 s")
    path = args.path
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError) as e:
        fail("nie moge wczytac %s: %s" % (path, e))
    lists = [a for a in data.get("actionItemLists", [])
             if str(a.get("fqn", "")).endswith(LIST_SUFFIX)]
    if len(lists) != 1:
        fail("w %s jest %d list %s (oczekiwana 1)"
             % (path, len(lists), LIST_SUFFIX))
    recover = lists[0]
    sm_fqn = recover.get("affectedState", {}).get("stateMachineFQN", "")
    if not sm_fqn.endswith(SM_SUFFIX):
        fail("lista Recover nalezy do %r, nie do FcwSM" % sm_fqn)
    items = [i for i in recover.get("actionItems", [])
             if i.get("type") not in ("CtrlAgentStateMachine", "Sleep")]
    types = [i.get("type") for i in items]
    if types != ["SetFunctionGroupState", "Sync"]:
        fail("lista Recover ma pozycje %s, oczekiwane SetFunctionGroupState, "
             "Sync" % types)
    start = {"type": "CtrlAgentStateMachine",
             "startStateMachineFQN": sm_fqn,
             "initialState": INITIAL_STATE}
    if args.early_start:
        items.insert(1, start)
    else:
        items.append(start)
    if args.sleep > 0.0:
        items.insert(0, {"type": "Sleep", "sleepTime": args.sleep})
    recover["actionItems"] = items
    tmp = path + ".fcw_tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=4)
        f.write("\n")
    os.replace(tmp, path)
    names = ["StartStateMachine %s.%s" % (sm_fqn, INITIAL_STATE)
             if i is start else i["type"] if i["type"] != "Sleep"
             else "Sleep %g s" % i["sleepTime"] for i in items]
    print("[fcw_sm_patch] %s: Recover -> %s" % (path, ", ".join(names)))


if __name__ == "__main__":
    main()
