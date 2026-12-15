# Definicje agentów

Kopie profili (promptów systemowych) agentów zespołu FCW w OpenBot, stan na 2026-12-15. Źródło prawdy: ustawienia agentów w OpenBot; przy zmianie profilu Orkiestrator aktualizuje kopię.

| Agent | Plik | Model | Katalogi (pisze tylko tu) |
|---|---|---|---|
| Orkiestrator | orkiestrator.md | claude-opus-5-5 | AGENTS.md, docs/status.md, docs/decisions.md, docs/learning.md, docs/ai/, .claude/skills/ (poza capi-integration) |
| Architekt | architekt.md | claude-opus-5-5 | docs/requirements.md, docs/architecture.md, model/ |
| Integrator CAPI | integrator_capi.md | claude-opus-5-5 | config/, manifesty, scripts/, .claude/skills/capi-integration/, apps/f0_smoke/ (tylko F0) |
| Developer C++ – Provider | developer_provider.md | gpt-6.3-astra | apps/radar_provider/ |
| Developer C++ – Consumer | developer_consumer.md | gpt-6.3-astra | apps/fcw_consumer/, libs/fcw_core/ |
| Data engineer | data_engineer.md | gpt-6.2-sol | tools/scenario_gen/, data/scenarios/ |
| Tester | tester.md | gpt-6.2-sol | tests/, docs/test-traceability.md |
| Build & Quality | build_quality.md | claude-opus-5-5 | CMakeLists.txt, cmake/, CMakePresets.json, .clang-format, .clang-tidy, CPPLINT.cfg, reports/ (poza audit.md) |
| Audytor | audytor.md | grok-4.7 | reports/audit.md |
