// Copyright 2026 Borys Strzeboński, Konrad Sawina

#ifndef APPS_FCW_CONSUMER_OBJECT_LIST_RECEIVER_H_
#define APPS_FCW_CONSUMER_OBJECT_LIST_RECEIVER_H_

#include <cstdint>
#include <memory>
#include <vector>

#include "ara/core/result.h"
#include "fcw_core/types.h"

namespace fcw {
namespace consumer {

// REQ-23. Wyszukanie ObjectList, subskrypcja i odbiór list. Nagłówek nie
// dołącza ara::com (D-030). Handlery CAPI tylko zapisują dane i budzą
// WaitUntil(). Wszystkie metody wolno wołać tylko z wątku main. Czas to
// ara::core::SteadyClock w ns.
class ObjectListReceiver {
 public:
  static ara::core::Result<ObjectListReceiver> Create();

  // Po StartFinding() najpierw trzeba wywołać Stop().
  ~ObjectListReceiver();
  ObjectListReceiver(ObjectListReceiver&& other) noexcept;
  ObjectListReceiver& operator=(ObjectListReceiver&& other) = delete;
  ObjectListReceiver(const ObjectListReceiver&) = delete;
  ObjectListReceiver& operator=(const ObjectListReceiver&) = delete;

  // Także po błędzie TryConnect().
  ara::core::Result<void> StartFinding();

  // Czeka na zdarzenie z CAPI, ale nie dłużej niż do deadline_ns.
  void WaitUntil(std::uint64_t deadline_ns);

  // Jeden krok łączenia. true tylko w kroku, w którym powstała subskrypcja.
  // Od zgłoszenia usługi do próby mija co najmniej kCyclePeriodMs, więc
  // próby nie są częstsze (D-032). Po błędzie nie ma proxy ani wyszukiwania.
  ara::core::Result<bool> TryConnect(std::uint64_t now_ns);

  // REQ-20. Dopisuje nowe listy w kolejności nadejścia. Brak danych nie jest
  // błędem. Po błędzie listy już dopisane są ważne.
  ara::core::Result<void> TakeLists(std::vector<core::ObjectList>& lists);

  // Architektura 4.5. Proxy istnieje do zniszczenia obiektu.
  ara::core::Result<void> Stop();

 private:
  class Impl;

  explicit ObjectListReceiver(std::unique_ptr<Impl> impl) noexcept;

  std::unique_ptr<Impl> impl_;
};

}  // namespace consumer
}  // namespace fcw

#endif  // APPS_FCW_CONSUMER_OBJECT_LIST_RECEIVER_H_
