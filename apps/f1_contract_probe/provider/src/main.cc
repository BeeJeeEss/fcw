// Copyright 2026 Borys Strzeboński, Konrad Sawina
//
// F1-07: f1_contract_provider. Dwa procesy z jednego pliku wykonywalnego:
//
// * f1_contract_provider_process: oferuje ObjectList i po --start-delay-ms
//   wysyla listy z 0, 1, 32 i 33 obiektami (kRoundCount rund). Jednoczesnie
//   odbiera DriverWarning od poczatku (notyfikacja, potem Get()).
// * f1_contract_late_process (--late): tylko DriverWarning. Subskrybuje po
//   --start-delay-ms, czyli po ostatnim Update(), wiec wartosc biezaca moze
//   przyjsc wylacznie z dostarczenia przy subskrypcji.
//
// Bez rzucania i lapania wyjatkow: kazdy ara::core::Result jest sprawdzany.

#include <cfloat>
#include <chrono>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <limits>
#include <thread>
#include <utility>

#include "ara/com/com_error_domain.h"
#include "ara/core/future.h"
#include "ara/core/initialization.h"
#include "ara/core/instance_specifier.h"
#include "ara/core/optional.h"
#include "ara/exec/execution_client.h"
#include "ara/log/logger.h"
#include "common/probe_common.h"
#include "fcw/service/driverwarning_proxy.h"
#include "fcw/service/objectlist_skeleton.h"

namespace {

using fcw::service::DriverWarningType;
using fcw::service::ObjectListType;
using fcw::service::RadarObjectType;
using fcw::service::proxy::DriverWarningProxy;
using fcw::service::skeleton::ObjectListSkeleton;
using fcw_probe::DoubleFromBits;
using fcw_probe::g_continue_execution;

constexpr std::chrono::milliseconds kSendPeriod{100};
constexpr std::chrono::milliseconds kFindPeriod{200};
constexpr std::chrono::milliseconds kGetTimeout{2000};
constexpr std::size_t kMaxSampleCount = 8U;

constexpr std::size_t kCaseSizes[] = {0U, 1U, 32U, 33U};
// Tyle rund, ile wartosci w ProbeValue(): lista z jednym obiektem
// przechodzi wtedy przez wszystkie wartosci.
constexpr std::uint32_t kRoundCount = 16U;
constexpr std::uint32_t kValueCount = 16U;
// Kazdy bajt inny, zeby bylo widac pomylona kolejnosc bajtow.
constexpr std::uint64_t kTimestampBase = 0x0123456789AB0000ULL;

double ProbeValue(std::uint32_t index) {
  switch (index % kValueCount) {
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
    case 10U:  // quiet NaN z payloadem
      return DoubleFromBits(0x7FF8000000000ABCULL);
    case 11U:  // ujemny NaN
      return DoubleFromBits(0xFFF8000000000001ULL);
    case 12U:  // signaling NaN
      return DoubleFromBits(0x7FF0000000000001ULL);
    case 13U:  // wszystkie bajty rozne
      return DoubleFromBits(0x4023456789ABCDEFULL);
    case 14U:
      return -DBL_MAX;
    default:
      return DBL_EPSILON;
  }
}

ObjectListType MakeList(std::uint32_t round, std::uint32_t case_index) {
  ObjectListType list{};
  list.timestamp_ns = kTimestampBase + (round * 256U) + case_index;
  for (std::uint32_t i = 0U; i < kCaseSizes[case_index]; ++i) {
    RadarObjectType object{};
    // Od UINT32_MAX w dol, potem wartosci z czterema roznymi bajtami.
    object.id = (i % 2U) == 0U ? UINT32_MAX - i - round
                               : 0x01020304U + (i * 0x01010101U) + round;
    object.distance_m = ProbeValue(i + round);
    object.rel_speed_mps = ProbeValue(i + round + 7U);
    object.quality_pct = static_cast<std::uint8_t>(255U - (i * 8U) - round);
    list.objects.push_back(object);
  }
  return list;
}

// Odbiorca DriverWarning uzywany przez oba procesy.
class WarningReceiver {
 public:
  WarningReceiver(ara::log::Logger* logger, fcw_probe::RecordFile* record,
                  ara::core::InstanceSpecifier const& port)
      : logger_(*logger), record_(*record), port_(port) {}

  // Jeden krok: najpierw szukanie uslugi, potem odbior. Po kazdej nowej
  // wartosci wywoluje Get(). Zwraca false przy trwalym bledzie.
  bool Step() {
    if (!proxy_) {
      return FindAndSubscribe();
    }
    bool received = false;
    auto result = proxy_->driver_warning.GetNewSamples(
        [this, &received](ara::com::SamplePtr<DriverWarningType const> sample) {
          record_.Warning("notify", *sample);
          received = true;
        },
        kMaxSampleCount);
    // Pusta kolejka tez daje kMaxSamplesReached (nsomeip_event.h:308-314).
    if (!result && result.Error() != ara::com::ComErrc::kMaxSamplesReached) {
      logger_.LogWarn() << "F1 contract: GetNewSamples driver_warning:"
                        << result.Error();
    }
    if (received) {
      got_value_ = true;
      CallGetter();
    }
    return true;
  }

  bool GotValue() const { return got_value_; }

  void Stop() {
    if (proxy_) {
      proxy_->driver_warning.Unsubscribe();
    }
  }

 private:
  bool FindAndSubscribe() {
    auto now = std::chrono::steady_clock::now();
    if (now < next_find_) {
      return true;
    }
    next_find_ = now + kFindPeriod;
    auto handles = DriverWarningProxy::FindService(port_);
    if (!handles) {
      logger_.LogWarn() << "F1 contract: FindService DriverWarning:"
                        << handles.Error();
      return true;
    }
    if (handles.Value().empty()) {
      return true;
    }
    auto proxy = DriverWarningProxy::Create(handles.Value().front());
    if (!proxy) {
      logger_.LogError() << "F1 contract: DriverWarning proxy:"
                         << proxy.Error();
      return false;
    }
    proxy_.emplace(std::move(proxy).Value());
    record_.Event("subscribe");
    auto subscribed = proxy_->driver_warning.Subscribe(kMaxSampleCount);
    if (!subscribed) {
      logger_.LogError() << "F1 contract: Subscribe driver_warning:"
                         << subscribed.Error();
      return false;
    }
    return true;
  }

  void CallGetter() {
    auto future = proxy_->driver_warning.Get();
    if (future.wait_for(kGetTimeout) != ara::core::future_status::ready) {
      logger_.LogWarn() << "F1 contract: Get driver_warning timeout";
      return;
    }
    auto value = future.GetResult();
    if (!value) {
      logger_.LogWarn() << "F1 contract: Get driver_warning:" << value.Error();
      return;
    }
    record_.Warning("get", value.Value());
  }

  ara::log::Logger& logger_;
  fcw_probe::RecordFile& record_;
  ara::core::InstanceSpecifier port_;
  std::chrono::steady_clock::time_point next_find_{};
  bool got_value_ = false;
  ara::core::Optional<DriverWarningProxy> proxy_;
};

bool ReportRunning(ara::log::Logger& logger) {
  auto result = ara::exec::ExecutionClient{}.ReportExecutionState(
      ara::exec::ExecutionState::kRunning);
  if (!result) {
    logger.LogError() << "F1 contract: ReportExecutionState:" << result.Error();
    return false;
  }
  return true;
}

int RunLate(ara::log::Logger& logger, fcw_probe::RecordFile& record,
            WarningReceiver& receiver, std::chrono::milliseconds delay) {
  if (!ReportRunning(logger)) {
    return EXIT_FAILURE;
  }
  if (!fcw_probe::SleepUnlessStopped(delay)) {
    return EXIT_SUCCESS;
  }
  bool done = false;
  while (g_continue_execution) {
    if (!receiver.Step()) {
      return EXIT_FAILURE;
    }
    if (!done && receiver.GotValue()) {
      record.Event("done");
      done = true;
    }
    std::this_thread::sleep_for(fcw_probe::kPollPeriod);
  }
  receiver.Stop();
  return EXIT_SUCCESS;
}

int RunProvider(ara::log::Logger& logger, fcw_probe::RecordFile& record,
                WarningReceiver& receiver, std::chrono::milliseconds delay) {
  constexpr char kObjectListPort[] =
      "f1_contract_provider/provider/object_list_PPort";
  auto port = ara::core::InstanceSpecifier::Create(kObjectListPort);
  if (!port) {
    logger.LogError() << "F1 contract: ObjectList port:" << port.Error();
    return EXIT_FAILURE;
  }
  auto skeleton_result = ObjectListSkeleton::Create(port.Value());
  if (!skeleton_result) {
    logger.LogError() << "F1 contract: ObjectList skeleton:"
                      << skeleton_result.Error();
    return EXIT_FAILURE;
  }
  ObjectListSkeleton skeleton = std::move(skeleton_result).Value();
  record.Event("offer");
  auto offered = skeleton.OfferService();
  if (!offered) {
    logger.LogError() << "F1 contract: OfferService ObjectList:"
                      << offered.Error();
    return EXIT_FAILURE;
  }
  record.Event("offered");
  if (!ReportRunning(logger)) {
    skeleton.StopOfferService();
    return EXIT_FAILURE;
  }

  constexpr std::uint32_t kCaseCount =
      sizeof(kCaseSizes) / sizeof(kCaseSizes[0]);
  std::uint32_t sent = 0U;
  auto next_send = std::chrono::steady_clock::now() + delay;
  while (g_continue_execution) {
    if (!receiver.Step()) {
      skeleton.StopOfferService();
      return EXIT_FAILURE;
    }
    if (sent < kRoundCount * kCaseCount &&
        std::chrono::steady_clock::now() >= next_send) {
      ObjectListType list = MakeList(sent / kCaseCount, sent % kCaseCount);
      record.List(list);
      auto result = skeleton.object_list.Send(list);
      if (!result) {
        logger.LogError() << "F1 contract: Send object_list:" << result.Error();
      }
      next_send += kSendPeriod;
      ++sent;
      if (sent == kRoundCount * kCaseCount) {
        record.Event("done");
      }
    }
    std::this_thread::sleep_for(fcw_probe::kPollPeriod);
  }
  receiver.Stop();
  skeleton.StopOfferService();
  return EXIT_SUCCESS;
}

int Run(ara::log::Logger& logger, int argc, char* argv[]) {
  fcw_probe::Options options;
  if (!fcw_probe::ParseOptions(argc, argv, &options)) {
    logger.LogError() << "F1 contract: bad process arguments";
    return EXIT_FAILURE;
  }
  fcw_probe::RecordFile record(options.late ? "late.txt" : "provider.txt");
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
      "f1_contract_provider/provider/driver_warning_RPort";
  auto port = ara::core::InstanceSpecifier::Create(kDriverWarningPort);
  if (!port) {
    logger.LogError() << "F1 contract: DriverWarning port:" << port.Error();
    return EXIT_FAILURE;
  }
  WarningReceiver receiver(&logger, &record, port.Value());
  int exit_code =
      options.late ? RunLate(logger, record, receiver, options.start_delay)
                   : RunProvider(logger, record, receiver, options.start_delay);
  if (exit_code == EXIT_SUCCESS) {
    record.Event("stopped");
  }
  return exit_code;
}

}  // namespace

int main(int argc, char* argv[]) {
  if (!ara::core::Initialize()) {
    return EXIT_FAILURE;
  }
  ara::log::Logger& logger = ara::log::CreateLogger(
      "#COM", "f1-contract-provider", ara::log::LogLevel::kInfo);
  int exit_code = Run(logger, argc, argv);
  if (!ara::core::Deinitialize()) {
    return EXIT_FAILURE;
  }
  return exit_code;
}
