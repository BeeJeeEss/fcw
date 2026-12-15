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
// ObjectList szuka przez StartFindService (F1-09, REQ-23), wiec dziala przy
// kazdej kolejnosci startu i konczy sie po SIGTERM takze bez nadawcy.
// StopFindService wola zaraz po znalezieniu, a nie przy zamykaniu: zob.
// klasa ObjectListFinder.
//
// Bez rzucania i lapania wyjatkow: kazdy ara::core::Result jest sprawdzany.

#include <chrono>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <mutex>
#include <thread>
#include <utility>
#include <vector>

#include "ara/com/com_error_domain.h"
#include "ara/com/types.h"
#include "ara/core/initialization.h"
#include "ara/core/instance_specifier.h"
#include "ara/core/optional.h"
#include "ara/core/result.h"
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

// Szuka ObjectList przez StartFindService i oddaje uchwyt petli glownej.
//
// Handler dziala w watku CAPI pod mutexem CAPI albo w main, w srodku
// StartFindService (nsomeip_runtime.cpp:2557-2561, 2772-2789), wiec tylko
// zapisuje dane.
//
// StopFindService trzyma ten sam mutex i czeka na watek CAPI (:2573-2583,
// nsi_routing.c:826-829). Jezeli ten watek wlasnie zglasza zmiane dostepnosci
// uslugi, oba czekaja na siebie bez konca. Dlatego Stop() idzie:
// - po znalezieniu uslugi, o jedno Poll() pozniej, gdy watek CAPI wyszedl
//   juz z obslugi tego zgloszenia (po handlerze bierze mutex jeszcze 2 razy);
// - przy zamykaniu tylko wtedy, gdy uslugi nie znaleziono.
// Zostaje okno ok. 0,3 ms na zmiane dostepnosci w trakcie Stop().
class ObjectListFinder {
 public:
  using HandleType = ObjectListProxy::HandleType;
  using Handles = ara::com::ServiceHandleContainer<HandleType>;

  explicit ObjectListFinder(fcw_probe::RecordFile& record) : record_(record) {}
  ~ObjectListFinder() { Stop(); }
  ObjectListFinder(ObjectListFinder const&) = delete;
  ObjectListFinder& operator=(ObjectListFinder const&) = delete;

  ara::core::Result<void> Start(ara::core::InstanceSpecifier const& port) {
    record_.Event("find_start");
    auto started = ObjectListProxy::StartFindService(
        [this](Handles handles, ara::com::FindServiceHandle) { Put(handles); },
        port);
    if (!started) {
      return ara::core::Result<void>::FromError(started.Error());
    }
    find_handle_.emplace(std::move(started).Value());
    record_.Event("find_started");
    return {};
  }

  // Nie czeka na usluge. Zwraca uchwyt raz, juz po StopFindService.
  ara::core::Optional<HandleType> Poll() {
    ara::core::Optional<HandleType> found;
    if (!find_handle_) {
      return found;
    }
    Handles handles = Take();
    if (handles.empty()) {
      // Takze wtedy, gdy znaleziona usluga od razu zniknela.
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
    record_.Event("find_stop");
    ObjectListProxy::StopFindService(*find_handle_);
    find_handle_.reset();
    record_.Event("find_stopped");
    Take();
  }

 private:
  void Put(Handles const& handles) {
    fcw_probe::FindCall call = fcw_probe::MakeFindCall(handles.size());
    std::lock_guard<std::mutex> lock(mutex_);
    calls_.push_back(std::move(call));
    handles_ = handles;
  }

  // Zapisuje nowe wywolania handlera i zwraca najnowsza liste uchwytow.
  Handles Take() {
    std::vector<fcw_probe::FindCall> calls;
    Handles handles;
    {
      std::lock_guard<std::mutex> lock(mutex_);
      calls.swap(calls_);
      handles = handles_;
    }
    for (auto const& call : calls) {
      record_.Find(call);
    }
    return handles;
  }

  fcw_probe::RecordFile& record_;
  ara::core::Optional<ara::com::FindServiceHandle> find_handle_;
  bool seen_ = false;
  std::mutex mutex_;
  std::vector<fcw_probe::FindCall> calls_;  // pod mutex_
  Handles handles_;                         // pod mutex_
};

// Tworzy proxy i subskrybuje event. Zwraca false przy trwalym bledzie.
bool Subscribe(ara::log::Logger& logger, fcw_probe::RecordFile& record,
               ObjectListFinder::HandleType const& handle,
               ara::core::Optional<ObjectListProxy>* proxy) {
  auto created = ObjectListProxy::Create(handle);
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

// Petla glowna do SIGTERM. Nigdy nie czeka na usluge dluzej niz kPollPeriod.
bool Loop(ara::log::Logger& logger, fcw_probe::RecordFile& record,
          DriverWarningSkeleton& skeleton, ObjectListFinder& finder,
          std::chrono::milliseconds delay) {
  ara::core::Optional<ObjectListProxy> proxy;
  bool confirmed = false;
  std::size_t updates = 0U;
  auto next_update = std::chrono::steady_clock::now() + delay;
  while (g_continue_execution) {
    if (proxy) {
      if (!confirmed && proxy->object_list.IsSubscribed()) {
        record.Event("subscribed");
        confirmed = true;
      }
      ReceiveLists(logger, record, *proxy);
    } else {
      auto handle = finder.Poll();
      if (handle && !Subscribe(logger, record, *handle, &proxy)) {
        return false;
      }
    }
    if (updates < kUpdateCount &&
        std::chrono::steady_clock::now() >= next_update) {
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
  ObjectListFinder finder(record);
  auto started = finder.Start(object_list_port.Value());
  if (!started) {
    logger.LogError() << "F1 contract: StartFindService ObjectList:"
                      << started.Error();
  }
  bool ok =
      started && Loop(logger, record, skeleton, finder, options.start_delay);
  finder.Stop();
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
