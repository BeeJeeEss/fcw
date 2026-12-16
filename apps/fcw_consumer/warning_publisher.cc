// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "apps/fcw_consumer/warning_publisher.h"

#include <utility>

#include "apps/fcw_consumer/type_conversion.h"
#include "ara/core/instance_specifier.h"
#include "ara/core/steady_clock.h"
#include "fcw/service/driverwarning_skeleton.h"

namespace fcw {
namespace consumer {
namespace {

using service::skeleton::DriverWarningSkeleton;

constexpr char kPort[] = "fcw_consumer/consumer/driver_warning_PPort";

}  // namespace

struct WarningPublisher::Impl {
  explicit Impl(DriverWarningSkeleton&& created)
      : skeleton(std::move(created)) {}

  DriverWarningSkeleton skeleton;
  bool offered = false;
};

ara::core::Result<WarningPublisher> WarningPublisher::Create() {
  using Result = ara::core::Result<WarningPublisher>;
  const auto port = ara::core::InstanceSpecifier::Create(kPort);
  if (!port.HasValue()) {
    return Result::FromError(port.Error());
  }
  auto skeleton = DriverWarningSkeleton::Create(port.Value());
  if (!skeleton.HasValue()) {
    return Result::FromError(skeleton.Error());
  }
  return Result::FromValue(
      WarningPublisher(std::make_unique<Impl>(std::move(skeleton).Value())));
}

WarningPublisher::WarningPublisher(std::unique_ptr<Impl> impl) noexcept
    : impl_(std::move(impl)) {}

WarningPublisher::WarningPublisher(WarningPublisher&& other) noexcept = default;

WarningPublisher::~WarningPublisher() {
  if (impl_ != nullptr) {
    StopOffer();
  }
}

ara::core::Result<void> WarningPublisher::Publish(
    core::WarningLevel level, std::uint64_t source_timestamp_ns,
    UpdateTimes* times) {
  using ara::core::SteadyClock;
  const auto warning = ToDriverWarning(level, source_timestamp_ns);
  auto& field = impl_->skeleton.driver_warning;
  const auto before = SteadyClock::now();
  const auto result = field.Update(warning);
  const auto after = SteadyClock::now();
  if (times != nullptr) {
    *times = {static_cast<std::uint64_t>(before.time_since_epoch().count()),
              static_cast<std::uint64_t>(after.time_since_epoch().count())};
  }
  return result;
}

ara::core::Result<void> WarningPublisher::Offer() {
  auto result = impl_->skeleton.OfferService();
  impl_->offered = result.HasValue();
  return result;
}

void WarningPublisher::StopOffer() {
  if (!impl_->offered) {
    return;
  }
  impl_->skeleton.StopOfferService();
  impl_->offered = false;
}

}  // namespace consumer
}  // namespace fcw
