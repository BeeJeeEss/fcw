// Copyright 2026 Borys Strzeboński, Konrad Sawina
//
// F1-01: odbiorca pomiaru opoznienia SOME/IP. Dwa warianty odbioru:
// * kHandler (argument --latency-handler): SetReceiveHandler, probka
//   pobierana w handlerze,
// * kPoll (argument --latency-poll): GetNewSamples w petli co 20 ms.

#ifndef APPS_F0_SMOKE_PROBE_CONSUMER_SRC_LATENCY_CONSUMER_H_
#define APPS_F0_SMOKE_PROBE_CONSUMER_SRC_LATENCY_CONSUMER_H_

#include <atomic>

#include "ara/log/logger.h"
#include "fcw/f0/f0probeservice_proxy.h"

enum class LatencyVariant { kHandler, kPoll };

// Zbiera probki do 3 s ciszy po ostatniej, zapisuje CSV i czeka na SIGTERM.
// Zwraca kod wyjscia procesu.
int RunLatencyConsumer(
    ara::log::Logger& logger,
    fcw::f0::proxy::F0ProbeServiceProxy::HandleType const& handle,
    LatencyVariant variant, std::atomic_bool const& keep_running);

#endif  // APPS_F0_SMOKE_PROBE_CONSUMER_SRC_LATENCY_CONSUMER_H_
