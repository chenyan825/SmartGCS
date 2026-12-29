#pragma once

#include <QtCore/QObject>
#include <QtCore/QSettings>
#include <QtCore/QString>

class SmartGCSAiSettings : public QObject
{
    Q_OBJECT

    // LLM Chat API settings
    Q_PROPERTY(QString aiApiBaseUrl READ aiApiBaseUrl WRITE setAiApiBaseUrl NOTIFY aiConfigChanged)
    Q_PROPERTY(bool aiHasApiKey READ aiHasApiKey NOTIFY aiConfigChanged)
    Q_PROPERTY(QString aiApiKeyMasked READ aiApiKeyMasked NOTIFY aiConfigChanged)
    Q_PROPERTY(QString aiModel READ aiModel WRITE setAiModel NOTIFY aiConfigChanged)
    Q_PROPERTY(QString aiSafetyMode READ aiSafetyMode WRITE setAiSafetyMode NOTIFY aiConfigChanged)
    Q_PROPERTY(QString aiSystemPrompt READ aiSystemPrompt WRITE setAiSystemPrompt NOTIFY aiConfigChanged)
    Q_PROPERTY(double aiTemperature READ aiTemperature WRITE setAiTemperature NOTIFY aiConfigChanged)
    Q_PROPERTY(int aiMaxToolSteps READ aiMaxToolSteps WRITE setAiMaxToolSteps NOTIFY aiConfigChanged)

    // Voice-to-Text (STT) API settings (OpenAI /audio/transcriptions compatible)
    Q_PROPERTY(bool sttUseAiConfig READ sttUseAiConfig WRITE setSttUseAiConfig NOTIFY sttConfigChanged)
    Q_PROPERTY(QString sttBaseUrl READ sttBaseUrl WRITE setSttBaseUrl NOTIFY sttConfigChanged)
    Q_PROPERTY(bool sttHasApiKey READ sttHasApiKey NOTIFY sttConfigChanged)
    Q_PROPERTY(QString sttApiKeyMasked READ sttApiKeyMasked NOTIFY sttConfigChanged)
    Q_PROPERTY(QString sttModel READ sttModel WRITE setSttModel NOTIFY sttConfigChanged)
    Q_PROPERTY(QString sttLanguage READ sttLanguage WRITE setSttLanguage NOTIFY sttConfigChanged)
    Q_PROPERTY(bool sttAutoSend READ sttAutoSend WRITE setSttAutoSend NOTIFY sttConfigChanged)
    Q_PROPERTY(bool sttConfigured READ sttConfigured NOTIFY sttConfigChanged)

    // Optional separate fast model / API for Parameter AI Explanation (defaults to reusing main chat API)
    Q_PROPERTY(bool paramExplainUseAiConfig READ paramExplainUseAiConfig WRITE setParamExplainUseAiConfig NOTIFY paramExplainConfigChanged)
    Q_PROPERTY(QString paramExplainBaseUrl READ paramExplainBaseUrl WRITE setParamExplainBaseUrl NOTIFY paramExplainConfigChanged)
    Q_PROPERTY(bool paramExplainHasApiKey READ paramExplainHasApiKey NOTIFY paramExplainConfigChanged)
    Q_PROPERTY(QString paramExplainApiKeyMasked READ paramExplainApiKeyMasked NOTIFY paramExplainConfigChanged)
    Q_PROPERTY(QString paramExplainModel READ paramExplainModel WRITE setParamExplainModel NOTIFY paramExplainConfigChanged)
    Q_PROPERTY(QString paramExplainEffectiveModel READ paramExplainEffectiveModel NOTIFY paramExplainConfigChanged)
    Q_PROPERTY(bool paramExplainConfigured READ paramExplainConfigured NOTIFY paramExplainConfigChanged)

public:
    explicit SmartGCSAiSettings(QObject *parent = nullptr);

    // LLM getters/setters (C++ internal key getter is NOT a Q_PROPERTY)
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

    // STT getters/setters
    bool sttUseAiConfig() const { return _sttUseAiConfig; }
    QString sttBaseUrl() const { return _sttBaseUrl; }
    QString sttEffectiveBaseUrl() const;
    QString sttEffectiveApiKey() const;
    bool sttHasApiKey() const { return !_sttApiKey.isEmpty(); }
    QString sttApiKeyMasked() const { return _sttApiKey.isEmpty() ? QString() : QStringLiteral("********"); }
    QString sttModel() const { return _sttModel; }
    QString sttLanguage() const { return _sttLanguage; }
    bool sttAutoSend() const { return _sttAutoSend; }
    bool sttConfigured() const;

    void setSttUseAiConfig(bool use);
    void setSttBaseUrl(const QString &url);
    void setSttModel(const QString &model);
    void setSttLanguage(const QString &lang);
    void setSttAutoSend(bool autoSend);
    Q_INVOKABLE void saveSttApiKey(const QString &key);
    Q_INVOKABLE void clearSttApiKey();
    Q_INVOKABLE void applySttSettings(bool useAiConfig,
                                      const QString &baseUrl,
                                      const QString &apiKey,
                                      const QString &model,
                                      const QString &language,
                                      bool autoSend);

    // Parameter AI explanation getters/setters (uses customer's own API)
    bool paramExplainUseAiConfig() const { return _paramExplainUseAiConfig; }
    QString paramExplainBaseUrl() const { return _paramExplainBaseUrl; }
    QString paramExplainEffectiveBaseUrl() const;
    QString paramExplainEffectiveApiKey() const;
    QString paramExplainEffectiveModel() const;
    bool paramExplainHasApiKey() const { return !_paramExplainApiKey.isEmpty(); }
    QString paramExplainApiKeyMasked() const { return _paramExplainApiKey.isEmpty() ? QString() : QStringLiteral("********"); }
    QString paramExplainModel() const { return _paramExplainModel; }
    bool paramExplainConfigured() const;

    void setParamExplainUseAiConfig(bool use);
    void setParamExplainBaseUrl(const QString &url);
    void setParamExplainModel(const QString &model);
    Q_INVOKABLE void saveParamExplainApiKey(const QString &key);
    Q_INVOKABLE void clearParamExplainApiKey();
    Q_INVOKABLE void applyParamExplainSettings(bool useAiConfig,
                                               const QString &baseUrl,
                                               const QString &apiKey,
                                               const QString &model);

signals:
    void aiConfigChanged();
    void sttConfigChanged();
    void paramExplainConfigChanged();

private:
    void load();
    void save();
    static QString encryptSecret(const QString &plain);
    static QString decryptSecret(const QString &encoded);
    static bool isLocalUrl(const QString &url);

    QSettings _settings;
    QString _aiApiBaseUrl = QStringLiteral("https://api.openai.com/v1");
    QString _aiApiKey;
    QString _aiModel = QStringLiteral("gpt-4o-mini");
    QString _aiSafetyMode = QStringLiteral("confirm_write");
    QString _aiSystemPrompt;
    double _aiTemperature = 0.2;
    int _aiMaxToolSteps = 8;

    bool _sttUseAiConfig = false;
    QString _sttBaseUrl = QStringLiteral("https://api.siliconflow.cn/v1");
    QString _sttApiKey;
    QString _sttModel = QStringLiteral("FunAudioLLM/SenseVoiceSmall");
    QString _sttLanguage = QStringLiteral("zh");
    bool _sttAutoSend = false;

    bool _paramExplainUseAiConfig = true;
    QString _paramExplainBaseUrl;
    QString _paramExplainApiKey;
    QString _paramExplainModel;
};
