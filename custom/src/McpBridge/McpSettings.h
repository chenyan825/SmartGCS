#pragma once

#include <QtCore/QObject>
#include <QtCore/QSettings>
#include <QtCore/QString>

/// Persists AI MCP server configuration in QSettings and notifies McpBridgeManager/QML on changes.
class McpSettings : public QObject
{
    Q_OBJECT

    Q_PROPERTY(bool mcpEnabled READ mcpEnabled WRITE setMcpEnabled NOTIFY mcpConfigChanged)
    Q_PROPERTY(QString mcpHost READ mcpHost WRITE setMcpHost NOTIFY mcpConfigChanged)
    Q_PROPERTY(int mcpPort READ mcpPortInt WRITE setMcpPortInt NOTIFY mcpConfigChanged)
    Q_PROPERTY(QString mcpToken READ mcpToken WRITE setMcpToken NOTIFY mcpConfigChanged)
    Q_PROPERTY(QString mcpSafetyMode READ mcpSafetyMode WRITE setMcpSafetyMode NOTIFY mcpConfigChanged)
    Q_PROPERTY(bool mcpRequireAuthOnLoopback READ mcpRequireAuthOnLoopback WRITE setMcpRequireAuthOnLoopback NOTIFY mcpConfigChanged)

public:
    explicit McpSettings(QObject *parent = nullptr);

    bool mcpEnabled() const { return _mcpEnabled; }
    QString mcpHost() const { return _mcpHost; }
    quint16 mcpPort() const { return _mcpPort; }
    int mcpPortInt() const { return static_cast<int>(_mcpPort); }
    QString mcpToken() const { return _mcpToken; }
    QString mcpSafetyMode() const { return _mcpSafetyMode; }
    bool mcpRequireAuthOnLoopback() const { return _mcpRequireAuthOnLoopback; }

    void setMcpEnabled(bool enabled);
    void setMcpHost(const QString &host);
    void setMcpPort(quint16 port);
    void setMcpPortInt(int port);
    void setMcpToken(const QString &token);
    void setMcpSafetyMode(const QString &mode);
    void setMcpRequireAuthOnLoopback(bool required);

    Q_INVOKABLE void regenerateMcpToken();
    Q_INVOKABLE void applyMcpSettings(bool enabled,
                                      const QString &host,
                                      int port,
                                      const QString &safetyMode,
                                      bool requireAuthOnLoopback);

signals:
    void mcpConfigChanged();

private:
    void load();
    void save();
    static QString normalizeSafetyMode(const QString &mode);

    QSettings _settings;
    bool _mcpEnabled = true;
    QString _mcpHost = QStringLiteral("127.0.0.1");
    quint16 _mcpPort = 19100;
    QString _mcpToken;
    QString _mcpSafetyMode = QStringLiteral("confirm_write");
    bool _mcpRequireAuthOnLoopback = false;
};
