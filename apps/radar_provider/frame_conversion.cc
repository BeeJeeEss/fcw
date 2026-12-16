// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "apps/radar_provider/frame_conversion.h"

#include "fcw/service/impl_type_radarobjecttype.h"

namespace fcw {
namespace provider {

service::ObjectListType ToObjectList(const scenario_reader::Frame& frame) {
  service::ObjectListType list{};
  list.objects.reserve(frame.objects.size());
  for (const auto& source : frame.objects) {
    service::RadarObjectType object{};
    object.id = source.id;
    object.distance_m = source.distance_m;
    object.rel_speed_mps = source.rel_speed_mps;
    object.quality_pct = source.quality_pct;
    list.objects.push_back(object);
  }
  return list;
}

}  // namespace provider
}  // namespace fcw
