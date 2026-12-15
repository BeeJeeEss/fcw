// Copyright 2026 Borys Strzeboński, Konrad Sawina
//
// F1-07: f1_contract_consumer, uklad portow jak w fcw_consumer: odbiera
// ObjectList i oferuje DriverWarning.
//
// DriverWarning: Update(kUnavailable, 0) przed OfferService() (REQ-24), po
// --start-delay-ms kolejne wartosci z kUpdates co kUpdatePeriod. Ostatnia
// wartosc rozni sie od poczatkowej i od zer, wiec u spoznionego odbiorcy
// nie da sie jej pomylic z brakiem danych.
//
// Bez rzucania i lapania wyjatkow: kazdy ara::core::Result jest sprawdzany.

#include <chrono>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <thread>
#include <utility>

#include "ara/com/com_error_domain.h"
#include "ara/core/initialization.h"
#include "ara/core/instance_specifier.h"
#include "ara/core/optional.h"
#include "ara/exec/execution_client.h"
#include "ara/log/logger.h"
#include "common/probe_common.h"
#include "fcw/service/driverwarning_skeleton.h"
#include "fcw/service/objectlist_proxy.h"

namespace {

using fcw::service::DriverWarningType;
using fcw::service::ObjectListType;
using fcw::service::WarningLevelType;
using fcw::service::proxy::ObjectListProxy;
using fcw::service::skeleton::DriverWarningSkeleton;
using fcw_probe::g_continue_execution;

constexpr std::chrono::milliseconds kFindPeriod{200};
constexpr std::chrono::milliseconds kUpdatePeriod{1000};
constexpr std::size_t kMaxSampleCount = 4U;

constexpr std::size_t kUpdateCount = 5U;
constexpr DriverWarningType kUpdates[kUpdateCount] = {
    {WarningLevelType::kNone, 0x0102030405060708ULL},
    {WarningLevelType::kPreliminary, 0x8070605040302010ULL},
    {WarningLevelType::kCollision, 1U},
    {WarningLevelType::kUnavailable, UINT64_MAX},
    {WarningLevelType::kCollision, 0x0FEDCBA987654321ULL},
};

bool UpdateWarning(ara::log::Logger& logger, fcw_probe::RecordFile& record,
                   DriverWarningSkeleton& skeleton,
                   DriverWarningType const& warning) {
  record.Warning("update", warning);
  auto result = skeleton.driver_warning.Update(warning);
  if (!result) {
    logger.LogError() << "F1 contract: Update driver_warning:"
                      << result.Error();
    return false;
  }
  return true;
}

// Szuka ObjectList i subskrybuje event. Zwraca false przy trwalym bledzie.
bool FindObjectList(ara::log::Logger& logger, fcw_probe::RecordFile& record,
                    ara::core::InstanceSpecifier const& port,
                    ara::core::Optional<ObjectListProxy>* proxy) {
  auto handles = ObjectListProxy::FindService(port);
  if (!handles) {
    logger.LogWarn() << "F1 contract: FindService ObjectList:"
                     << handles.Error();
    return true;
  }
  if (handles.Value().empty()) {
    return true;
  }
  auto created = ObjectListProxy::Create(handles.Value().front());
  if (!created) {
    logger.LogError() << "F1 contract: ObjectList proxy:" << created.Error();
    return false;
  }
  proxy->emplace(std::move(created).Value());
  record.Event("subscribe");
  auto subscribed = (*proxy)->object_list.Subscribe(kMaxSampleCount);
  if (!subscribed) {
    logger.LogError() << "F1 contract: Subscribe object_list:"
                      << subscribed.Error();
    return false;
  }
  return true;
}

void ReceiveLists(ara::log::Logger& logger, fcw_probe::RecordFile& record,
                  ObjectListProxy& proxy) {
  auto result = proxy.object_list.GetNewSamples(
      [&record](ara::com::SamplePtr<ObjectListType const> sample) {
        record.List(*sample);
      },
      kMaxSampleCount);
  // Pusta kolejka tez daje kMaxSamplesReached (nsomeip_event.h:308-314).
  if (!result && result.Error() != ara::com::ComErrc::kMaxSamplesReached) {
    logger.LogWarn() << "F1 contract: GetNewSamples object_list:"
                     << result.Error();
  }
}

// Petla glowna do SIGTERM.
bool Loop(ara::log::Logger& logger, fcw_probe::RecordFile& record,
          DriverWarningSkeleton& skeleton,
          ara::core::InstanceSpecifier const& object_list_port,
          std::chrono::milliseconds delay) {
  ara::core::Optional<ObjectListProxy> proxy;
  bool confirmed = false;
  std::size_t updates = 0U;
  auto next_find = std::chrono::steady_clock::now();
  auto next_update = next_find + delay;
  while (g_continue_execution) {
    auto now = std::chrono::steady_clock::now();
    if (proxy) {
      if (!confirmed && proxy->object_list.IsSubscribed()) {
        record.Event("subscribed");
        confirmed = true;
      }
      ReceiveLists(logger, record, *proxy);
    } else if (now >= next_find) {
      next_find = now + kFindPeriod;
      if (!FindObjectList(logger, record, object_list_port, &proxy)) {
        return false;
      }
    }
    if (updates < kUpdateCount && now >= next_update) {
      next_update += kUpdatePeriod;
      if (!UpdateWarning(logger, record, skeleton, kUpdates[updates])) {
        return false;
      }
      ++updates;
      if (updates == kUpdateCount) {
        record.Event("done");
      }
    }
    std::this_thread::sleep_for(fcw_probe::kPollPeriod);
  }
  if (proxy) {
    proxy->object_list.Unsubscribe();
  }
  return true;
}

int Run(ara::log::Logger& logger, int argc, char* argv[]) {
  fcw_probe::Options options;
  if (!fcw_probe::ParseOptions(argc, argv, &options) || options.late) {
    logger.LogError() << "F1 contract: bad process arguments";
    return EXIT_FAILURE;
  }
  fcw_probe::RecordFile record("consumer.txt");
  if (!record.IsOpen()) {
    logger.LogError() << "F1 contract: cannot open record file";
    return EXIT_FAILURE;
  }
  record.Process(argc, argv);
  if (!fcw_probe::RegisterSigTermHandler()) {
    logger.LogError() << "F1 contract: unable to register SIGTERM";
    return EXIT_FAILURE;
  }
  constexpr char kDriverWarningPort[] =
      "f1_contract_consumer/consumer/driver_warning_PPort";
  auto warning_port = ara::core::InstanceSpecifier::Create(kDriverWarningPort);
  constexpr char kObjectListPort[] =
      "f1_contract_consumer/consumer/object_list_RPort";
  auto object_list_port = ara::core::InstanceSpecifier::Create(kObjectListPort);
  if (!warning_port || !object_list_port) {
    logger.LogError() << "F1 contract: invalid instance specifier";
    return EXIT_FAILURE;
  }
  auto created = DriverWarningSkeleton::Create(warning_port.Value());
  if (!created) {
    logger.LogError() << "F1 contract: DriverWarning skeleton:"
                      << created.Error();
    return EXIT_FAILURE;
  }
  DriverWarningSkeleton skeleton = std::move(created).Value();
  DriverWarningType initial{};
  initial.level = WarningLevelType::kUnavailable;
  if (!UpdateWarning(logger, record, skeleton, initial)) {
    return EXIT_FAILURE;
  }
  auto offered = skeleton.OfferService();
  if (!offered) {
    logger.LogError() << "F1 contract: OfferService DriverWarning:"
                      << offered.Error();
    return EXIT_FAILURE;
  }
  auto reported = ara::exec::ExecutionClient{}.ReportExecutionState(
      ara::exec::ExecutionState::kRunning);
  if (!reported) {
    logger.LogError() << "F1 contract: ReportExecutionState:"
                      << reported.Error();
    skeleton.StopOfferService();
    return EXIT_FAILURE;
  }
  bool ok = Loop(logger, record, skeleton, object_list_port.Value(),
                 options.start_delay);
  skeleton.StopOfferService();
  if (!ok) {
    return EXIT_FAILURE;
  }
  record.Event("stopped");
  return EXIT_SUCCESS;
}

}  // namespace

int main(int argc, char* argv[]) {
  if (!ara::core::Initialize()) {
    return EXIT_FAILURE;
  }
  ara::log::Logger& logger = ara::log::CreateLogger(
      "#COM", "f1-contract-consumer", ara::log::LogLevel::kInfo);
  int exit_code = Run(logger, argc, argv);
  if (!ara::core::Deinitialize()) {
    return EXIT_FAILURE;
  }
  return exit_code;
}
