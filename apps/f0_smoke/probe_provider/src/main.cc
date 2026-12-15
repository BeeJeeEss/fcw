// Copyright 2026 Borys Strzeboński, Konrad Sawina
//
// F0-06: f0_probe_provider. Oferuje F0ProbeService (stan F0Group.Probe).
//
// REQ-13: co 200 ms wysyla event `value_f64` (double) z cyklicznej listy
// wartosci granicznych i loguje 64 bity kazdej wartosci.
// DEC-12 (c) / REQ-24: field `warning` (notifier + getter, bez settera):
//   a. OfferService() bez wczesniejszego Update() -> oczekiwany blad
//      kFieldValueIsNotValid; potem Update(level 0) i OfferService() -> OK,
//   b. kolejne Update(level 1..kLastLevel) co 1 s,
//   c. potem juz bez Update: spozniony subskrybent musi dostac level
//      kLastLevel tylko z mechanizmu wartosci poczatkowej,
//   d. Get() po stronie proxy obsluguje CAPI z ostatniej wartosci
//      (skeleton/field.h:1030), bez RegisterGetHandler.
//
// Wzorzec przeplywu jak provider/src/main.cc. Bez rzucania i lapania
// wyjatkow w naszym kodzie: kazdy ara::core::Result jest sprawdzany jawnie.
//
// Z argumentem --latency (stany F0Group.LatencyHandler i LatencyPoll) ten sam
// proces jest nadawca pomiaru F1-01: latency_provider.cc.

#include <signal.h>

#include <atomic>
#include <cfloat>
#include <chrono>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <limits>
#include <string>
#include <thread>
#include <utility>

#include "ara/com/com_error_domain.h"
#include "ara/core/initialization.h"
#include "ara/core/instance_specifier.h"
#include "ara/exec/execution_client.h"
#include "ara/log/logger.h"
#include "fcw/f0/f0probeservice_skeleton.h"
#include "probe_provider/src/latency_provider.h"

namespace {

constexpr char kInstanceSpec[] = "f0_probe_provider/probe_provider/probe_PPort";
constexpr char kLatencyArgument[] = "--latency";
constexpr std::chrono::milliseconds kSendPeriod{200};
// Co ile cykli wysylki robimy Update fieldu (5 * 200 ms = 1 s).
constexpr std::uint32_t kUpdateEveryCycles = 5U;
// Ostatni poziom wysylany przez Update; potem field sie nie zmienia.
constexpr std::uint32_t kLastLevel = 4U;

std::atomic_bool g_continue_execution{true};

void SigTermHandler(int signal_number) {
  if (signal_number == SIGTERM) {
    g_continue_execution = false;
  }
}

bool RegisterSigTermHandler() {
  struct sigaction action{};
  action.sa_handler = SigTermHandler;
  action.sa_flags = 0;
  sigemptyset(&action.sa_mask);
  return sigaction(SIGTERM, &action, nullptr) == 0;
}

using ProbeSkeleton = fcw::f0::skeleton::F0ProbeServiceSkeleton;
using WarningType = fcw::f0::F0WarningType;

std::uint64_t DoubleBits(double value) {
  std::uint64_t bits = 0U;
  static_assert(sizeof(bits) == sizeof(value), "double must be 64-bit");
  std::memcpy(&bits, &value, sizeof(bits));
  return bits;
}

double DoubleFromBits(std::uint64_t bits) {
  double value = 0.0;
  std::memcpy(&value, &bits, sizeof(value));
  return value;
}

// ara::log nie ma publicznego LogHex64 (tylko LogHex8/16/32 w dlt_logger.h),
// wiec formatujemy recznie: "0x" + 16 cyfr hex.
std::string ToHex64(std::uint64_t bits) {
  constexpr char kDigits[] = "0123456789abcdef";
  std::string text = "0x";
  for (int shift = 60; shift >= 0; shift -= 4) {
    text.push_back(kDigits[(bits >> shift) & 0xFU]);
  }
  return text;
}

// Lista wartosci z F0-06 (REQ-13). NaN z payloadem budujemy z bitow.
constexpr std::size_t kProbeCount = 11U;
double ProbeValue(std::size_t index) {
  switch (index) {
    case 0U:
      return 0.0;
    case 1U:
      return -0.0;
    case 2U:
      return 1.5;
    case 3U:
      return -123.25;
    case 4U:
      return DBL_MAX;
    case 5U:
      return DBL_MIN;
    case 6U:
      return std::numeric_limits<double>::denorm_min();
    case 7U:
      return std::numeric_limits<double>::infinity();
    case 8U:
      return -std::numeric_limits<double>::infinity();
    case 9U:
      return std::numeric_limits<double>::quiet_NaN();
    default:
      return DoubleFromBits(0x7FF8000000000ABCULL);
  }
}

std::uint64_t SteadyNowNs() {
  return static_cast<std::uint64_t>(
      std::chrono::duration_cast<std::chrono::nanoseconds>(
          std::chrono::steady_clock::now().time_since_epoch())
          .count());
}

void UpdateWarning(ara::log::Logger& logger, ProbeSkeleton& skeleton,
                   std::uint32_t level) {
  WarningType warning{};
  warning.level = level;
  warning.source_timestamp_ns = SteadyNowNs();
  // Result<void> Update(FieldType const&) noexcept: skeleton/field.h:658;
  // zapis wartosci wewnetrznej :736, wysylka :738.
  auto update_result = skeleton.warning.Update(warning);
  if (update_result) {
    logger.LogInfo() << "F0 probe provider field update level=" << level;
  } else {
    logger.LogWarn() << "F0 probe provider field update level=" << level
                     << "returned error:" << update_result.Error();
  }
}

// Zwraca kod wyjscia procesu.
int RunProvider(ara::log::Logger& logger, bool latency) {
  // InstanceSpecifier::Create: core-types/.../instance_specifier.h:105
  auto spec_result = ara::core::InstanceSpecifier::Create(kInstanceSpec);
  if (!spec_result) {
    logger.LogError() << "F0 probe provider: invalid instance specifier: "
                      << spec_result.Error();
    return EXIT_FAILURE;
  }

  if (latency) {
    return RunLatencyProvider(logger, spec_result.Value(),
                              g_continue_execution);
  }

  // Skeleton::Create noexcept: com/.../internal/skeleton/skeleton.h:348
  auto skeleton_result = ProbeSkeleton::Create(spec_result.Value());
  if (!skeleton_result) {
    logger.LogError() << "F0 probe provider: skeleton create failed: "
                      << skeleton_result.Error();
    return EXIT_FAILURE;
  }
  ProbeSkeleton skeleton = std::move(skeleton_result).Value();

  // DEC-12 (c) punkt a, czesc 1: OfferService() bez Update().
  // Wygenerowany OfferService wola warning.EnsureAvailable()
  // (ara-gen templates/service/skeleton_service_h.j2:110-121), ktore przy
  // notifierze bez wartosci zwraca kFieldValueIsNotValid
  // (skeleton/field.h:958-977).
  auto early_offer = skeleton.OfferService();
  if (early_offer) {
    logger.LogWarn() << "F0 probe provider early offer without Update: OK"
                     << "(unexpected)";
    skeleton.StopOfferService();
  } else {
    bool expected =
        early_offer.Error() == ara::com::ComErrc::kFieldValueIsNotValid;
    logger.LogInfo() << "F0 probe provider early offer without Update error:"
                     << early_offer.Error() << "is_kFieldValueIsNotValid="
                     << (expected ? "yes" : "no");
  }

  // Punkt a, czesc 2: Update(wartosc poczatkowa) przed OfferService().
  UpdateWarning(logger, skeleton, 0U);
  auto offer_result = skeleton.OfferService();
  if (!offer_result) {
    logger.LogError() << "F0 probe provider: OfferService after Update failed:"
                      << offer_result.Error();
    return EXIT_FAILURE;
  }
  logger.LogInfo() << "F0 probe provider offer after Update: OK";

  // ExecutionClient::ReportExecutionState: execution_client.h:75,109,173
  auto report_result = ara::exec::ExecutionClient{}.ReportExecutionState(
      ara::exec::ExecutionState::kRunning);
  if (!report_result) {
    logger.LogError() << "F0 probe provider: ReportExecutionState failed: "
                      << report_result.Error();
    skeleton.StopOfferService();
    return EXIT_FAILURE;
  }
  logger.LogInfo() << "F0 probe provider: ReportExecutionState kRunning";

  std::uint32_t cycle = 0U;
  std::uint32_t level = 0U;
  while (g_continue_execution) {
    std::size_t index = cycle % kProbeCount;
    double value = ProbeValue(index);
    // Result<void> Send(SampleType const&) noexcept: skeleton/event.h:342
    auto send_result = skeleton.value_f64.Send(value);
    if (send_result) {
      logger.LogInfo() << "F0 probe provider sent f64 idx="
                       << static_cast<std::uint32_t>(index)
                       << "bits=" << ToHex64(DoubleBits(value));
    } else {
      logger.LogWarn() << "F0 probe provider: Send failed idx="
                       << static_cast<std::uint32_t>(index) << ":"
                       << send_result.Error();
    }
    ++cycle;
    if (level < kLastLevel && (cycle % kUpdateEveryCycles) == 0U) {
      ++level;
      UpdateWarning(logger, skeleton, level);
      if (level == kLastLevel) {
        logger.LogInfo() << "F0 probe provider field updates done, final"
                         << "level=" << level;
      }
    }
    std::this_thread::sleep_for(kSendPeriod);
  }

  // void StopOfferService() noexcept: skeleton/skeleton.h:432
  skeleton.StopOfferService();
  logger.LogInfo() << "F0 probe provider: stopped after SIGTERM";
  return EXIT_SUCCESS;
}

}  // namespace

int main(int argc, char* argv[]) {
  bool latency = false;
  for (int i = 1; i < argc; ++i) {
    if (std::strcmp(argv[i], kLatencyArgument) == 0) {
      latency = true;
    }
  }

  // Initialize(): core/src/core/include/ara/core/initialization.h:67
  if (!ara::core::Initialize()) {
    return EXIT_FAILURE;
  }
  // CreateLogger: log/src/log_lib/include/ara/log/logger_api.h:88
  ara::log::Logger& logger = ara::log::CreateLogger("#COM", "f0-probe-provider",
                                                    ara::log::LogLevel::kInfo);

  if (!RegisterSigTermHandler()) {
    logger.LogError() << "F0 probe provider: unable to register SIGTERM";
    static_cast<void>(ara::core::Deinitialize());
    return EXIT_FAILURE;
  }

  int exit_code = RunProvider(logger, latency);

  // Deinitialize(): initialization.h:165
  if (!ara::core::Deinitialize()) {
    return EXIT_FAILURE;
  }
  return exit_code;
}
