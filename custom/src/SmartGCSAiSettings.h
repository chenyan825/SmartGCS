#pragma once
#include <QtCore/QObject>
#include <QtCore/QSettings>
#include <QtCore/QString>
class SmartGCSAiSettings : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString aiApiBaseUrl READ aiApiBaseUrl WRITE setAiApiBaseUrl NOTIFY aiConfigChanged)
    Q_PROPERTY(bool aiHasApiKey READ aiHasApiKey NOTIFY aiConfigChanged)
    Q_PROPERTY(QString aiApiKeyMasked READ aiApiKeyMasked NOTIFY aiConfigChanged)
    Q_PROPERTY(QString aiModel READ aiModel WRITE setAiModel NOTIFY aiConfigChanged)
    Q_PROPERTY(QString aiSafetyMode READ aiSafetyMode WRITE setAiSafetyMode NOTIFY aiConfigChanged)
    Q_PROPERTY(QString aiSystemPrompt READ aiSystemPrompt WRITE setAiSystemPrompt NOTIFY aiConfigChanged)
    Q_PROPERTY(double aiTemperature READ aiTemperature WRITE setAiTemperature NOTIFY aiConfigChanged)
    Q_PROPERTY(int aiMaxToolSteps READ aiMaxToolSteps WRITE setAiMaxToolSteps NOTIFY aiConfigChanged)
public:
    explicit SmartGCSAiSettings(QObject *parent = nullptr);
    QString aiApiBaseUrl() const { return _aiApiBaseUrl; }
    QString aiApiKey() const { return _aiApiKey; }
    bool aiHasApiKey() const { return !_aiApiKey.isEmpty(); }
    QString aiApiKeyMasked() const { return _aiApiKey.isEmpty() ? QString() : QStringLiteral("********"); }
    QString aiModel() const { return _aiModel; }
    QString aiSafetyMode() const { return _aiSafetyMode; }
    QString aiSystemPrompt() const { return _aiSystemPrompt; }
    double aiTemperature() const { return _aiTemperature; }
    int aiMaxToolSteps() const { return _aiMaxToolSteps; }
    void setAiApiBaseUrl(const QString &url);
    Q_INVOKABLE void saveAiApiKey(const QString &key);
    Q_INVOKABLE void clearAiApiKey();
    void setAiModel(const QString &model);
    void setAiSafetyMode(const QString &mode);
    void setAiSystemPrompt(const QString &prompt);
    void setAiTemperature(double temp);
    void setAiMaxToolSteps(int steps);
    Q_INVOKABLE void applyAiSettings(const QString &baseUrl, const QString &apiKey, const QString &model,
                                     const QString &safetyMode, const QString &systemPrompt,
                                     double temperature, int maxToolSteps);
signals:
    void aiConfigChanged();
private:
    void load();
    void save();
    QSettings _settings;
    QString _aiApiBaseUrl = QStringLiteral("https://api.openai.com/v1");
    QString _aiApiKey;
    QString _aiModel = QStringLiteral("gpt-4o-mini");
    QString _aiSafetyMode = QStringLiteral("confirm_write");
    QString _aiSystemPrompt;
    double _aiTemperature = 0.2;
    int _aiMaxToolSteps = 8;
};