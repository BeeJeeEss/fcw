// Copyright 2026 Borys Strzeboński, Konrad Sawina
//
// F1-01: nadawca pomiaru opoznienia SOME/IP (argument procesu --latency).

#ifndef APPS_F0_SMOKE_PROBE_PROVIDER_SRC_LATENCY_PROVIDER_H_
#define APPS_F0_SMOKE_PROBE_PROVIDER_SRC_LATENCY_PROVIDER_H_

#include <atomic>

#include "ara/core/instance_specifier.h"
#include "ara/log/logger.h"

// Wysyla field `warning` i event `value_f64` po 20 Hz, potem powtarza
// Update() z niezmieniona wartoscia. Konczy po SIGTERM (keep_running ==
// false). Zwraca kod wyjscia procesu.
int RunLatencyProvider(ara::log::Logger& logger,
                       ara::core::InstanceSpecifier const& spec,
                       std::atomic_bool const& keep_running);

#endif  // APPS_F0_SMOKE_PROBE_PROVIDER_SRC_LATENCY_PROVIDER_H_
