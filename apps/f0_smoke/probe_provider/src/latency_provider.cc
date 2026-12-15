// Copyright 2026 Borys Strzeboński, Konrad Sawina
//
// F1-01: nadawca pomiaru opoznienia SOME/IP. Opis w latency_provider.h.
// Pomiary trzymamy w pamieci i zapisujemy do CSV dopiero po ostatniej
// wysylce, zeby nasze logowanie nie zmienialo wyniku.

#include "probe_provider/src/latency_provider.h"

#include <chrono>
#include <cstdint>
#include <cstdlib>
#include <fstream>
#include <thread>
#include <utility>
#include <vector>

#include "ara/exec/execution_client.h"
#include "fcw/f0/f0probeservice_skeleton.h"
#include "probe_common/latency_common.h"

namespace {

using ProbeSkeleton = fcw::f0::skeleton::F0ProbeServiceSkeleton;
using WarningType = fcw::f0::F0WarningType;

// Czas na FindService i Subscribe konsumenta przed pierwsza probka.
constexpr std::chrono::seconds kSettleTime{8};
constexpr std::chrono::milliseconds kIdlePeriod{100};
// Przerwa przed seria Update() z ta sama wartoscia.
constexpr std::chrono::seconds kRepeatPause{1};

struct SentSample {
  char const* kind;
  std::uint32_t seq;
  std::uint64_t source_ns;     // tuz przed Update()/Send(), jedzie w probce
  std::uint64_t call_done_ns;  // po powrocie z Update()/Send()
  bool ok;
};

bool WriteCsv(std::vector<SentSample> const& samples) {
  std::ofstream out(fcw_latency::kProviderCsv, std::ios::trunc);
  fcw_latency::WriteClockHeader(out);
  out << "kind,seq,source_ns,call_done_ns,ok\n";
  for (SentSample const& sample : samples) {
    out << sample.kind << ',' << sample.seq << ',' << sample.source_ns << ','
        << sample.call_done_ns << ',' << (sample.ok ? 1 : 0) << "\n";
  }
  out.close();
  return !out.fail();
}

SentSample SendField(ProbeSkeleton& skeleton, char const* kind,
                     WarningType const& warning) {
  // Result<void> Update(FieldType const&) noexcept: skeleton/field.h:658
  auto result = skeleton.warning.Update(warning);
  return {kind, warning.level, warning.source_timestamp_ns,
          fcw_latency::SteadyNowNs(), result.HasValue()};
}

SentSample SendEvent(ProbeSkeleton& skeleton, std::uint32_t seq) {
  std::uint64_t source_ns = fcw_latency::SteadyNowNs();
  // Result<void> Send(SampleType const&) noexcept: skeleton/event.h:342
  auto result = skeleton.value_f64.Send(fcw_latency::DoubleFromBits(source_ns));
  return {"event", seq, source_ns, fcw_latency::SteadyNowNs(),
          result.HasValue()};
}

// Czeka do SIGTERM albo do podanego czasu. Zwraca false po SIGTERM.
bool WaitFor(std::chrono::milliseconds total,
             std::atomic_bool const& keep_running) {
  auto deadline = std::chrono::steady_clock::now() + total;
  while (keep_running && std::chrono::steady_clock::now() < deadline) {
    std::this_thread::sleep_for(kIdlePeriod);
  }
  return keep_running;
}

void Measure(ara::log::Logger& logger, ProbeSkeleton& skeleton,
             std::atomic_bool const& keep_running) {
  std::vector<SentSample> sent;
  sent.reserve((2U * fcw_latency::kSampleCount) + fcw_latency::kRepeatCount);

  WarningType warning{};
  auto start = std::chrono::steady_clock::now();
  for (std::uint32_t seq = 1U; seq <= fcw_latency::kSampleCount && keep_running;
       ++seq) {
    auto due = start + (seq * fcw_latency::kSendPeriod);
    std::this_thread::sleep_until(due);
    warning.level = seq;
    warning.source_timestamp_ns = fcw_latency::SteadyNowNs();
    sent.push_back(SendField(skeleton, "field", warning));
    std::this_thread::sleep_until(due + fcw_latency::kEventOffset);
    sent.push_back(SendEvent(skeleton, seq));
  }

  // REQ-21: Update() z identyczna wartoscia (ten sam level i czas).
  if (WaitFor(kRepeatPause, keep_running)) {
    for (std::uint32_t i = 1U; i <= fcw_latency::kRepeatCount; ++i) {
      sent.push_back(SendField(skeleton, "repeat", warning));
      logger.LogInfo() << "F1 latency provider unchanged Update n=" << i
                       << "seq=" << warning.level
                       << "source_ns=" << warning.source_timestamp_ns
                       << "ok=" << (sent.back().ok ? "yes" : "no");
      std::this_thread::sleep_for(fcw_latency::kSendPeriod);
    }
  }

  if (WriteCsv(sent)) {
    logger.LogInfo() << "F1 latency provider done, calls="
                     << static_cast<std::uint32_t>(sent.size());
  } else {
    logger.LogError() << "F1 latency provider: cannot write"
                      << fcw_latency::kProviderCsv;
  }
}

}  // namespace

int RunLatencyProvider(ara::log::Logger& logger,
                       ara::core::InstanceSpecifier const& spec,
                       std::atomic_bool const& keep_running) {
  auto skeleton_result = ProbeSkeleton::Create(spec);
  if (!skeleton_result) {
    logger.LogError() << "F1 latency provider: skeleton create failed:"
                      << skeleton_result.Error();
    return EXIT_FAILURE;
  }
  ProbeSkeleton skeleton = std::move(skeleton_result).Value();

  // Wartosc poczatkowa fieldu (level 0 = probka poza pomiarem).
  WarningType initial{};
  initial.source_timestamp_ns = fcw_latency::SteadyNowNs();
  auto update_result = skeleton.warning.Update(initial);
  auto offer_result = skeleton.OfferService();
  if (!update_result || !offer_result) {
    logger.LogError() << "F1 latency provider: initial Update or OfferService"
                      << "failed";
    return EXIT_FAILURE;
  }

  auto report_result = ara::exec::ExecutionClient{}.ReportExecutionState(
      ara::exec::ExecutionState::kRunning);
  if (!report_result) {
    logger.LogError() << "F1 latency provider: ReportExecutionState failed:"
                      << report_result.Error();
    skeleton.StopOfferService();
    return EXIT_FAILURE;
  }
  logger.LogInfo() << "F1 latency provider: offered, waiting for subscriber";

  if (WaitFor(kSettleTime, keep_running)) {
    Measure(logger, skeleton, keep_running);
  }
  while (keep_running) {
    std::this_thread::sleep_for(kIdlePeriod);
  }
  skeleton.StopOfferService();
  logger.LogInfo() << "F1 latency provider: stopped after SIGTERM";
  return EXIT_SUCCESS;
}
