#pragma once

#include <QString>

namespace caelestia::services::lyricsromanization {

// True when this build has ICU transliteration available.
bool available();

// Transform only the requested South Asian scripts, preserving all other text.
QString romanize(const QString& text);

} // namespace caelestia::services::lyricsromanization
