// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "apps/fcw_consumer/object_list_receiver.h"

#include <chrono>
#include <condition_variable>
#include <cstddef>
#include <memory>
#include <mutex>
#include <thread>
#include <utility>
#include <vector>

#include "apps/fcw_consumer/type_conversion.h"
#include "ara/com/com_error_domain.h"
#include "ara/com/types.h"
#include "ara/core/instance_specifier.h"
#include "ara/core/optional.h"
#include "ara/core/steady_clock.h"
#include "fcw/service/objectlist_proxy.h"
#include "fcw_core/constants.h"

namespace fcw {
namespace consumer {
namespace {

using service::proxy::ObjectListProxy;
using Handle = ObjectListProxy::HandleType;
using Handles = ara::com::ServiceHandleContainer<Handle>;
using VoidResult = ara::core::Result<void>;

constexpr char kObjectListPort[] = "fcw_consumer/consumer/object_list_RPort";

// Czas od zgłoszenia usługi do StopFindService (F1-09). Wątek CAPI kończy
// w tym czasie obsługę zgłoszenia. StopFindService w jej trakcie może się
// z nim zakleszczyć.
constexpr std::uint64_t kFindSettleNs = core::kCyclePeriodMs * 1000000U;
constexpr int kUnsubscribeGraceMs = 150;

// Wspólne z wątkiem CAPI. Handlery trzymają shared_ptr, bo CAPI może wołać
// je jeszcze chwilę po wyłączeniu.
struct SharedState {
  std::mutex mutex;
  std::condition_variable wake;
  bool has_data = false;
  bool has_report = false;
  Handles handles;  // Z ostatniego zgłoszenia wyszukiwania.
};

}  // namespace

class ObjectListReceiver::Impl {
 public:
  explicit Impl(ara::core::InstanceSpecifier port) : port_(std::move(port)) {}

  VoidResult StartFinding() {
    candidate_.reset();
    const std::shared_ptr<SharedState> state = state_;
    // Handler może zadziałać jeszcze w StartFindService, w tym wątku, więc
    // mutex musi być tu wolny.
    auto started = ObjectListProxy::StartFindService(
        [state](const Handles& handles, const ara::com::FindServiceHandle&) {
          {
            const std::lock_guard<std::mutex> lock(state->mutex);
            state->handles = handles;
            state->has_report = true;
          }
          state->wake.notify_one();
        },
        port_);
    if (!started.HasValue()) {
      return VoidResult::FromError(started.Error());
    }
    find_handle_.emplace(std::move(started).Value());
    return {};
  }

  void WaitUntil(std::uint64_t deadline_ns) {
    using ara::core::SteadyClock;
    const SteadyClock::time_point deadline{SteadyClock::duration(
        static_cast<SteadyClock::duration::rep>(deadline_ns))};
    std::unique_lock<std::mutex> lock(state_->mutex);
    while (!state_->has_data && !state_->has_report) {
      if (state_->wake.wait_until(lock, deadline) == std::cv_status::timeout) {
        return;
      }
    }
  }

  ara::core::Result<bool> TryConnect(std::uint64_t now_ns) {
    using Result = ara::core::Result<bool>;
    if (TakeReport()) {
      candidate_since_ns_ = now_ns;
      return Result::FromValue(false);
    }
    if (!candidate_ || now_ns - candidate_since_ns_ < kFindSettleNs) {
      return Result::FromValue(false);
    }
    StopFinding();
    const Handle handle = *candidate_;
    candidate_.reset();
    const VoidResult connected = Connect(handle);
    if (!connected.HasValue()) {
      return Result::FromError(connected.Error());
    }
    return Result::FromValue(true);
  }

  VoidResult TakeLists(std::vector<core::ObjectList>& lists) {
    {
      // Przed GetNewSamples. Próbka, która przyjdzie później, obudzi pętlę
      // jeszcze raz.
      const std::lock_guard<std::mutex> lock(state_->mutex);
      if (!state_->has_data) {
        return {};
      }
      state_->has_data = false;
    }
    if (!proxy_) {
      return {};
    }
    const auto taken = proxy_->object_list.GetNewSamples(
        [&lists](
            const ara::com::SamplePtr<const service::ObjectListType>& sample) {
          lists.push_back(ToObjectList(*sample));
        },
        kMaxSampleCount);
    // Pusta kolejka też daje kMaxSamplesReached.
    if (!taken.HasValue() &&
        taken.Error() != ara::com::ComErrc::kMaxSamplesReached) {
      return VoidResult::FromError(taken.Error());
    }
    return {};
  }

  VoidResult Stop() {
    // Zgłoszonej usługi nie wolno tu zatrzymywać przez StopFindService
    // (architektura 4.1): nadawca często znika w tej samej chwili.
    static_cast<void>(TakeReport());
    if (candidate_) {
      find_handle_.reset();
      candidate_.reset();
    }
    StopFinding();
    if (!proxy_ || !receiving_) {
      return {};
    }
    receiving_ = false;
    VoidResult unset = proxy_->object_list.UnsetReceiveHandler();
    // D-038: daj CAPI czas na obsłużenie odpowiedzi z StopOffer Providera,
    // zanim Unsubscribe usunie subskrypcję używaną przy tej odpowiedzi.
    std::this_thread::sleep_for(std::chrono::milliseconds(kUnsubscribeGraceMs));
    proxy_->object_list.Unsubscribe();
    return unset;
  }

 private:
  // Więcej list, niż przychodzi do chwili timeoutu (architektura, sekcja 5).
  static constexpr std::size_t kMaxSampleCount =
      core::kDataTimeoutMs / core::kCyclePeriodMs + 1;

  // Zwraca true, gdy było nowe zgłoszenie. Pusta lista oznacza, że usługi
  // nie ma i trzeba czekać dalej.
  bool TakeReport() {
    const std::lock_guard<std::mutex> lock(state_->mutex);
    if (!state_->has_report) {
      return false;
    }
    state_->has_report = false;
    candidate_.reset();
    if (!state_->handles.empty()) {
      candidate_.emplace(state_->handles.front());
    }
    return true;
  }

  void StopFinding() {
    if (!find_handle_) {
      return;
    }
    ObjectListProxy::StopFindService(*find_handle_);
    find_handle_.reset();
    // Zgłoszenie z chwili zatrzymywania nie może budzić pętli po połączeniu.
    const std::lock_guard<std::mutex> lock(state_->mutex);
    state_->has_report = false;
  }

  VoidResult Connect(const Handle& handle) {
    auto created = ObjectListProxy::Create(handle);
    if (!created.HasValue()) {
      return VoidResult::FromError(created.Error());
    }
    proxy_.emplace(std::move(created).Value());
    const std::shared_ptr<SharedState> state = state_;
    VoidResult result = proxy_->object_list.SetReceiveHandler([state]() {
      {
        const std::lock_guard<std::mutex> lock(state->mutex);
        state->has_data = true;
      }
      state->wake.notify_one();
    });
    if (result.HasValue()) {
      result = proxy_->object_list.Subscribe(kMaxSampleCount);
    }
    if (!result.HasValue()) {
      // Subscribe po błędzie może zostawić w CAPI wskaźnik na event.
      // Unsubscribe go usuwa, a bez subskrypcji nic nie robi.
      proxy_->object_list.Unsubscribe();
      proxy_.reset();
      return result;
    }
    receiving_ = true;
    return {};
  }

  const ara::core::InstanceSpecifier port_;
  const std::shared_ptr<SharedState> state_ = std::make_shared<SharedState>();
  ara::core::Optional<ara::com::FindServiceHandle> find_handle_;
  ara::core::Optional<Handle> candidate_;
  std::uint64_t candidate_since_ns_ = 0;
  ara::core::Optional<ObjectListProxy> proxy_;
  bool receiving_ = false;
};

ara::core::Result<ObjectListReceiver> ObjectListReceiver::Create() {
  using Result = ara::core::Result<ObjectListReceiver>;
  const auto port = ara::core::InstanceSpecifier::Create(kObjectListPort);
  if (!port.HasValue()) {
    return Result::FromError(port.Error());
  }
  return Result::FromValue(
      ObjectListReceiver(std::make_unique<Impl>(port.Value())));
}

ObjectListReceiver::ObjectListReceiver(std::unique_ptr<Impl> impl) noexcept
    : impl_(std::move(impl)) {}

ObjectListReceiver::ObjectListReceiver(ObjectListReceiver&& other) noexcept
    : impl_(std::move(other.impl_)) {}

ObjectListReceiver::~ObjectListReceiver() = default;

ara::core::Result<void> ObjectListReceiver::StartFinding() {
  return impl_->StartFinding();
}

void ObjectListReceiver::WaitUntil(std::uint64_t deadline_ns) {
  impl_->WaitUntil(deadline_ns);
}

ara::core::Result<bool> ObjectListReceiver::TryConnect(std::uint64_t now_ns) {
  return impl_->TryConnect(now_ns);
}

ara::core::Result<void> ObjectListReceiver::TakeLists(
    std::vector<core::ObjectList>& lists) {
  return impl_->TakeLists(lists);
}

ara::core::Result<void> ObjectListReceiver::Stop() { return impl_->Stop(); }

}  // namespace consumer
}  // namespace fcw
