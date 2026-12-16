// Copyright 2026 Borys Strzeboński, Konrad Sawina

#ifndef APPS_RADAR_PROVIDER_ERROR_CONVERSION_H_
#define APPS_RADAR_PROVIDER_ERROR_CONVERSION_H_

#include "ara/core/error_code.h"
#include "scenario_reader/scenario_error.h"

namespace fcw {
namespace provider {

// REQ-16, REQ-27. Numer wiersza trafia do SupportData błędu FCW.
ara::core::ErrorCode ToErrorCode(scenario_reader::ScenarioError error) noexcept;

}  // namespace provider
}  // namespace fcw

#endif  // APPS_RADAR_PROVIDER_ERROR_CONVERSION_H_
