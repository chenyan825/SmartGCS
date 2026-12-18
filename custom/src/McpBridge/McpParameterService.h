#pragma once

#include <QtCore/QJsonObject>
#include <QtCore/QJsonValue>
#include <QtCore/QObject>
#include <QtCore/QString>
#include <QtCore/QVariant>
#include <functional>

class Fact;

/// Reads, searches, validates, and writes Vehicle parameters via ParameterManager.
class McpParameterService : public QObject
{
    Q_OBJECT

public:
    using WriteCallback = std::function<void(bool ok, const QJsonObject &result, const QString &error)>;

    explicit McpParameterService(QObject *parent = nullptr);

    QJsonObject listParameters(const QString &query,
                               const QString &group,
                               int componentId,
                               bool changedOnly,
                               int limit,
                               int offset) const;

    QJsonObject getParameterDetail(const QString &name, int componentId) const;

    bool validateWrite(const QString &name,
                       const QJsonValue &value,
                       int componentId,
                       QString *errorOut,
                       QVariant *rawValueOut,
                       QJsonObject *previewOut,
                       bool skipRangeCheck = false) const;

    void setParameterAsync(const QString &name,
                           const QVariant &rawValue,
                           int componentId,
                           const QString &reason,
                           WriteCallback callback);

    QJsonObject refreshParameters(const QString &name, int componentId) const;

private:
    static QString _valueTypeName(int valueType);
    static QJsonObject _serializeFactSummary(Fact *fact);
    static QJsonObject _serializeFactDetail(Fact *fact);
};
