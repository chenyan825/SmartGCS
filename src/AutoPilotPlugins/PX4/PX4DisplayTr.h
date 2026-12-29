#pragma once

#include <QtCore/QCoreApplication>
#include <QtCore/QString>

namespace PX4DisplayTr {

/// Display-only localization for PX4 metadata strings shown on summary cards.
/// Never pass values used for parameter lookups, comparisons, or MAVLink writes.
inline QString text(const QString& raw)
{
    if (raw.isEmpty()) {
        return raw;
    }

    const QString translated = QCoreApplication::translate("PX4MetaDisplay", raw.toUtf8().constData());
    return translated.isEmpty() ? raw : translated;
}

}  // namespace PX4DisplayTr
