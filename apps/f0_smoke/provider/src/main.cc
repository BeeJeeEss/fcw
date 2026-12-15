// Copyright 2026 Borys Strzeboński, Konrad Sawina
//
// F0 smoke: f0_provider. Oferuje F0CounterService i co sekunde wysyla event
// `counter` (uint32) z rosnaca wartoscia. Konczy sie po SIGTERM od emd.
//
// Wzorzec przeplywu: samples/helloworld-cm/server/src/main.cpp:46-67,103-136.
// Bez rzucania i lapania wyjatkow w naszym kodzie: kazdy ara::core::Result
// jest sprawdzany jawnie. Naglowki CAPI i kod ara-gen moga uzywac wyjatkow
// wewnetrznie (np. skeleton.h:354 `try`), dlatego nie ma -fno-exceptions.

#include <signal.h>

#include <atomic>
#include <chrono>
#include <cstdint>
#include <cstdlib>
#include <thread>
#include <utility>

#include "ara/core/initialization.h"
#include "ara/core/instance_specifier.h"
#include "ara/exec/execution_client.h"
#include "ara/log/logger.h"
// Naglowek generowany przez ara-gen:
//   <namespaces>/<interfejs_lowercase>_skeleton.h
// (wzorzec: hello/world/cm/servicehelloworld_skeleton.h w helloworld-cm).
// Nazwe pliku i klase fcw::f0::skeleton::F0CounterServiceSkeleton potwierdzil
// build F0-07 (aragen + kompilacja z -Werror).
#include "fcw/f0/f0counterservice_skeleton.h"

namespace {

// "<exe>/<root SWC prototype>/<port>", jak clientd/client/helloworld_RPort
// (samples/helloworld-cm/client/files/instance_specifier.txt).
constexpr char kInstanceSpecifier[] = "f0_provider/provider/counter_PPort";
constexpr std::chrono::milliseconds kSendPeriod{1000};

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

using CounterSkeleton = fcw::f0::skeleton::F0CounterServiceSkeleton;

// Zwraca kod wyjscia procesu.
int RunProvider(ara::log::Logger& logger) {
  // ara::core::InstanceSpecifier::Create(StringView) ->
  // Result<InstanceSpecifier>
  // core/src/core-types/include/ara/core/instance_specifier.h:105
  auto spec_result = ara::core::InstanceSpecifier::Create(kInstanceSpecifier);
  // Result::operator bool / Error():
  // core/src/core-types/include/ara/core/result.h:205,239
  if (!spec_result) {
    // operator<<(LogStream&, ErrorCode const&):
    // log/src/log_lib/include/ara/log/log_stream.h:728
    logger.LogError() << "F0 provider: invalid instance specifier: "
                      << spec_result.Error();
    return EXIT_FAILURE;
  }

  // Skeleton::Create<TSkeleton>(InstanceSpecifier const&, mode = kEvent)
  // noexcept: com/com/src/com/include/ara/com/internal/skeleton/skeleton.h:348
  // Interfejs bez metod, wiec wygenerowany skeleton nie ma metod czysto
  // wirtualnych i mozna go tworzyc bez klasy pochodnej. Potwierdzone w F0-07:
  // kompiluje sie, Create() zwraca wartosc, a wyslane eventy odebral consumer.
  auto skeleton_result = CounterSkeleton::Create(spec_result.Value());
  if (!skeleton_result) {
    logger.LogError() << "F0 provider: skeleton create failed: "
                      << skeleton_result.Error();
    return EXIT_FAILURE;
  }
  // Result<T>::Value() &&: result.h:228
  CounterSkeleton skeleton = std::move(skeleton_result).Value();

  // Result<void> OfferService(): skeleton/skeleton.h:407
  auto offer_result = skeleton.OfferService();
  if (!offer_result) {
    logger.LogError() << "F0 provider: OfferService failed: "
                      << offer_result.Error();
    return EXIT_FAILURE;
  }

  // ExecutionClient (ctor :109), ReportExecutionState(ExecutionState) const
  // (:173), ExecutionState::kRunning (:75):
  // exec/execution-manager/src/execution-client/include/ara/exec/execution_client.h
  // kTerminating jest w R20-11 deprecated i nie jest wysylany do emd
  // (execution_client.h:77-86,
  // execution-client/src/execution_client.cpp:275-277).
  auto report_result = ara::exec::ExecutionClient{}.ReportExecutionState(
      ara::exec::ExecutionState::kRunning);
  if (!report_result) {
    logger.LogError() << "F0 provider: ReportExecutionState failed: "
                      << report_result.Error();
    skeleton.StopOfferService();
    return EXIT_FAILURE;
  }
  logger.LogInfo() << "F0 provider: ReportExecutionState kRunning";

  std::uint32_t counter = 0U;
  while (g_continue_execution) {
    // Result<void> Send(SampleType const&) noexcept: skeleton/event.h:342
    auto send_result = skeleton.counter.Send(counter);
    if (send_result) {
      // LogStream::operator<<(std::uint32_t): log_stream.h:193
      logger.LogInfo() << "F0 provider sent counter=" << counter;
    } else {
      logger.LogWarn() << "F0 provider: Send failed for counter=" << counter
                       << ": " << send_result.Error();
    }
    ++counter;
    std::this_thread::sleep_for(kSendPeriod);
  }

  // void StopOfferService() noexcept: skeleton/skeleton.h:432
  skeleton.StopOfferService();
  logger.LogInfo() << "F0 provider: stopped after SIGTERM";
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
  // samples/helloworld-cm/server/src/main.cpp:111.
  ara::log::Logger& logger =
      ara::log::CreateLogger("#COM", "f0-provider", ara::log::LogLevel::kInfo);

  if (!RegisterSigTermHandler()) {
    logger.LogError() << "F0 provider: unable to register SIGTERM handler";
    static_cast<void>(ara::core::Deinitialize());
    return EXIT_FAILURE;
  }

  int exit_code = RunProvider(logger);

  // Result<void> Deinitialize() noexcept: initialization.h:165
  if (!ara::core::Deinitialize()) {
    return EXIT_FAILURE;
  }
  return exit_code;
}
