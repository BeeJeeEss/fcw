// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include <signal.h>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iomanip>
#include <limits>
#include <locale>
#include <memory>
#include <mutex>
#include <thread>
#include <utility>

#include "ara/com/com_error_domain.h"
#include "ara/core/initialization.h"
#include "ara/core/instance_specifier.h"
#include "ara/core/steady_clock.h"
#include "ara/exec/execution_client.h"
#include "fcw/service/driverwarning_proxy.h"
#include "fcw/service/objectlist_proxy.h"

namespace {

using Clock = ara::core::SteadyClock;
using Milliseconds = std::chrono::milliseconds;
using fcw::service::DriverWarningType;
using fcw::service::ObjectListType;
using fcw::service::proxy::DriverWarningProxy;
using fcw::service::proxy::ObjectListProxy;

constexpr Milliseconds kPollPeriod{2};
constexpr Milliseconds kUnsubscribeDelay{150};
constexpr std::size_t kSampleCapacity = 512;
constexpr auto kObjectPort = "fcw_test_receiver/receiver/object_list_RPort";
constexpr auto kWarningPort = "fcw_test_receiver/receiver/driver_warning_RPort";

static_assert(ATOMIC_BOOL_LOCK_FREE == 2, "SIGTERM requires a lock-free flag");
std::atomic_bool stop_requested{false};

void HandleSigterm(int /*signal*/) {
  stop_requested.store(true, std::memory_order_relaxed);
}

Clock::rep NowNs() { return Clock::now().time_since_epoch().count(); }

template <class T>
bool Check(const ara::core::Result<T>& result, const char* operation) {
  if (result.HasValue()) {
    return true;
  }
  const auto message = result.Error().Message();
  std::fprintf(stderr, "fcw_test_receiver: %s: %.*s\n", operation,
               static_cast<int>(message.size()), message.data());
  return false;
}

template <class Member, class Callback>
bool Drain(Member& member, std::atomic_bool& pending, Callback callback,
           const char* operation) {
  if (!pending.exchange(false, std::memory_order_acq_rel)) {
    return true;
  }
  const auto result =
      member.GetNewSamples(std::move(callback), kSampleCapacity);
  // A notification can overlap the previous drain, leaving an empty queue.
  return result.CheckError(ara::com::ComErrc::kMaxSamplesReached) ||
         Check(result, operation);
}

std::uint64_t DoubleBits(const double& value) {
  static_assert(sizeof(value) == sizeof(std::uint64_t) &&
                    std::numeric_limits<double>::is_iec559,
                "Capture requires IEEE 754 binary64");
  std::uint64_t bits = 0;
  std::memcpy(&bits, &value, sizeof(bits));
  return bits;
}

void Marker(std::ostream& csv, const char* kind) {
  csv << kind << ',' << NowNs() << ",,,,,,,\n";
  csv.flush();
}

void WriteObjects(std::ostream& csv, const ObjectListType& list) {
  const auto receive_ns = NowNs();
  const auto timestamp_ns = list.timestamp_ns;
  csv << "object_list," << receive_ns << ',' << timestamp_ns << ",,,,,,"
      << list.objects.size() << '\n';
  for (const auto& object : list.objects) {
    csv << "object," << receive_ns << ',' << timestamp_ns << ",," << object.id
        << ',' << std::hex << std::setfill('0') << std::setw(16)
        << DoubleBits(object.distance_m) << ',' << std::setw(16)
        << DoubleBits(object.rel_speed_mps) << std::dec << ','
        << static_cast<unsigned>(object.quality_pct) << ",\n";
  }
}

void WriteWarning(std::ostream& csv, const char* kind,
                  const DriverWarningType& warning) {
  csv << kind << ',' << NowNs() << ',' << warning.source_timestamp_ns << ','
      << static_cast<unsigned>(warning.level) << ",,,,,\n";
}

// The CAPI callback only hands off service handles. All proxy calls and CSV
// writes run on the main thread. The proxies stay alive through peer restarts.
template <class Proxy>
class Discovery {
 public:
  bool Start(const char* port) {
    const auto specifier = ara::core::InstanceSpecifier::Create(port);
    if (!Check(specifier, port)) {
      return false;
    }
    const auto found = Proxy::StartFindService(
        [state = state_](Handles handles, const ara::com::FindServiceHandle&) {
          const std::lock_guard<std::mutex> lock{state->mutex};
          state->ever_offered = state->ever_offered || !handles.empty();
          state->handles = std::move(handles);
        },
        specifier.Value());
    if (!Check(found, port)) {
      return false;
    }
    find_handle_ = std::make_unique<ara::com::FindServiceHandle>(found.Value());
    return true;
  }

  bool Connect(std::unique_ptr<Proxy>* proxy) {
    if (*proxy != nullptr) {
      return true;
    }

    Handles handles;
    {
      const std::lock_guard<std::mutex> lock{state_->mutex};
      handles = state_->handles;
    }
    if (handles.empty()) {
      saw_service_ = false;
      return true;
    }
    // Leave one poll for the CAPI availability callback to return.
    if (!saw_service_) {
      saw_service_ = true;
      return true;
    }
    if (stop_requested.load(std::memory_order_relaxed)) {
      return true;
    }
    Stop();
    // A search started after both services are offered returns one handle per
    // service: CAPI matches the version and instance ID, but not the service
    // ID. Each handle still leads to the service of this Proxy.
    if (!std::all_of(handles.begin(), handles.end(),
                     [&handles](const auto& handle) {
                       return handle == handles.front();
                     })) {
      std::fprintf(stderr, "fcw_test_receiver: ambiguous service discovery\n");
      return false;
    }
    auto created = Proxy::Create(handles.front());
    if (!Check(created, "Proxy::Create")) {
      return false;
    }
    *proxy = std::make_unique<Proxy>(std::move(created).Value());
    return true;
  }

  bool EverOffered() const {
    const std::lock_guard<std::mutex> lock{state_->mutex};
    return state_->ever_offered;
  }

  // Stopping a search can deadlock while an offered service disappears. Once
  // connected, the search is already stopped.
  bool FoundButNotConnected() const {
    return find_handle_ != nullptr && EverOffered();
  }

  void StopIfUnseen() {
    if (!EverOffered()) {
      Stop();
    }
  }

 private:
  void Stop() {
    if (find_handle_ != nullptr) {
      Proxy::StopFindService(*find_handle_);
      find_handle_.reset();
    }
  }

  using Handles = ara::com::ServiceHandleContainer<typename Proxy::HandleType>;
  struct State {
    std::mutex mutex;
    Handles handles;
    bool ever_offered = false;
  };
  std::shared_ptr<State> state_ = std::make_shared<State>();
  std::unique_ptr<ara::com::FindServiceHandle> find_handle_;
  bool saw_service_ = false;
};

class Receiver {
 public:
  explicit Receiver(std::ostream& csv) : csv_{csv} {}

  bool Run(Milliseconds delay) {
    const auto start = Clock::now() + delay;
    while (!stop_requested.load(std::memory_order_relaxed) &&
           Clock::now() < start) {
      std::this_thread::sleep_for(kPollPeriod);
    }
    if (!stop_requested.load(std::memory_order_relaxed)) {
      Marker(csv_, "capture_start");
      const bool started =
          warnings_.Start(kWarningPort) && objects_.Start(kObjectPort);
      bool ok = started;
      while (!stop_requested.load(std::memory_order_relaxed) && ok) {
        ok = Poll();
        std::this_thread::sleep_for(kPollPeriod);
      }
      if (ok) {
        Marker(csv_, "capture_stop");
      }
      if (ok && object_started_) {
        // FindService cannot tell ObjectList from DriverWarning here, while
        // the subscription ends when the Provider withdraws its service.
        Marker(csv_, object_proxy_->object_list.IsSubscribed()
                         ? "object_available"
                         : "object_unavailable");
      }
      const bool handlers_removed = RemoveHandlers();
      // A search left running aborts the process in Deinitialize().
      if (!warnings_.FoundButNotConnected() &&
          !objects_.FoundButNotConnected()) {
        warnings_.StopIfUnseen();
        objects_.StopIfUnseen();
      }
      if (warning_started_ || object_started_) {
        std::this_thread::sleep_for(kUnsubscribeDelay);
      }
      if (warning_started_) {
        warning_proxy_->driver_warning.Unsubscribe();
      }
      if (object_started_) {
        object_proxy_->object_list.Unsubscribe();
      }
      ok = ok && handlers_removed;
      if (ok) {
        Marker(csv_, "capture_end");
      }
      csv_.flush();
      return ok && csv_.good();
    }
    return true;
  }

 private:
  bool Poll() {
    if (!warnings_.Connect(&warning_proxy_) ||
        !objects_.Connect(&object_proxy_)) {
      return false;
    }
    if (warning_proxy_ != nullptr && !PollWarnings()) {
      return false;
    }
    if (object_proxy_ != nullptr && !PollObjects()) {
      return false;
    }
    return csv_.good();
  }

  bool RemoveHandlers() {
    bool warnings_removed = true;
    bool objects_removed = true;
    if (warning_handler_) {
      warnings_removed =
          Check(warning_proxy_->driver_warning.UnsetReceiveHandler(),
                "UnsetReceiveHandler DriverWarning");
    }
    if (object_handler_) {
      objects_removed = Check(object_proxy_->object_list.UnsetReceiveHandler(),
                              "UnsetReceiveHandler ObjectList");
    }
    return warnings_removed && objects_removed;
  }

  template <class Member>
  static bool InstallHandler(Member& member,
                             const std::shared_ptr<std::atomic_bool>& pending,
                             const char* operation) {
    return Check(member.SetReceiveHandler([pending] {
      pending->store(true, std::memory_order_release);
    }),
                 operation);
  }

  bool PollWarnings() {
    auto& field = warning_proxy_->driver_warning;
    if (!warning_started_) {
      warning_handler_ = InstallHandler(field, warning_pending_,
                                        "SetReceiveHandler DriverWarning");
      if (!warning_handler_) {
        return false;
      }
      if (!Check(field.Subscribe(kSampleCapacity), "Subscribe DriverWarning")) {
        return false;
      }
      Marker(csv_, "warning_subscribe");
      get_ = field.Get();
      warning_started_ = true;
    }
    const bool was_subscribed = warning_subscribed_;
    RecordState(field.IsSubscribed(), &warning_subscribed_,
                "warning_subscribed", "warning_unsubscribed");
    if (!was_subscribed && warning_subscribed_ && get_.valid() &&
        !get_.is_ready()) {
      // The first request may have gone to a Consumer that had just been
      // killed but was still offered. Such a request is never answered.
      get_ = field.Get();
    }
    if (get_.valid() && get_.is_ready()) {
      const auto warning = get_.GetResult();
      if (!Check(warning, "Get DriverWarning")) {
        return false;
      }
      WriteWarning(csv_, "get", warning.Value());
    }
    return Drain(
        field, *warning_pending_,
        [this](const auto& sample) { WriteWarning(csv_, "warning", *sample); },
        "GetNewSamples DriverWarning");
  }

  bool PollObjects() {
    auto& event = object_proxy_->object_list;
    if (!object_started_) {
      object_handler_ = InstallHandler(event, object_pending_,
                                       "SetReceiveHandler ObjectList");
      if (!object_handler_) {
        return false;
      }
      if (!Check(event.Subscribe(kSampleCapacity), "Subscribe ObjectList")) {
        return false;
      }
      object_started_ = true;
    }
    RecordState(event.IsSubscribed(), &object_subscribed_, "object_subscribed",
                "object_unsubscribed");
    return Drain(
        event, *object_pending_,
        [this](const auto& sample) { WriteObjects(csv_, *sample); },
        "GetNewSamples ObjectList");
  }

  void RecordState(bool subscribed, bool* previous, const char* on,
                   const char* off) {
    if (*previous != subscribed) {
      Marker(csv_, subscribed ? on : off);
      *previous = subscribed;
    }
  }

  std::ostream& csv_;
  Discovery<DriverWarningProxy> warnings_;
  Discovery<ObjectListProxy> objects_;
  std::unique_ptr<DriverWarningProxy> warning_proxy_;
  std::unique_ptr<ObjectListProxy> object_proxy_;
  ara::core::Future<DriverWarningType> get_;
  std::shared_ptr<std::atomic_bool> warning_pending_ =
      std::make_shared<std::atomic_bool>(false);
  std::shared_ptr<std::atomic_bool> object_pending_ =
      std::make_shared<std::atomic_bool>(false);
  bool warning_handler_ = false;
  bool object_handler_ = false;
  bool warning_started_ = false;
  bool object_started_ = false;
  bool warning_subscribed_ = false;
  bool object_subscribed_ = false;
};

bool Run(const char* path, Milliseconds delay) {
  std::ofstream csv{path};
  csv.imbue(std::locale::classic());
  csv << "kind,receive_ns,timestamp_ns,level,id,distance_bits,rel_speed_bits,"
         "quality_pct,object_count\n";
  if (!csv.good()) {
    std::fprintf(stderr, "fcw_test_receiver: cannot write %s\n", path);
    return false;
  }
  const ara::exec::ExecutionClient execution;
  if (!Check(
          execution.ReportExecutionState(ara::exec::ExecutionState::kRunning),
          "ReportExecutionState")) {
    return false;
  }
  Receiver receiver{csv};
  return receiver.Run(delay);
}

}  // namespace

int main(int argc, char* argv[]) {
  // A bounded argument lets the deadline fit even after conversion to ns.
  if (argc != 5 || std::strcmp(argv[1], "--output") != 0 ||
      std::strcmp(argv[3], "--start-delay-ms") != 0 || argv[2][0] != '/' ||
      argv[4][0] == '\0' ||
      std::strspn(argv[4], "0123456789") != std::strlen(argv[4])) {
    std::fprintf(stderr,
                 "Usage: fcw_test_receiver --output /path/capture.csv "
                 "--start-delay-ms MS\n");
    return EXIT_FAILURE;
  }
  const auto delay = std::strtoll(argv[4], nullptr, 10);
  if (delay > std::numeric_limits<std::int32_t>::max()) {
    std::fprintf(stderr, "fcw_test_receiver: start delay out of range\n");
    return EXIT_FAILURE;
  }

  struct sigaction action{};
  action.sa_handler = HandleSigterm;
  if (sigemptyset(&action.sa_mask) != 0 ||
      sigaction(SIGTERM, &action, nullptr) != 0 ||
      !Check(ara::core::Initialize(), "Initialize")) {
    return EXIT_FAILURE;
  }
  const bool ran = Run(argv[2], Milliseconds{delay});
  const bool deinitialized = Check(ara::core::Deinitialize(), "Deinitialize");
  return ran && deinitialized ? EXIT_SUCCESS : EXIT_FAILURE;
}
