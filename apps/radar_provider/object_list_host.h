// Copyright 2026 Borys Strzeboński, Konrad Sawina

#ifndef APPS_RADAR_PROVIDER_OBJECT_LIST_HOST_H_
#define APPS_RADAR_PROVIDER_OBJECT_LIST_HOST_H_

#include <utility>

#include "apps/radar_provider/provider_app.h"
#include "ara/core/result.h"
#include "fcw/service/objectlist_skeleton.h"

namespace fcw {
namespace provider {

// REQ-22, REQ-25, REQ-26. Adapter ara::com i ara::exec dla ProviderPort
// (D-030). Ten plik i main.cc to jedyne miejsca z nagłówkami ara::com w
// radar_provider. Błędy ara:: zwraca z kodem platformy, bo domena FCW nie ma
// kodu dla nich.
class ObjectListHost final : public ProviderPort {
 public:
  // Tworzy skeleton ObjectList z InstanceSpecifier z config/fcw. Bez
  // OfferService.
  static ara::core::Result<ObjectListHost> Create() noexcept;

  ObjectListHost(ObjectListHost&& other) = default;
  ~ObjectListHost() override = default;

  ObjectListHost(const ObjectListHost&) = delete;
  ObjectListHost& operator=(const ObjectListHost&) = delete;
  ObjectListHost& operator=(ObjectListHost&&) = delete;

  ara::core::Result<void> Offer() override;
  ara::core::Result<void> ReportRunning() override;
  ara::core::Result<void> Send(service::ObjectListType list) override;
  void StopOffer() override;

 private:
  explicit ObjectListHost(service::skeleton::ObjectListSkeleton skeleton)
      : skeleton_(std::move(skeleton)) {}

  service::skeleton::ObjectListSkeleton skeleton_;
};

}  // namespace provider
}  // namespace fcw

#endif  // APPS_RADAR_PROVIDER_OBJECT_LIST_HOST_H_
