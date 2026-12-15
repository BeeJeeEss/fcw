// Copyright 2026 Borys Strzeboński, Konrad Sawina
//
// F0 smoke: f0_consumer. Szuka F0CounterService, subskrybuje event `counter`
// (uint32) i loguje kazda odebrana probke. Konczy sie po SIGTERM od emd.
//
// Wzorzec przeplywu: samples/helloworld-cm/client/src/main.cpp:78-125
// (tu FindService w petli zamiast StartFindService + Promise, zeby latwo
// przerwac czekanie po SIGTERM). Bez rzucania i lapania wyjatkow w naszym
// kodzie: kazdy ara::core::Result jest sprawdzany jawnie.

#include <signal.h>

#include <atomic>
#include <chrono>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <thread>
#include <utility>

#include "ara/com/com_error_domain.h"
#include "ara/core/initialization.h"
#include "ara/core/instance_specifier.h"
#include "ara/exec/execution_client.h"
#include "ara/log/logger.h"
// Naglowek generowany przez ara-gen: <namespaces>/<interfejs_lowercase>_proxy.h
// (wzorzec: hello/world/cm/servicehelloworld_proxy.h w helloworld-cm).
// Potwierdzone po 1. aragen (F0-07):
//   .build/consumer/gen/f0_consumer/includes/fcw/f0/f0counterservice_proxy.h
#include "fcw/f0/f0counterservice_proxy.h"

namespace {

// "<exe>/<root SWC prototype>/<port>"
// (samples/helloworld-cm/client/files/instance_specifier.txt).
constexpr char kInstanceSpecifier[] = "f0_consumer/consumer/counter_RPort";
constexpr std::chrono::milliseconds kFindPeriod{1000};
constexpr std::chrono::milliseconds kPollPeriod{100};
constexpr std::size_t kMaxSampleCount = 10U;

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

using CounterProxy = fcw::f0::proxy::F0CounterServiceProxy;

// Konsumuje event `counter` z odnalezionej instancji do SIGTERM.
// Zwraca kod wyjscia procesu.
int ConsumeCounter(ara::log::Logger& logger,
                   CounterProxy::HandleType const& handle) {
  // static Result<TProxy> Create(HandleType const&) noexcept: proxy/proxy.h:311
  auto proxy_result = CounterProxy::Create(handle);
  if (!proxy_result) {
    logger.LogError() << "F0 consumer: proxy create failed: "
                      << proxy_result.Error();
    return EXIT_FAILURE;
  }
  // Result<T>::Value() &&: result.h:228
  CounterProxy proxy = std::move(proxy_result).Value();

  // Result<void> Subscribe(size_t maxSampleCount) noexcept: proxy/event.h:209
  auto subscribe_result = proxy.counter.Subscribe(kMaxSampleCount);
  if (!subscribe_result) {
    logger.LogError() << "F0 consumer: Subscribe failed: "
                      << subscribe_result.Error();
    return EXIT_FAILURE;
  }
  logger.LogInfo() << "F0 consumer: subscribed";

  while (g_continue_execution) {
    // Result<size_t> GetNewSamples(NewSamplesCallback&&, size_t) noexcept:
    //   proxy/event.h:418
    // NewSamplesCallback = std::function<void(SamplePtr<SampleType const>)>:
    //   proxy/event.h:81
    // SamplePtr::operator*: com/com/src/com/include/ara/com/types.h:304
    auto samples_result = proxy.counter.GetNewSamples(
        [&logger](ara::com::SamplePtr<std::uint32_t const> sample) {
          // LogStream::operator<<(std::uint32_t): log_stream.h:193
          logger.LogInfo() << "F0 consumer received counter="
                           << static_cast<std::uint32_t>(*sample);
        },
        kMaxSampleCount);
    // Binding nsomeip zwraca kMaxSamplesReached takze przy PUSTEJ kolejce
    // ("no new samples"): com/com/src/nsomeip/include/ara/com/internal/
    //   nsomeip/proxy/nsomeip_event.h:308-314; ComErrc: com_error_domain.h:59.
    // To normalny wynik pollingu, nie blad.
    if (!samples_result &&
        samples_result.Error() != ara::com::ComErrc::kMaxSamplesReached) {
      logger.LogWarn() << "F0 consumer: GetNewSamples failed: "
                       << samples_result.Error();
    }
    std::this_thread::sleep_for(kPollPeriod);
  }

  // void Unsubscribe() noexcept: proxy/event.h:221
  proxy.counter.Unsubscribe();
  logger.LogInfo() << "F0 consumer: stopped after SIGTERM";
  return EXIT_SUCCESS;
}

// Zwraca kod wyjscia procesu.
int RunConsumer(ara::log::Logger& logger) {
  // ara::core::InstanceSpecifier::Create(StringView) ->
  // Result<InstanceSpecifier>
  // core/src/core-types/include/ara/core/instance_specifier.h:105
  auto spec_result = ara::core::InstanceSpecifier::Create(kInstanceSpecifier);
  // Result::operator bool / Error():
  // core/src/core-types/include/ara/core/result.h:205,239
  if (!spec_result) {
    // operator<<(LogStream&, ErrorCode const&):
    // log/src/log_lib/include/ara/log/log_stream.h:728
    logger.LogError() << "F0 consumer: invalid instance specifier: "
                      << spec_result.Error();
    return EXIT_FAILURE;
  }

  // ExecutionClient::ReportExecutionState(kRunning):
  // exec/execution-manager/src/execution-client/include/ara/exec/execution_client.h:75,109,173
  // Zglaszamy kRunning przed szukaniem uslugi (jak client/src/main.cpp:88-91),
  // bo czekanie na providera moze trwac dluzej niz timeout startu w emd.
  auto report_result = ara::exec::ExecutionClient{}.ReportExecutionState(
      ara::exec::ExecutionState::kRunning);
  if (!report_result) {
    logger.LogError() << "F0 consumer: ReportExecutionState failed: "
                      << report_result.Error();
    return EXIT_FAILURE;
  }
  logger.LogInfo() << "F0 consumer: ReportExecutionState kRunning";

  // static Result<ServiceHandleContainer<HandleType>>
  // FindService(InstanceSpecifier const&) noexcept
  // com/com/src/com/include/ara/com/internal/proxy/proxy.h:379
  // ServiceHandleContainer = ara::core::Vector:
  //   com/com/src/com/include/ara/com/types.h:215
  // HandleType nie ma konstruktora domyslnego (proxy.h:154-174), wiec uchwyt
  // przekazujemy od razu do ConsumeCounter.
  while (g_continue_execution) {
    auto find_result = CounterProxy::FindService(spec_result.Value());
    if (!find_result) {
      logger.LogWarn() << "F0 consumer: FindService failed: "
                       << find_result.Error();
    } else if (!find_result.Value().empty()) {
      logger.LogInfo() << "F0 consumer: found service";
      return ConsumeCounter(logger, find_result.Value().front());
    }
    std::this_thread::sleep_for(kFindPeriod);
  }
  logger.LogInfo() << "F0 consumer: stopped before service was found";
  return EXIT_SUCCESS;
}

}  // namespace

int main() {
  // Result<void> Initialize() noexcept:
  // core/src/core/include/ara/core/initialization.h:67
  if (!ara::core::Initialize()) {
    return EXIT_FAILURE;
  }

  // Logger& CreateLogger(StringView ctx_id, StringView ctx_desc, LogLevel):
  // log/src/log_lib/include/ara/log/logger_api.h:88; LogLevel::kInfo:
  // common.h:114. Kontekst "#COM" jak w
  // samples/helloworld-cm/client/src/main.cpp:83.
  ara::log::Logger& logger =
      ara::log::CreateLogger("#COM", "f0-consumer", ara::log::LogLevel::kInfo);

  if (!RegisterSigTermHandler()) {
    logger.LogError() << "F0 consumer: unable to register SIGTERM handler";
    static_cast<void>(ara::core::Deinitialize());
    return EXIT_FAILURE;
  }

  int exit_code = RunConsumer(logger);

  // Result<void> Deinitialize() noexcept: initialization.h:165
  if (!ara::core::Deinitialize()) {
    return EXIT_FAILURE;
  }
  return exit_code;
}
