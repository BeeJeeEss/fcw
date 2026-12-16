// Copyright 2026 Borys Strzeboński, Konrad Sawina

#ifndef APPS_FCW_CONSUMER_CONSUMER_APP_H_
#define APPS_FCW_CONSUMER_CONSUMER_APP_H_

#include <atomic>

#include "ara/core/result.h"
#include "ara/log/logger.h"

namespace fcw {
namespace consumer {

// REQ-14, REQ-15, REQ-20..26. Oferuje DriverWarning, zgłasza kRunning
// i przetwarza listy w wątku wywołującym, aż stop będzie true. Reaguje na
// stop najpóźniej po kCyclePeriodMs. Błąd startu albo wyszukiwania usługi ma
// już wpis w logu. Przed powrotem wycofuje ofertę i kończy odbiór.
ara::core::Result<void> RunConsumer(const std::atomic_bool& stop,
                                    ara::log::Logger& logger);

}  // namespace consumer
}  // namespace fcw

#endif  // APPS_FCW_CONSUMER_CONSUMER_APP_H_
