// Copyright 2026 Borys Strzeboński, Konrad Sawina

#ifndef APPS_RADAR_PROVIDER_FRAME_CONVERSION_H_
#define APPS_RADAR_PROVIDER_FRAME_CONVERSION_H_

#include "fcw/service/impl_type_objectlisttype.h"
#include "scenario_reader/scenario_reader.h"

namespace fcw {
namespace provider {

// REQ-13, REQ-22. Zachowuje kolejność i wartości pól. Znacznik czasu
// pozostaje zerowy do chwili wysłania listy.
service::ObjectListType ToObjectList(const scenario_reader::Frame& frame);

}  // namespace provider
}  // namespace fcw

#endif  // APPS_RADAR_PROVIDER_FRAME_CONVERSION_H_
