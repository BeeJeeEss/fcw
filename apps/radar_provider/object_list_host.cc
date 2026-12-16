// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "apps/radar_provider/object_list_host.h"

#include <cstdint>
#include <utility>

#include "ara/core/instance_specifier.h"
#include "ara/core/steady_clock.h"
#include "ara/exec/execution_client.h"

namespace fcw {
namespace provider {
namespace {

// Port z config/README.md (wzorzec dla Developerów, radar_provider).
constexpr char kObjectListPort[] = "radar_provider/provider/object_list_PPort";

// Jeden zegar z ara::core, bez przeliczania: SteadyClock ma okres 1 ns.
std::uint64_t ToNanoseconds(ara::core::SteadyClock::time_point time) {
  return static_cast<std::uint64_t>(time.time_since_epoch().count());
}

}  // namespace

ara::core::Result<ObjectListHost> ObjectListHost::Create() noexcept {
  auto specifier = ara::core::InstanceSpecifier::Create(kObjectListPort);
  if (!specifier.HasValue()) {
    return ara::core::Result<ObjectListHost>(specifier.Error());
  }
  auto skeleton =
      service::skeleton::ObjectListSkeleton::Create(specifier.Value());
  if (!skeleton.HasValue()) {
    return ara::core::Result<ObjectListHost>(skeleton.Error());
  }
  return ara::core::Result<ObjectListHost>(
      ObjectListHost(std::move(skeleton).Value()));
}

ara::core::Result<void> ObjectListHost::Offer() {
  return skeleton_.OfferService();
}

ara::core::Result<void> ObjectListHost::ReportRunning() {
  return ara::exec::ExecutionClient{}.ReportExecutionState(
      ara::exec::ExecutionState::kRunning);
}

ara::core::Result<void> ObjectListHost::Send(service::ObjectListType list) {
  // REQ-27. Znacznik czasu wysłania, tuż przed Send.
  list.timestamp_ns = ToNanoseconds(ara::core::SteadyClock::now());
  return skeleton_.object_list.Send(list);
}

void ObjectListHost::StopOffer() { skeleton_.StopOfferService(); }

}  // namespace provider
}  // namespace fcw
