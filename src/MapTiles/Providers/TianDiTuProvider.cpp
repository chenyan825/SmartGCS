#include "TianDiTuProvider.h"

#include "AppSettings.h"
#include "SettingsManager.h"

QString TianDiTuProvider::_getURL(int x, int y, int zoom) const
{
    const QString token = SettingsManager::instance()->appSettings()->tiandituToken()->rawValue().toString().trimmed();
    return tileUrlForKey(token, x, y, zoom).toString(QUrl::FullyEncoded);
}

QUrl TianDiTuProvider::tileUrlForKey(const QString& key, int x, int y, int zoom) const
{
    if (key.isEmpty()) {
        return {};
    }

    return QUrl(_mapUrl.arg(_getServerNum(x, y, 8)).arg(_mapType).arg(x).arg(y).arg(zoom).arg(QString::fromLatin1(QUrl::toPercentEncoding(key))));
}
