// Copyright 2026 Borys Strzeboński, Konrad Sawina
//
// F0-06: f0_probe_consumer. Dwa procesy z tego samego pliku wykonywalnego
// (stan F0Group.Probe, model: f0_probe_consumer_deployment.arxml):
//
// * f0_probe_consumer_process (bez argumentow), tryb "normal":
//   - REQ-13: subskrybuje event `value_f64` (double) i loguje 64 bity
//     kazdej odebranej wartosci,
//   - DEC-12 (c) punkt b: subskrybuje field `warning` i loguje kazda
//     odebrana wartosc; po kazdej wywoluje Get() (punkt d).
// * f0_probe_late_process (argument --late), tryb "late", punkt c:
//   czeka kLateDelay po starcie, dopiero wtedy szuka uslugi i subskrybuje
//   field `warning`. Provider po ok. 4 s przestaje robic Update, wiec
//   probka odebrana zaraz po Subscribe pochodzi z dostarczenia wartosci
//   poczatkowej (initial value) przy subskrypcji. Loguje czas od Subscribe
//   do pierwszej probki i wynik Get().
// * f0_probe_consumer_process z argumentem --latency-handler albo
//   --latency-poll (stany F0Group.LatencyHandler i LatencyPoll): odbiorca
//   pomiaru F1-01, latency_consumer.cc.
//
// Bez rzucania i lapania wyjatkow w naszym kodzie: kazdy ara::core::Result
// jest sprawdzany jawnie.

#include <signal.h>

#include <atomic>
#include <chrono>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <string>
#include <thread>
#include <utility>

#include "ara/com/com_error_domain.h"
#include "ara/core/future.h"
#include "ara/core/initialization.h"
#include "ara/core/instance_specifier.h"
#include "ara/exec/execution_client.h"
#include "ara/log/logger.h"
#include "fcw/f0/f0probeservice_proxy.h"
#include "probe_consumer/src/latency_consumer.h"

namespace {

constexpr char kInstanceSpec[] = "f0_probe_consumer/probe_consumer/probe_RPort";
constexpr char kLateArgument[] = "--late";
constexpr char kLatencyHandlerArgument[] = "--latency-handler";
constexpr char kLatencyPollArgument[] = "--latency-poll";
constexpr std::chrono::milliseconds kFindPeriod{500};
constexpr std::chrono::milliseconds kPollPeriod{20};
constexpr std::chrono::milliseconds kGetTimeout{2000};
// Opoznienie spoznionego subskrybenta. Provider robi ostatni Update ok. 4 s
// po OfferService; 10 s daje zapas na rozne kolejnosci startu procesow.
constexpr std::chrono::seconds kLateDelay{10};
// Ile czekamy na pierwsza probke fieldu po Subscribe w trybie late.
constexpr std::chrono::milliseconds kLateFirstSampleTimeout{5000};
constexpr std::size_t kMaxSampleCount = 20U;

enum class Mode { kNormal, kLate, kLatencyHandler, kLatencyPoll };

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

using ProbeProxy = fcw::f0::proxy::F0ProbeServiceProxy;
using WarningType = fcw::f0::F0WarningType;

std::uint64_t DoubleBits(double value) {
  std::uint64_t bits = 0U;
  static_assert(sizeof(bits) == sizeof(value), "double must be 64-bit");
  std::memcpy(&bits, &value, sizeof(bits));
  return bits;
}

std::string ToHex64(std::uint64_t bits) {
  constexpr char kDigits[] = "0123456789abcdef";
  std::string text = "0x";
  for (int shift = 60; shift >= 0; shift -= 4) {
    text.push_back(kDigits[(bits >> shift) & 0xFU]);
  }
  return text;
}

// Binding nsomeip zwraca kMaxSamplesReached takze przy pustej kolejce
// (nsomeip/proxy/nsomeip_event.h:308-314), to nie jest blad.
template <typename T>
void WarnOnRealError(ara::log::Logger& logger, char const* what,
                     ara::core::Result<T> const& result) {
  if (!result && result.Error() != ara::com::ComErrc::kMaxSamplesReached) {
    logger.LogWarn() << what << "GetNewSamples failed:" << result.Error();
  }
}

// Field Get(): Future<FieldType> (proxy/field.h:762); wait_for i
// GetResult (core-types/include/ara/core/future.h:276,190).
void GetWarning(ara::log::Logger& logger, ProbeProxy& proxy, char const* who) {
  auto future = proxy.warning.Get();
  if (future.wait_for(kGetTimeout) != ara::core::future_status::ready) {
    logger.LogWarn() << who << "get timeout";
    return;
  }
  auto get_result = future.GetResult();
  if (!get_result) {
    logger.LogWarn() << who << "get error:" << get_result.Error();
    return;
  }
  logger.LogInfo() << who << "get level=" << get_result.Value().level;
}

// Tryb normal: value_f64 + field warning do SIGTERM.
int ConsumeNormal(ara::log::Logger& logger,
                  ProbeProxy::HandleType const& handle) {
  // Create: com/.../internal/proxy/proxy.h:311
  auto proxy_result = ProbeProxy::Create(handle);
  if (!proxy_result) {
    logger.LogError() << "F0 probe consumer: proxy create failed:"
                      << proxy_result.Error();
    return EXIT_FAILURE;
  }
  ProbeProxy proxy = std::move(proxy_result).Value();

  // Field Subscribe: proxy/field.h:436; event Subscribe: proxy/event.h:209.
  // Kolejnosc ma znaczenie: przy evencie subskrybowanym przed fieldem
  // initial value fieldu nie przychodzi (F0-06, 2/2 przebiegi); field
  // pierwszy -> wartosc biezaca po ~22 ms (SKILL.md sekcja i).
  auto subscribe_time = std::chrono::steady_clock::now();
  auto field_sub = proxy.warning.Subscribe(kMaxSampleCount);
  auto event_sub = proxy.value_f64.Subscribe(kMaxSampleCount);
  if (!event_sub || !field_sub) {
    logger.LogError() << "F0 probe consumer: Subscribe failed";
    return EXIT_FAILURE;
  }
  logger.LogInfo() << "F0 probe consumer: subscribed warning and value_f64";
  bool got_first_field = false;

  while (g_continue_execution) {
    auto f64_result = proxy.value_f64.GetNewSamples(
        [&logger](ara::com::SamplePtr<double const> sample) {
          logger.LogInfo() << "F0 probe consumer received f64 bits="
                           << ToHex64(DoubleBits(*sample));
        },
        kMaxSampleCount);
    WarnOnRealError(logger, "F0 probe consumer value_f64:", f64_result);

    bool field_changed = false;
    // Field GetNewSamples: proxy/field.h:658
    auto field_result = proxy.warning.GetNewSamples(
        [&logger, &field_changed, &got_first_field,
         subscribe_time](ara::com::SamplePtr<WarningType const> sample) {
          logger.LogInfo() << "F0 probe consumer field level=" << sample->level;
          if (!got_first_field) {
            auto elapsed =
                std::chrono::duration_cast<std::chrono::milliseconds>(
                    std::chrono::steady_clock::now() - subscribe_time);
            logger.LogInfo() << "F0 probe consumer first field after_ms="
                             << static_cast<std::int64_t>(elapsed.count());
            got_first_field = true;
          }
          field_changed = true;
        },
        kMaxSampleCount);
    WarnOnRealError(logger, "F0 probe consumer warning:", field_result);
    if (field_changed) {
      GetWarning(logger, proxy, "F0 probe consumer");
    }
    std::this_thread::sleep_for(kPollPeriod);
  }

  proxy.value_f64.Unsubscribe();
  proxy.warning.Unsubscribe();
  logger.LogInfo() << "F0 probe consumer: stopped after SIGTERM";
  return EXIT_SUCCESS;
}

// Tryb late: pierwsza probka fieldu po spoznionej subskrypcji, potem Get.
int ConsumeLate(ara::log::Logger& logger,
                ProbeProxy::HandleType const& handle) {
  auto proxy_result = ProbeProxy::Create(handle);
  if (!proxy_result) {
    logger.LogError() << "F0 probe late: proxy create failed:"
                      << proxy_result.Error();
    return EXIT_FAILURE;
  }
  ProbeProxy proxy = std::move(proxy_result).Value();

  auto subscribe_time = std::chrono::steady_clock::now();
  auto field_sub = proxy.warning.Subscribe(kMaxSampleCount);
  if (!field_sub) {
    logger.LogError() << "F0 probe late: Subscribe failed:"
                      << field_sub.Error();
    return EXIT_FAILURE;
  }
  logger.LogInfo() << "F0 probe late: subscribed warning";

  bool got_first = false;
  while (g_continue_execution) {
    auto field_result = proxy.warning.GetNewSamples(
        [&logger, &got_first,
         subscribe_time](ara::com::SamplePtr<WarningType const> sample) {
          auto elapsed = std::chrono::duration_cast<std::chrono::milliseconds>(
              std::chrono::steady_clock::now() - subscribe_time);
          if (!got_first) {
            logger.LogInfo()
                << "F0 probe late first field level=" << sample->level
                << "after_ms=" << static_cast<std::int64_t>(elapsed.count());
            got_first = true;
          } else {
            logger.LogInfo() << "F0 probe late field level=" << sample->level;
          }
        },
        kMaxSampleCount);
    WarnOnRealError(logger, "F0 probe late warning:", field_result);
    if (got_first) {
      break;
    }
    if (std::chrono::steady_clock::now() - subscribe_time >
        kLateFirstSampleTimeout) {
      logger.LogWarn() << "F0 probe late: no field sample within"
                       << static_cast<std::int64_t>(
                              kLateFirstSampleTimeout.count())
                       << "ms after Subscribe";
      break;
    }
    std::this_thread::sleep_for(kPollPeriod);
  }

  if (g_continue_execution) {
    GetWarning(logger, proxy, "F0 probe late");
  }
  // Czekamy na SIGTERM, zeby proces nie konczyl sie sam w stanie Probe.
  while (g_continue_execution) {
    std::this_thread::sleep_for(kFindPeriod);
  }
  proxy.warning.Unsubscribe();
  logger.LogInfo() << "F0 probe late: stopped after SIGTERM";
  return EXIT_SUCCESS;
}

bool SleepUnlessStopped(std::chrono::milliseconds total) {
  auto deadline = std::chrono::steady_clock::now() + total;
  while (g_continue_execution && std::chrono::steady_clock::now() < deadline) {
    std::this_thread::sleep_for(kPollPeriod);
  }
  return g_continue_execution;
}

int Consume(ara::log::Logger& logger, ProbeProxy::HandleType const& handle,
            Mode mode) {
  switch (mode) {
    case Mode::kLate:
      return ConsumeLate(logger, handle);
    case Mode::kLatencyHandler:
      return RunLatencyConsumer(logger, handle, LatencyVariant::kHandler,
                                g_continue_execution);
    case Mode::kLatencyPoll:
      return RunLatencyConsumer(logger, handle, LatencyVariant::kPoll,
                                g_continue_execution);
    case Mode::kNormal:
      break;
  }
  return ConsumeNormal(logger, handle);
}

int RunConsumer(ara::log::Logger& logger, Mode mode) {
  bool late = mode == Mode::kLate;
  char const* who = late ? "F0 probe late:" : "F0 probe consumer:";
  auto spec_result = ara::core::InstanceSpecifier::Create(kInstanceSpec);
  if (!spec_result) {
    logger.LogError() << who
                      << "invalid instance specifier:" << spec_result.Error();
    return EXIT_FAILURE;
  }

  auto report_result = ara::exec::ExecutionClient{}.ReportExecutionState(
      ara::exec::ExecutionState::kRunning);
  if (!report_result) {
    logger.LogError() << who << "ReportExecutionState failed:"
                      << report_result.Error();
    return EXIT_FAILURE;
  }
  logger.LogInfo() << who << "ReportExecutionState kRunning";

  if (late) {
    logger.LogInfo() << who << "waiting before FindService, s="
                     << static_cast<std::int64_t>(kLateDelay.count());
    if (!SleepUnlessStopped(kLateDelay)) {
      logger.LogInfo() << who << "stopped during delay";
      return EXIT_SUCCESS;
    }
  }

  // FindService(InstanceSpecifier const&): proxy/proxy.h:379
  while (g_continue_execution) {
    auto find_result = ProbeProxy::FindService(spec_result.Value());
    if (!find_result) {
      logger.LogWarn() << who << "FindService failed:" << find_result.Error();
    } else if (!find_result.Value().empty()) {
      logger.LogInfo() << who << "found service";
      return Consume(logger, find_result.Value().front(), mode);
    }
    std::this_thread::sleep_for(kFindPeriod);
  }
  logger.LogInfo() << who << "stopped before service was found";
  return EXIT_SUCCESS;
}

}  // namespace

int main(int argc, char* argv[]) {
  Mode mode = Mode::kNormal;
  for (int i = 1; i < argc; ++i) {
    if (std::strcmp(argv[i], kLateArgument) == 0) {
      mode = Mode::kLate;
    } else if (std::strcmp(argv[i], kLatencyHandlerArgument) == 0) {
      mode = Mode::kLatencyHandler;
    } else if (std::strcmp(argv[i], kLatencyPollArgument) == 0) {
      mode = Mode::kLatencyPoll;
    }
  }

  // Initialize(): core/src/core/include/ara/core/initialization.h:67
  if (!ara::core::Initialize()) {
    return EXIT_FAILURE;
  }
  ara::log::Logger& logger = ara::log::CreateLogger(
      "#COM", mode == Mode::kLate ? "f0-probe-late" : "f0-probe-consumer",
      ara::log::LogLevel::kInfo);

  if (!RegisterSigTermHandler()) {
    logger.LogError() << "F0 probe consumer: unable to register SIGTERM";
    static_cast<void>(ara::core::Deinitialize());
    return EXIT_FAILURE;
  }

  int exit_code = RunConsumer(logger, mode);

  // Deinitialize(): initialization.h:165
  if (!ara::core::Deinitialize()) {
    return EXIT_FAILURE;
  }
  return exit_code;
}
