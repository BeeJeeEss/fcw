// Copyright 2026 Borys Strzeboński, Konrad Sawina

#ifndef APPS_FCW_CONSUMER_TYPE_CONVERSION_H_
#define APPS_FCW_CONSUMER_TYPE_CONVERSION_H_

#include <cstdint>

#include "fcw/service/impl_type_driverwarningtype.h"
#include "fcw/service/impl_type_objectlisttype.h"
#include "fcw_core/types.h"
#include "fcw_error_domain/fcw_error_domain.h"

namespace fcw {
namespace consumer {

// REQ-12. Kopiuje wszystkie obiekty bez oceny, także ponad kMaxObjects.
core::ObjectList ToObjectList(const service::ObjectListType& list);

// REQ-04, REQ-20. source_timestamp_ns to czas z ostatniej przyjętej listy,
// 0 przed pierwszą.
service::DriverWarningType ToDriverWarning(
    core::WarningLevel level, std::uint64_t source_timestamp_ns) noexcept;

// REQ-16. Rodzaj błędu bez zmian, kod ze wspólnej domeny FCW.
error_domain::FcwErrc ToFcwErrc(core::FcwError error) noexcept;

}  // namespace consumer
}  // namespace fcw

#endif  // APPS_FCW_CONSUMER_TYPE_CONVERSION_H_
