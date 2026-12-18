#pragma once

#include <QtCore/QJsonObject>
#include <QtCore/QObject>
#include <QtCore/QString>

/// Executes validated flight-mode, arming, guided navigation, and gimbal commands.
class McpControlService : public QObject
{
    Q_OBJECT

public:
    explicit McpControlService(QObject *parent = nullptr);

    bool setFlightMode(const QString &mode, QJsonObject *resultOut, QString *errorOut) const;
    bool armDisarm(bool arm, bool force, QJsonObject *resultOut, QString *errorOut) const;
    bool flightCommand(const QString &action, const QJsonObject &params, QJsonObject *resultOut, QString *errorOut) const;
    bool gimbalControl(const QString &target, const QString &action, const QJsonObject &params, QJsonObject *resultOut, QString *errorOut) const;
};
