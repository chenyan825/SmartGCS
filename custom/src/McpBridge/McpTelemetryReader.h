#pragma once

#include <QtCore/QJsonArray>
#include <QtCore/QJsonObject>
#include <QtCore/QObject>
#include <QtCore/QPointer>
#include <QtCore/QString>
#include <QtCore/QStringList>

class Vehicle;

/// Reads live Vehicle telemetry, FactGroups, alerts, mission, and gimbal status on demand.
class McpTelemetryReader : public QObject
{
    Q_OBJECT

public:
    explicit McpTelemetryReader(QObject *parent = nullptr);

    void attachVehicleSignals(Vehicle *vehicle);

    QJsonObject gcsStatus() const;
    QJsonObject telemetry(const QStringList &groups, bool includeMetadata) const;
    QJsonObject alerts(int limit, const QString &severityMin) const;
    QJsonObject mission() const;
    QJsonObject gimbalStatus() const;

private slots:
    void _onActiveVehicleChanged(Vehicle *vehicle);
    void _onTextMessageReceived(quint32 sysid, int componentid, int severity, const QString &text, const QString &description);

private:
    struct AlertEntry {
        qint64 timestampMs = 0;
        int sysid = 0;
        int componentId = 0;
        int severity = 0;
        QString severityName;
        QString text;
        QString description;
    };

    static QString _severityToString(int severity);
    static int _severityFromString(const QString &name);
    static QJsonObject _serializeFactGroup(const class FactGroup *group, bool includeMetadata);

    QPointer<Vehicle> _boundVehicle;
    QList<AlertEntry> _alertRing;
    static constexpr int kMaxAlertEntries = 200;
};
