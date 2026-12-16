// Copyright 2026 Borys Strzeboński, Konrad Sawina

#ifndef LIBS_FCW_CORE_INCLUDE_FCW_CORE_EXPECTED_H_
#define LIBS_FCW_CORE_INCLUDE_FCW_CORE_EXPECTED_H_

#include <cassert>
#include <cstdlib>
#include <memory>
#include <new>
#include <utility>

namespace fcw {
namespace core {

// REQ-17, REQ-18. T albo E, bez dodatkowej alokacji. Typy muszą pozwalać
// na przeniesienie bez wyjątków. Jednostki wynikają z T i E. Po utworzeniu
// lub przeniesieniu sprawdź HasValue() przed odczytem w tym samym wątku.
template <typename T, typename E>
class Expected {
 public:
  // REQ-17, REQ-18. Z wartości T tworzy wynik poprawny, bez błędu.
  static Expected FromValue(T value) noexcept {
    return Expected(ValueTag{}, std::move(value));
  }

  // REQ-17, REQ-18. Z błędu E tworzy wynik bez wartości.
  static Expected FromError(E error) noexcept {
    return Expected(ErrorTag{}, std::move(error));
  }

  // REQ-17, REQ-18. Przenosi wartość albo błąd bez zmiany rodzaju wyniku.
  Expected(Expected&& other) noexcept : has_value_(other.has_value_) {
    // Placement new rozpoczyna życie aktywnego pola w pamięci unii.
    if (has_value_) {
      ::new (static_cast<void*>(std::addressof(value_)))
          T(std::move(other.value_));
    } else {
      ::new (static_cast<void*>(std::addressof(error_)))
          E(std::move(other.error_));
    }
  }

  // REQ-17, REQ-18. Zwalnia zasoby aktywnego wyniku, bez błędów.
  ~Expected() noexcept {
    if (has_value_) {
      value_.~T();
    } else {
      error_.~E();
    }
  }

  // REQ-17, REQ-18. Bez argumentów i błędów. True oznacza T, false E.
  bool HasValue() const noexcept {
    checked_ = true;
    return has_value_;
  }

  // REQ-17, REQ-18. Zwraca referencję do T. Wymaga HasValue() == true,
  // w przeciwnym razie asercja kończy program.
  const T& Value() const& noexcept {
    CheckAccess(true);
    return value_;
  }

  // REQ-17, REQ-18. Pozwala przenieść T po HasValue() == true.
  // Odczyt bez sprawdzenia lub z wyniku błędnego kończy się asercją.
  T&& Value() && noexcept {
    CheckAccess(true);
    return std::move(value_);
  }

  // REQ-17, REQ-18. Zwraca referencję do E. Wymaga HasValue() == false,
  // w przeciwnym razie asercja kończy program.
  const E& Error() const& noexcept {
    CheckAccess(false);
    return error_;
  }

  // REQ-17, REQ-18. Pozwala przenieść E po HasValue() == false.
  // Odczyt bez sprawdzenia lub z wyniku poprawnego kończy się asercją.
  E&& Error() && noexcept {
    CheckAccess(false);
    return std::move(error_);
  }

 private:
  struct ValueTag {};
  struct ErrorTag {};

  Expected(ValueTag, T&& value) noexcept
      : has_value_(true), value_(std::move(value)) {}
  Expected(ErrorTag, E&& error) noexcept
      : has_value_(false), error_(std::move(error)) {}

  void CheckAccess(bool want_value) const noexcept {
    if (!checked_ || has_value_ != want_value) {
      assert(false && "Check HasValue() before reading the matching result");
      std::abort();  // Także przy NDEBUG nie wolno odczytać nieaktywnego pola.
    }
  }

  const bool has_value_;
  mutable bool checked_ = false;
  union {
    T value_;
    E error_;
  };
};

}  // namespace core
}  // namespace fcw

#endif  // LIBS_FCW_CORE_INCLUDE_FCW_CORE_EXPECTED_H_
