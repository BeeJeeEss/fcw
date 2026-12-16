// Copyright 2026 Borys Strzeboński, Konrad Sawina

#include "fcw_error_domain/fcw_error_domain.h"

#include "ara/core/abort.h"

namespace fcw {
namespace error_domain {

const char* FcwErrorDomain::Message(CodeType code) const noexcept {
  // CodeType ma 32 bity. Po zawężeniu np. 257 nie może oznaczać kodu 1.
  const auto error = static_cast<Errc>(code);
  if (static_cast<CodeType>(error) == code) {
    switch (error) {
      case Errc::kInvalidDistance:
        return "Niepoprawna odleglosc obiektu";
      case Errc::kInvalidRelSpeed:
        return "Niepoprawna predkosc wzgledna";
      case Errc::kInvalidQuality:
        return "Jakosc obiektu poza zakresem 0-100%";
      case Errc::kLowQuality:
        return "Jakosc obiektu ponizej progu";
      case Errc::kTooManyObjects:
        return "Za duzo obiektow na liscie";
      case Errc::kStaleTimestamp:
        return "Znacznik czasu listy nie wzrosl";
      case Errc::kAllObjectsInvalid:
        return "Wszystkie obiekty na liscie sa niepoprawne";
      case Errc::kScenarioFileOpenFailed:
        return "Nie mozna otworzyc pliku scenariusza";
      case Errc::kScenarioFileReadFailed:
        return "Nie mozna odczytac pliku scenariusza";
      case Errc::kScenarioInvalidText:
        return "Niepoprawne kodowanie tekstu lub koniec wiersza scenariusza";
      case Errc::kScenarioInvalidHeader:
        return "Niepoprawny naglowek scenariusza";
      case Errc::kScenarioInvalidColumns:
        return "Brakujace lub niepoprawne nazwy kolumn scenariusza";
      case Errc::kScenarioInvalidRow:
        return "Niepoprawny wiersz danych scenariusza";
      case Errc::kScenarioInvalidNumber:
        return "Niepoprawna liczba lub liczba poza zakresem w scenariuszu";
      case Errc::kScenarioInvalidFrameTime:
        return "Niepoprawny czas ramki scenariusza";
      case Errc::kScenarioRowCountMismatch:
        return "Liczba wierszy scenariusza niezgodna z naglowkiem";
      case Errc::kScenarioNoFrames:
        return "Brak ramek w scenariuszu";
      case Errc::kMissingArgument:
        return "Brak argumentu wiersza polecen";
      case Errc::kInvalidArgument:
        return "Niepoprawny argument wiersza polecen";
    }
  }
  return "Nieznany blad FCW";
}

void FcwErrorDomain::ThrowAsException(
    const ara::core::ErrorCode& code) const noexcept {
  ara::core::Abort(Message(code.Value()));
}

}  // namespace error_domain
}  // namespace fcw
