#pragma once

#include <QtCore/QHash>
#include <QtCore/QObject>
#include <QtCore/QRegularExpression>
#include <QtCore/QString>
#include <QtCore/QStringList>

class Fact;

/// Read-only offline Chinese overlay for PX4 parameter metadata with enHash drift protection.
/// Never mutates underlying FactMetaData, MAVLink values, or original English strings.
class ParameterLocalization : public QObject
{
    Q_OBJECT

public:
    enum Mode {
        ModeZh = 0,
        ModeEn,
        ModeBilingual,
    };
    Q_ENUM(Mode)

    struct ParamEntry {
        QString enHash;
        QString shortZh;
        QString longZh;
        QHash<QString, QString> enumZhByValue;
        QHash<QString, QString> bitmaskZhByIndex;
    };

    static ParameterLocalization* instance();

    QString mode() const;
    void setMode(const QString& mode);

    /// Computes first 8 hex chars of SHA-1 matching offline generator script.
    QString computeEnHash(const Fact* fact) const;

    /// Returns "zh" (verified match), "stale" (English changed), or "missing".
    QString translationStatus(const Fact* fact) const;

    QString groupName(const QString& rawGroup) const;
    QString shortDescription(const Fact* fact) const;
    QString longDescription(const Fact* fact) const;
    QStringList enumStrings(const Fact* fact) const;
    QString enumStringValue(Fact* fact) const;
    QStringList bitmaskStrings(const Fact* fact) const;
    QStringList selectedBitmaskStrings(const Fact* fact) const;

    /// Raw verified Chinese fields (used by search indexing and AI context).
    QString verifiedShortZh(const Fact* fact) const;
    QString verifiedLongZh(const Fact* fact) const;

    bool matchesSearch(const Fact* fact, const QRegularExpression& re, const QString& rawTerm) const;

signals:
    void modeChanged(const QString& mode);

private:
    struct CachedFactLookup {
        QString enHash;
        QString status;
        const ParamEntry* entry = nullptr;
    };

    explicit ParameterLocalization(QObject* parent = nullptr);
    void _ensureLoaded() const;
    const CachedFactLookup& _lookupFact(const Fact* fact) const;
    const ParamEntry* _verifiedEntry(const Fact* fact, QString* outStatus = nullptr) const;
    static QString _normalize(const QString& text);
    static QString _normalizeEnumKey(const QVariant& value);

    Mode _mode = ModeZh;
    mutable bool _loaded = false;
    mutable QHash<QString, QString> _groupsZh;
    mutable QHash<QString, ParamEntry> _paramsZh;
    mutable QHash<const Fact*, CachedFactLookup> _factCache;
};
