// Copyright 2026 Borys Strzeboński, Konrad Sawina
//
// F2-01: atrapa fcw_consumer do sprawdzenia wdrozenia z config/fcw/. To nie
// jest kod FCW. Bez argumentow procesu.
// DriverWarning: Update(kUnavailable) przed OfferService (REQ-24), kRunning.
// ObjectList: StartFindService (REQ-23), po znalezieniu StopFindService,
// Subscribe i liczenie list do SIGTERM. Wzorzec StartFindService i powod
// kolejnosci StopFindService: apps/f1_contract_probe/consumer/src/main.cc
// (F1-09). Bez wyjatkow: kazdy ara::core::Result sprawdzany.

#include <signal.h>

#include <atomic>
#include <chrono>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <mutex>
#include <thread>
#include <utility>

#include "ara/com/com_error_domain.h"
#include "ara/com/types.h"
#include "ara/core/initialization.h"
#include "ara/core/instance_specifier.h"
#include "ara/core/optional.h"
#include "ara/core/result.h"
#include "ara/exec/execution_client.h"
#include "ara/log/logger.h"
#include "fcw/service/driverwarning_skeleton.h"
#include "fcw/service/objectlist_proxy.h"

namespace {

using fcw::service::DriverWarningType;
using fcw::service::ObjectListType;
using fcw::service::WarningLevelType;
using fcw::service::proxy::ObjectListProxy;
using fcw::service::skeleton::DriverWarningSkeleton;

constexpr char kObjectListPort[] = "fcw_consumer/consumer/object_list_RPort";
constexpr char kWarningPort[] = "fcw_consumer/consumer/driver_warning_PPort";
constexpr std::size_t kMaxSampleCount = 4U;
constexpr std::chrono::milliseconds kPollPeriod{20};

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

// Uproszczony ObjectListFinder z F1-09: handler tylko zapisuje uchwyty,
// StopFindService po znalezieniu (o jedno Poll() pozniej) albo przy
// zamykaniu, gdy uslugi nie znaleziono.
class ObjectListFinder {
 public:
  using HandleType = ObjectListProxy::HandleType;
  using Handles = ara::com::ServiceHandleContainer<HandleType>;

  ObjectListFinder() = default;
  ~ObjectListFinder() { Stop(); }
  ObjectListFinder(ObjectListFinder const&) = delete;
  ObjectListFinder& operator=(ObjectListFinder const&) = delete;

  ara::core::Result<void> Start(ara::core::InstanceSpecifier const& port) {
    auto started = ObjectListProxy::StartFindService(
        [this](Handles handles, ara::com::FindServiceHandle) { Put(handles); },
        port);
    if (!started) {
      return ara::core::Result<void>::FromError(started.Error());
    }
    find_handle_.emplace(std::move(started).Value());
    return {};
  }

  ara::core::Optional<HandleType> Poll() {
    ara::core::Optional<HandleType> found;
    if (!find_handle_) {
      return found;
    }
    Handles handles = Take();
    if (handles.empty()) {
      seen_ = false;
    } else if (!seen_) {
      seen_ = true;
    } else {
      Stop();
      found.emplace(handles.front());
    }
    return found;
  }

  void Stop() {
    if (!find_handle_) {
      return;
    }
    ObjectListProxy::StopFindService(*find_handle_);
    find_handle_.reset();
  }

 private:
  void Put(Handles const& handles) {
    std::lock_guard<std::mutex> lock(mutex_);
    handles_ = handles;
  }

  Handles Take() {
    std::lock_guard<std::mutex> lock(mutex_);
    return handles_;
  }

  ara::core::Optional<ara::com::FindServiceHandle> find_handle_;
  bool seen_ = false;
  std::mutex mutex_;
  Handles handles_;  // pod mutex_
};

bool Subscribe(ara::log::Logger& logger,
               ObjectListFinder::HandleType const& handle,
               ara::core::Optional<ObjectListProxy>* proxy) {
  auto created = ObjectListProxy::Create(handle);
  if (!created) {
    logger.LogError() << "F2 stub: ObjectList proxy:" << created.Error();
    return false;
  }
  proxy->emplace(std::move(created).Value());
  auto subscribed = (*proxy)->object_list.Subscribe(kMaxSampleCount);
  if (!subscribed) {
    logger.LogError() << "F2 stub: Subscribe object_list:"
                      << subscribed.Error();
    return false;
  }
  logger.LogInfo() << "F2 stub: ObjectList found";
  return true;
}

void ReceiveLists(ara::log::Logger& logger, ObjectListProxy& proxy,
                  std::uint64_t* received) {
  auto result = proxy.object_list.GetNewSamples(
      [received](ara::com::SamplePtr<ObjectListType const>) { ++*received; },
      kMaxSampleCount);
  // Pusta kolejka tez daje kMaxSamplesReached (nsomeip_event.h:308-314).
  if (!result && result.Error() != ara::com::ComErrc::kMaxSamplesReached) {
    logger.LogWarn() << "F2 stub: GetNewSamples object_list:" << result.Error();
  }
}

bool Loop(ara::log::Logger& logger, ObjectListFinder& finder) {
  ara::core::Optional<ObjectListProxy> proxy;
  std::uint64_t received = 0U;
  bool first_logged = false;
  while (g_continue_execution) {
    if (proxy) {
      ReceiveLists(logger, *proxy, &received);
      if (!first_logged && received > 0U) {
        logger.LogInfo() << "F2 stub: first list received";
        first_logged = true;
      }
    } else {
      auto handle = finder.Poll();
      if (handle && !Subscribe(logger, *handle, &proxy)) {
        return false;
      }
    }
    std::this_thread::sleep_for(kPollPeriod);
  }
  if (proxy) {
    proxy->object_list.Unsubscribe();
  }
  logger.LogInfo() << "F2 stub: lists received" << received;
  return true;
}

int Run(ara::log::Logger& logger, int argc) {
  if (argc != 1) {
    logger.LogError() << "F2 stub: unexpected process arguments";
    return EXIT_FAILURE;
  }
  if (!RegisterSigTermHandler()) {
    logger.LogError() << "F2 stub: unable to register SIGTERM";
    return EXIT_FAILURE;
  }
  auto warning_port = ara::core::InstanceSpecifier::Create(kWarningPort);
  auto object_list_port = ara::core::InstanceSpecifier::Create(kObjectListPort);
  if (!warning_port || !object_list_port) {
    logger.LogError() << "F2 stub: invalid instance specifier";
    return EXIT_FAILURE;
  }
  auto created = DriverWarningSkeleton::Create(warning_port.Value());
  if (!created) {
    logger.LogError() << "F2 stub: DriverWarning skeleton:" << created.Error();
    return EXIT_FAILURE;
  }
  DriverWarningSkeleton skeleton = std::move(created).Value();
  DriverWarningType initial{};
  initial.level = WarningLevelType::kUnavailable;
  auto updated = skeleton.driver_warning.Update(initial);
  if (!updated) {
    logger.LogError() << "F2 stub: Update driver_warning:" << updated.Error();
    return EXIT_FAILURE;
  }
  auto offered = skeleton.OfferService();
  if (!offered) {
    logger.LogError() << "F2 stub: OfferService DriverWarning:"
                      << offered.Error();
    return EXIT_FAILURE;
  }
  auto reported = ara::exec::ExecutionClient{}.ReportExecutionState(
      ara::exec::ExecutionState::kRunning);
  if (!reported) {
    logger.LogError() << "F2 stub: ReportExecutionState:" << reported.Error();
    skeleton.StopOfferService();
    return EXIT_FAILURE;
  }
  ObjectListFinder finder;
  auto started = finder.Start(object_list_port.Value());
  if (!started) {
    logger.LogError() << "F2 stub: StartFindService ObjectList:"
                      << started.Error();
  }
  bool ok = started && Loop(logger, finder);
  finder.Stop();
  skeleton.StopOfferService();
  logger.LogInfo() << "F2 stub: stopped";
  return ok ? EXIT_SUCCESS : EXIT_FAILURE;
}

}  // namespace

int main(int argc, char* argv[]) {
  static_cast<void>(argv);
  if (!ara::core::Initialize()) {
    return EXIT_FAILURE;
  }
  ara::log::Logger& logger = ara::log::CreateLogger(
      "FCWC", "fcw_consumer F2 stub", ara::log::LogLevel::kInfo);
  int exit_code = Run(logger, argc);
  if (!ara::core::Deinitialize()) {
    return EXIT_FAILURE;
  }
  return exit_code;
}
