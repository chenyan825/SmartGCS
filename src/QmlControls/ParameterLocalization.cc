#include "ParameterLocalization.h"

#include <bit>
#include <cmath>

#include <QtCore/QCryptographicHash>
#include <QtCore/QFile>
#include <QtCore/QJsonDocument>
#include <QtCore/QJsonObject>
#include <QtCore/QSettings>

#include "Fact.h"
#include "FactMetaData.h"

namespace {

constexpr QLatin1StringView kSettingsOrg{"SmartGCS"};
constexpr QLatin1StringView kSettingsApp{"ParameterEditor"};
constexpr QLatin1StringView kSettingsModeKey{"descriptionMode"};
constexpr QLatin1StringView kOverlayResource{":/FirmwarePlugin/PX4/PX4ParameterFactMetaData.zh_CN.json"};

QString modeToString(ParameterLocalization::Mode mode)
{
    switch (mode) {
    case ParameterLocalization::ModeEn:
        return QStringLiteral("en");
    case ParameterLocalization::ModeBilingual:
        return QStringLiteral("bi");
    case ParameterLocalization::ModeZh:
    default:
        return QStringLiteral("zh");
    }
}

ParameterLocalization::Mode modeFromString(const QString& text)
{
    const QString low = text.trimmed().toLower();
    if (low == QLatin1String("en")) {
        return ParameterLocalization::ModeEn;
    }
    if (low == QLatin1String("bi") || low == QLatin1String("bilingual")) {
        return ParameterLocalization::ModeBilingual;
    }
    return ParameterLocalization::ModeZh;
}

}  // namespace

ParameterLocalization* ParameterLocalization::instance()
{
    static ParameterLocalization* s_instance = new ParameterLocalization(nullptr);
    return s_instance;
}

ParameterLocalization::ParameterLocalization(QObject* parent)
    : QObject(parent)
{
    QSettings settings(kSettingsOrg, kSettingsApp);
    _mode = modeFromString(settings.value(kSettingsModeKey, QStringLiteral("zh")).toString());
}

QString ParameterLocalization::mode() const
{
    return modeToString(_mode);
}

void ParameterLocalization::setMode(const QString& modeText)
{
    const Mode next = modeFromString(modeText);
    if (next == _mode) {
        return;
    }
    _mode = next;
    QSettings settings(kSettingsOrg, kSettingsApp);
    settings.setValue(kSettingsModeKey, modeToString(_mode));
    emit modeChanged(modeToString(_mode));
}

QString ParameterLocalization::_normalize(const QString& text)
{
    QString out = text;
    out.replace(QLatin1String("\r\n"), QLatin1String("\n"));
    out.replace(QLatin1Char('\n'), QLatin1Char(' '));
    return out.trimmed();
}

QString ParameterLocalization::_normalizeEnumKey(const QVariant& value)
{
    if (value.typeId() == QMetaType::Double || value.typeId() == QMetaType::Float) {
        const double d = value.toDouble();
        if (std::isfinite(d) && std::floor(d) == d) {
            return QString::number(static_cast<qlonglong>(d));
        }
        return QString::number(d, 'g', 10);
    }
    bool ok = false;
    const qlonglong i = value.toLongLong(&ok);
    if (ok) {
        return QString::number(i);
    }
    return value.toString().trimmed();
}

void ParameterLocalization::_ensureLoaded() const
{
    if (_loaded) {
        return;
    }
    _loaded = true;

    QFile file(kOverlayResource);
    if (!file.open(QIODevice::ReadOnly)) {
        return;
    }
    QJsonParseError err;
    const QJsonDocument doc = QJsonDocument::fromJson(file.readAll(), &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject()) {
        return;
    }

    const QJsonObject root = doc.object();
    const QJsonObject groups = root.value(QLatin1String("groups")).toObject();
    _groupsZh.reserve(groups.size());
    for (auto it = groups.constBegin(); it != groups.constEnd(); ++it) {
        const QString val = it.value().toString().trimmed();
        if (!val.isEmpty()) {
            _groupsZh.insert(it.key(), val);
        }
    }

    const QJsonObject params = root.value(QLatin1String("params")).toObject();
    _paramsZh.reserve(params.size());
    for (auto it = params.constBegin(); it != params.constEnd(); ++it) {
        const QJsonObject obj = it.value().toObject();
        ParamEntry entry;
        entry.enHash = obj.value(QLatin1String("h")).toString().trimmed();
        entry.shortZh = obj.value(QLatin1String("s")).toString().trimmed();
        entry.longZh = obj.value(QLatin1String("l")).toString().trimmed();

        const QJsonObject vals = obj.value(QLatin1String("v")).toObject();
        for (auto vit = vals.constBegin(); vit != vals.constEnd(); ++vit) {
            entry.enumZhByValue.insert(vit.key(), vit.value().toString().trimmed());
        }

        const QJsonObject bms = obj.value(QLatin1String("b")).toObject();
        for (auto bit = bms.constBegin(); bit != bms.constEnd(); ++bit) {
            entry.bitmaskZhByIndex.insert(bit.key(), bit.value().toString().trimmed());
        }

        if (!entry.shortZh.isEmpty() && !entry.enHash.isEmpty()) {
            _paramsZh.insert(it.key(), std::move(entry));
        }
    }
    _groupsZh.squeeze();
    _paramsZh.squeeze();
}

const ParameterLocalization::CachedFactLookup& ParameterLocalization::_lookupFact(const Fact* fact) const
{
    static const CachedFactLookup kMissing{{}, QStringLiteral("missing"), nullptr};
    if (!fact) {
        return kMissing;
    }
    auto cachedIt = _factCache.constFind(fact);
    if (cachedIt != _factCache.constEnd()) {
        return cachedIt.value();
    }

    _ensureLoaded();
    CachedFactLookup rec;
    rec.enHash = computeEnHash(fact);
    const auto it = _paramsZh.constFind(fact->name());
    if (it == _paramsZh.constEnd()) {
        rec.status = QStringLiteral("missing");
    } else if (it->enHash != rec.enHash) {
        rec.status = QStringLiteral("stale");
    } else {
        rec.status = QStringLiteral("zh");
        rec.entry = &(*it);
    }

    auto inserted = _factCache.insert(fact, rec);
    connect(fact, &QObject::destroyed, this, [this, fact]() {
        _factCache.remove(fact);
    });
    return inserted.value();
}

QString ParameterLocalization::computeEnHash(const Fact* fact) const
{
    if (!fact) {
        return {};
    }

    QStringList parts;
    parts.append(_normalize(fact->shortDescription()));
    parts.append(_normalize(fact->longDescription()));

    const QVariantList enumVals = fact->enumValues();
    const QStringList enumStrs = fact->enumStrings();
    QStringList valParts;
    if (enumVals.size() == enumStrs.size()) {
        valParts.reserve(enumVals.size());
        for (qsizetype i = 0; i < enumVals.size(); ++i) {
            const QString desc = _normalize(enumStrs.at(i));
            if (!desc.isEmpty()) {
                valParts.append(_normalizeEnumKey(enumVals.at(i)) + QLatin1Char(':') + desc);
            }
        }
    }
    parts.append(valParts.join(QLatin1Char('|')));

    const QVariantList bmVals = fact->bitmaskValues();
    const QStringList bmStrs = fact->bitmaskStrings();
    QStringList bmParts;
    if (bmVals.size() == bmStrs.size()) {
        bmParts.reserve(bmVals.size());
        for (qsizetype i = 0; i < bmVals.size(); ++i) {
            const QString desc = _normalize(bmStrs.at(i));
            if (!desc.isEmpty()) {
                const quint64 mask = bmVals.at(i).toULongLong();
                const int bitIdx = mask != 0 ? std::countr_zero(mask) : static_cast<int>(i);
                bmParts.append(QString::number(bitIdx) + QLatin1Char(':') + desc);
            }
        }
    }
    parts.append(bmParts.join(QLatin1Char('|')));

    const QByteArray joined = parts.join(QChar(0)).toUtf8();
    const QByteArray digest = QCryptographicHash::hash(joined, QCryptographicHash::Sha1).toHex();
    return QString::fromLatin1(digest.left(8));
}

const ParameterLocalization::ParamEntry* ParameterLocalization::_verifiedEntry(const Fact* fact, QString* outStatus) const
{
    const CachedFactLookup& rec = _lookupFact(fact);
    if (outStatus) {
        *outStatus = rec.status;
    }
    return rec.entry;
}

QString ParameterLocalization::translationStatus(const Fact* fact) const
{
    QString st;
    (void)_verifiedEntry(fact, &st);
    return st;
}

QString ParameterLocalization::groupName(const QString& rawGroup) const
{
    if (rawGroup.isEmpty()) {
        return rawGroup;
    }
    _ensureLoaded();
    const QString zh = _groupsZh.value(rawGroup);
    if (zh.isEmpty() || _mode == ModeEn) {
        return rawGroup;
    }
    if (_mode == ModeBilingual && zh != rawGroup) {
        return QStringLiteral("%1 (%2)").arg(zh, rawGroup);
    }
    return zh;
}

QString ParameterLocalization::shortDescription(const Fact* fact) const
{
    if (!fact) {
        return {};
    }
    const QString en = fact->shortDescription();
    if (_mode == ModeEn) {
        return en;
    }
    const ParamEntry* entry = _verifiedEntry(fact);
    if (!entry || entry->shortZh.isEmpty()) {
        return en;
    }
    if (_mode == ModeBilingual && !en.isEmpty() && entry->shortZh != en) {
        return QStringLiteral("%1  |  %2").arg(entry->shortZh, en);
    }
    return entry->shortZh;
}

QString ParameterLocalization::longDescription(const Fact* fact) const
{
    if (!fact) {
        return {};
    }
    const QString en = fact->longDescription();
    if (_mode == ModeEn) {
        return en;
    }
    const ParamEntry* entry = _verifiedEntry(fact);
    if (!entry || entry->longZh.isEmpty()) {
        return en;
    }
    if (_mode == ModeBilingual && !en.isEmpty() && entry->longZh != en) {
        return QStringLiteral("%1\n\n%2").arg(entry->longZh, en);
    }
    return entry->longZh;
}

QStringList ParameterLocalization::enumStrings(const Fact* fact) const
{
    if (!fact) {
        return {};
    }
    const QStringList enList = fact->enumStrings();
    if (_mode == ModeEn || enList.isEmpty()) {
        return enList;
    }
    const ParamEntry* entry = _verifiedEntry(fact);
    if (!entry || entry->enumZhByValue.isEmpty()) {
        return enList;
    }
    const QVariantList vals = fact->enumValues();
    if (vals.size() != enList.size()) {
        return enList;
    }
    QStringList out;
    out.reserve(enList.size());
    for (qsizetype i = 0; i < enList.size(); ++i) {
        const QString key = _normalizeEnumKey(vals.at(i));
        const QString zh = entry->enumZhByValue.value(key);
        const QString en = enList.at(i);
        if (zh.isEmpty()) {
            out.append(en);
        } else if (_mode == ModeBilingual && zh != en) {
            out.append(QStringLiteral("%1 (%2)").arg(zh, en));
        } else {
            out.append(zh);
        }
    }
    return out;
}

QString ParameterLocalization::enumStringValue(Fact* fact) const
{
    if (!fact) {
        return {};
    }
    const QStringList list = enumStrings(fact);
    const int idx = fact->enumIndex();
    if (idx >= 0 && idx < list.size()) {
        return list.at(idx);
    }
    return fact->enumStringValue();
}

QStringList ParameterLocalization::bitmaskStrings(const Fact* fact) const
{
    if (!fact) {
        return {};
    }
    const QStringList enList = fact->bitmaskStrings();
    if (_mode == ModeEn || enList.isEmpty()) {
        return enList;
    }
    const ParamEntry* entry = _verifiedEntry(fact);
    if (!entry || entry->bitmaskZhByIndex.isEmpty()) {
        return enList;
    }
    const QVariantList bmVals = fact->bitmaskValues();
    QStringList out;
    out.reserve(enList.size());
    for (qsizetype i = 0; i < enList.size(); ++i) {
        const quint64 mask = i < bmVals.size() ? bmVals.at(i).toULongLong() : (1ULL << i);
        const int bitIdx = mask != 0 ? std::countr_zero(mask) : static_cast<int>(i);
        const QString zh = entry->bitmaskZhByIndex.value(QString::number(bitIdx));
        const QString en = enList.at(i);
        if (zh.isEmpty()) {
            out.append(en);
        } else if (_mode == ModeBilingual && zh != en) {
            out.append(QStringLiteral("%1 (%2)").arg(zh, en));
        } else {
            out.append(zh);
        }
    }
    return out;
}

QStringList ParameterLocalization::selectedBitmaskStrings(const Fact* fact) const
{
    if (!fact) {
        return {};
    }
    const QStringList labels = bitmaskStrings(fact);
    const QVariantList bmVals = fact->bitmaskValues();
    const quint64 curVal = fact->rawValue().toULongLong();
    QStringList selected;
    for (qsizetype i = 0; i < labels.size() && i < bmVals.size(); ++i) {
        if ((curVal & bmVals.at(i).toULongLong()) != 0) {
            selected.append(labels.at(i));
        }
    }
    return selected;
}

QString ParameterLocalization::verifiedShortZh(const Fact* fact) const
{
    const ParamEntry* entry = _verifiedEntry(fact);
    return entry ? entry->shortZh : QString();
}

QString ParameterLocalization::verifiedLongZh(const Fact* fact) const
{
    const ParamEntry* entry = _verifiedEntry(fact);
    return entry ? entry->longZh : QString();
}

bool ParameterLocalization::matchesSearch(const Fact* fact, const QRegularExpression& re, const QString& rawTerm) const
{
    if (!fact) {
        return false;
    }
    const auto hit = [&re, &rawTerm](const QString& text) -> bool {
        if (text.isEmpty()) {
            return false;
        }
        return re.isValid() ? text.contains(re) : text.contains(rawTerm, Qt::CaseInsensitive);
    };

    if (hit(fact->name()) || hit(fact->shortDescription()) || hit(fact->longDescription())) {
        return true;
    }

    _ensureLoaded();
    if (hit(_groupsZh.value(fact->group()))) {
        return true;
    }
    if (const ParamEntry* entry = _verifiedEntry(fact)) {
        if (hit(entry->shortZh) || hit(entry->longZh)) {
            return true;
        }
        for (const QString& v : entry->enumZhByValue) {
            if (hit(v)) {
                return true;
            }
        }
        for (const QString& b : entry->bitmaskZhByIndex) {
            if (hit(b)) {
                return true;
            }
        }
    }
    return false;
}
