#include "McpSettings.h"

#include <QtCore/QUuid>

McpSettings::McpSettings(QObject *parent)
    : QObject(parent)
    , _settings(QSettings::NativeFormat, QSettings::UserScope, QStringLiteral("SmartGCS"), QStringLiteral("McpBridge"))
{
    // Preserve the existing MCP configuration on the first launch under the new brand.
    if (_settings.allKeys().isEmpty()) {
        const QSettings previous(QSettings::NativeFormat, QSettings::UserScope, QStringLiteral("QGroundControl"), QStringLiteral("McpBridge"));
        for (const QString &key : previous.allKeys()) {
            _settings.setValue(key, previous.value(key));
        }
    }
    load();
}

QString McpSettings::normalizeSafetyMode(const QString &mode)
{
    if (mode == QLatin1String("readonly")
        || mode == QLatin1String("confirm_write")
        || mode == QLatin1String("auto")
        || mode == QLatin1String("unrestricted")) {
        return mode;
    }
    return QStringLiteral("confirm_write");
}

void McpSettings::load()
{
    _mcpEnabled = _settings.value(QStringLiteral("mcpEnabled"), true).toBool();
    _mcpHost = _settings.value(QStringLiteral("mcpHost"), QStringLiteral("127.0.0.1")).toString().trimmed();
    if (_mcpHost.isEmpty()) {
        _mcpHost = QStringLiteral("127.0.0.1");
    }

    const uint rawPort = _settings.value(QStringLiteral("mcpPort"), 19100).toUInt();
    _mcpPort = (rawPort > 0 && rawPort <= 65535) ? static_cast<quint16>(rawPort) : 19100;

    _mcpToken = _settings.value(QStringLiteral("mcpToken")).toString().trimmed();
    if (_mcpToken.isEmpty()) {
        _mcpToken = QUuid::createUuid().toString(QUuid::WithoutBraces).remove(QLatin1Char('-'));
        _settings.setValue(QStringLiteral("mcpToken"), _mcpToken);
    }

    _mcpSafetyMode = normalizeSafetyMode(_settings.value(QStringLiteral("mcpSafetyMode"), QStringLiteral("confirm_write")).toString());
    _mcpRequireAuthOnLoopback = _settings.value(QStringLiteral("mcpRequireAuthOnLoopback"), false).toBool();
}

void McpSettings::save()
{
    _settings.setValue(QStringLiteral("mcpEnabled"), _mcpEnabled);
    _settings.setValue(QStringLiteral("mcpHost"), _mcpHost);
    _settings.setValue(QStringLiteral("mcpPort"), _mcpPort);
    _settings.setValue(QStringLiteral("mcpToken"), _mcpToken);
    _settings.setValue(QStringLiteral("mcpSafetyMode"), _mcpSafetyMode);
    _settings.setValue(QStringLiteral("mcpRequireAuthOnLoopback"), _mcpRequireAuthOnLoopback);
}

void McpSettings::setMcpEnabled(bool enabled)
{
    if (_mcpEnabled == enabled) {
        return;
    }
    _mcpEnabled = enabled;
    save();
    emit mcpConfigChanged();
}

void McpSettings::setMcpHost(const QString &host)
{
    const QString next = host.trimmed().isEmpty() ? QStringLiteral("127.0.0.1") : host.trimmed();
    if (_mcpHost == next) {
        return;
    }
    _mcpHost = next;
    save();
    emit mcpConfigChanged();
}

void McpSettings::setMcpPort(quint16 port)
{
    const quint16 next = (port == 0) ? 19100 : port;
    if (_mcpPort == next) {
        return;
    }
    _mcpPort = next;
    save();
    emit mcpConfigChanged();
}

void McpSettings::setMcpPortInt(int port)
{
    if (port > 0 && port <= 65535) {
        setMcpPort(static_cast<quint16>(port));
    }
}

void McpSettings::setMcpToken(const QString &token)
{
    const QString next = token.trimmed();
    if (_mcpToken == next) {
        return;
    }
    _mcpToken = next;
    save();
    emit mcpConfigChanged();
}

void McpSettings::setMcpSafetyMode(const QString &mode)
{
    const QString next = normalizeSafetyMode(mode);
    if (_mcpSafetyMode == next) {
        return;
    }
    _mcpSafetyMode = next;
    save();
    emit mcpConfigChanged();
}

void McpSettings::setMcpRequireAuthOnLoopback(bool required)
{
    if (_mcpRequireAuthOnLoopback == required) {
        return;
    }
    _mcpRequireAuthOnLoopback = required;
    save();
    emit mcpConfigChanged();
}

void McpSettings::regenerateMcpToken()
{
    _mcpToken = QUuid::createUuid().toString(QUuid::WithoutBraces).remove(QLatin1Char('-'));
    save();
    emit mcpConfigChanged();
}

void McpSettings::applyMcpSettings(bool enabled,
                                   const QString &host,
                                   int port,
                                   const QString &safetyMode,
                                   bool requireAuthOnLoopback)
{
    _mcpEnabled = enabled;
    _mcpHost = host.trimmed().isEmpty() ? QStringLiteral("127.0.0.1") : host.trimmed();
    if (port > 0 && port <= 65535) {
        _mcpPort = static_cast<quint16>(port);
    }
    _mcpSafetyMode = normalizeSafetyMode(safetyMode);
    _mcpRequireAuthOnLoopback = requireAuthOnLoopback;
    save();
    emit mcpConfigChanged();
}
