#include "SmartGCSAiSettings.h"

#include <QtCore/QByteArray>
#include <QtCore/QUrl>

#ifdef Q_OS_WIN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <wincrypt.h>
#endif

SmartGCSAiSettings::SmartGCSAiSettings(QObject *parent)
    : QObject(parent)
    , _settings(QSettings::NativeFormat, QSettings::UserScope, QStringLiteral("SmartGCS"), QStringLiteral("AiAssistant"))
{
    load();
}

QString SmartGCSAiSettings::encryptSecret(const QString &plain)
{
    if (plain.isEmpty()) {
        return QString();
    }
#ifdef Q_OS_WIN
    const QByteArray raw = plain.toUtf8();
    DATA_BLOB inBlob;
    inBlob.pbData = reinterpret_cast<BYTE *>(const_cast<char *>(raw.constData()));
    inBlob.cbData = static_cast<DWORD>(raw.size());
    DATA_BLOB outBlob{};
    if (CryptProtectData(&inBlob, L"SmartGCS Secret", nullptr, nullptr, nullptr, CRYPTPROTECT_UI_FORBIDDEN, &outBlob)) {
        const QByteArray enc(reinterpret_cast<const char *>(outBlob.pbData), static_cast<int>(outBlob.cbData));
        LocalFree(outBlob.pbData);
        return QStringLiteral("dpapi:") + QString::fromLatin1(enc.toBase64());
    }
#endif
    return plain;
}

QString SmartGCSAiSettings::decryptSecret(const QString &encoded)
{
    if (encoded.isEmpty()) {
        return QString();
    }
#ifdef Q_OS_WIN
    if (encoded.startsWith(QLatin1String("dpapi:"))) {
        const QByteArray enc = QByteArray::fromBase64(encoded.mid(6).toLatin1());
        if (enc.isEmpty()) {
            return QString();
        }
        DATA_BLOB inBlob;
        inBlob.pbData = reinterpret_cast<BYTE *>(const_cast<char *>(enc.constData()));
        inBlob.cbData = static_cast<DWORD>(enc.size());
        DATA_BLOB outBlob{};
        if (CryptUnprotectData(&inBlob, nullptr, nullptr, nullptr, nullptr, CRYPTPROTECT_UI_FORBIDDEN, &outBlob)) {
            const QString plain = QString::fromUtf8(reinterpret_cast<const char *>(outBlob.pbData), static_cast<int>(outBlob.cbData));
            LocalFree(outBlob.pbData);
            return plain;
        }
        return QString();
    }
#endif
    return encoded;
}

bool SmartGCSAiSettings::isLocalUrl(const QString &url)
{
    const QUrl u(url.trimmed());
    const QString host = u.host().toLower();
    return host == QLatin1String("127.0.0.1") || host == QLatin1String("localhost") || host == QLatin1String("::1");
}

void SmartGCSAiSettings::load()
{
    _aiApiBaseUrl = _settings.value(QStringLiteral("aiApiBaseUrl"), _aiApiBaseUrl).toString().trimmed();

    const QString encKey = _settings.value(QStringLiteral("aiApiKeyEnc")).toString();
    const QString legacyKey = _settings.value(QStringLiteral("aiApiKey")).toString().trimmed();
    if (!encKey.isEmpty()) {
        _aiApiKey = decryptSecret(encKey).trimmed();
    } else if (!legacyKey.isEmpty()) {
        _aiApiKey = legacyKey;
        _settings.setValue(QStringLiteral("aiApiKeyEnc"), encryptSecret(_aiApiKey));
        _settings.remove(QStringLiteral("aiApiKey"));
    }

    _aiModel = _settings.value(QStringLiteral("aiModel"), _aiModel).toString().trimmed();
    _aiSafetyMode = _settings.value(QStringLiteral("aiSafetyMode"), _aiSafetyMode).toString();
    if (_aiSafetyMode != QLatin1String("readonly")
        && _aiSafetyMode != QLatin1String("confirm_write")
        && _aiSafetyMode != QLatin1String("auto")
        && _aiSafetyMode != QLatin1String("unrestricted")) {
        _aiSafetyMode = QStringLiteral("confirm_write");
    }
    _aiSystemPrompt = _settings.value(QStringLiteral("aiSystemPrompt"), QString()).toString();
    _aiTemperature = qBound(0.0, _settings.value(QStringLiteral("aiTemperature"), 0.2).toDouble(), 2.0);
    _aiMaxToolSteps = qBound(1, _settings.value(QStringLiteral("aiMaxToolSteps"), 8).toInt(), 20);

    _sttUseAiConfig = _settings.value(QStringLiteral("sttUseAiConfig"), false).toBool();
    _sttBaseUrl = _settings.value(QStringLiteral("sttBaseUrl"), _sttBaseUrl).toString().trimmed();
    if (_sttBaseUrl.isEmpty()) {
        _sttBaseUrl = QStringLiteral("https://api.siliconflow.cn/v1");
    }
    const QString encSttKey = _settings.value(QStringLiteral("sttApiKeyEnc")).toString();
    if (!encSttKey.isEmpty()) {
        _sttApiKey = decryptSecret(encSttKey).trimmed();
    }
    _sttModel = _settings.value(QStringLiteral("sttModel"), _sttModel).toString().trimmed();
    if (_sttModel.isEmpty()) {
        _sttModel = QStringLiteral("FunAudioLLM/SenseVoiceSmall");
    }
    _sttLanguage = _settings.value(QStringLiteral("sttLanguage"), QStringLiteral("zh")).toString().trimmed();
    _sttAutoSend = _settings.value(QStringLiteral("sttAutoSend"), false).toBool();

    _paramExplainUseAiConfig = _settings.value(QStringLiteral("paramExplainUseAiConfig"), true).toBool();
    _paramExplainBaseUrl = _settings.value(QStringLiteral("paramExplainBaseUrl"), QString()).toString().trimmed();
    const QString encExpKey = _settings.value(QStringLiteral("paramExplainApiKeyEnc")).toString();
    if (!encExpKey.isEmpty()) {
        _paramExplainApiKey = decryptSecret(encExpKey).trimmed();
    }
    _paramExplainModel = _settings.value(QStringLiteral("paramExplainModel"), QString()).toString().trimmed();
}

void SmartGCSAiSettings::save()
{
    _settings.setValue(QStringLiteral("aiApiBaseUrl"), _aiApiBaseUrl);
    _settings.remove(QStringLiteral("aiApiKey"));
    if (_aiApiKey.isEmpty()) {
        _settings.remove(QStringLiteral("aiApiKeyEnc"));
    } else {
        _settings.setValue(QStringLiteral("aiApiKeyEnc"), encryptSecret(_aiApiKey));
    }
    _settings.setValue(QStringLiteral("aiModel"), _aiModel);
    _settings.setValue(QStringLiteral("aiSafetyMode"), _aiSafetyMode);
    _settings.setValue(QStringLiteral("aiSystemPrompt"), _aiSystemPrompt);
    _settings.setValue(QStringLiteral("aiTemperature"), _aiTemperature);
    _settings.setValue(QStringLiteral("aiMaxToolSteps"), _aiMaxToolSteps);

    _settings.setValue(QStringLiteral("sttUseAiConfig"), _sttUseAiConfig);
    _settings.setValue(QStringLiteral("sttBaseUrl"), _sttBaseUrl);
    if (_sttApiKey.isEmpty()) {
        _settings.remove(QStringLiteral("sttApiKeyEnc"));
    } else {
        _settings.setValue(QStringLiteral("sttApiKeyEnc"), encryptSecret(_sttApiKey));
    }
    _settings.setValue(QStringLiteral("sttModel"), _sttModel);
    _settings.setValue(QStringLiteral("sttLanguage"), _sttLanguage);
    _settings.setValue(QStringLiteral("sttAutoSend"), _sttAutoSend);

    _settings.setValue(QStringLiteral("paramExplainUseAiConfig"), _paramExplainUseAiConfig);
    _settings.setValue(QStringLiteral("paramExplainBaseUrl"), _paramExplainBaseUrl);
    if (_paramExplainApiKey.isEmpty()) {
        _settings.remove(QStringLiteral("paramExplainApiKeyEnc"));
    } else {
        _settings.setValue(QStringLiteral("paramExplainApiKeyEnc"), encryptSecret(_paramExplainApiKey));
    }
    _settings.setValue(QStringLiteral("paramExplainModel"), _paramExplainModel);
    _settings.sync();
}

void SmartGCSAiSettings::setAiApiBaseUrl(const QString &v)
{
    const auto n = v.trimmed();
    if (_aiApiBaseUrl == n) return;
    _aiApiBaseUrl = n;
    save();
    emit aiConfigChanged();
    emit sttConfigChanged();
    emit paramExplainConfigChanged();
}

void SmartGCSAiSettings::saveAiApiKey(const QString &v)
{
    _aiApiKey = v.trimmed();
    save();
    emit aiConfigChanged();
    emit sttConfigChanged();
    emit paramExplainConfigChanged();
}

void SmartGCSAiSettings::clearAiApiKey()
{
    if (_aiApiKey.isEmpty()) return;
    _aiApiKey.clear();
    save();
    emit aiConfigChanged();
    emit sttConfigChanged();
    emit paramExplainConfigChanged();
}

void SmartGCSAiSettings::setAiModel(const QString &v)
{
    const auto n = v.trimmed();
    if (_aiModel == n) return;
    _aiModel = n;
    save();
    emit aiConfigChanged();
    emit paramExplainConfigChanged();
}

void SmartGCSAiSettings::setAiSafetyMode(const QString &v)
{
    const auto n = v.trimmed();
    if (n != QLatin1String("readonly")
        && n != QLatin1String("confirm_write")
        && n != QLatin1String("auto")
        && n != QLatin1String("unrestricted")) {
        return;
    }
    if (_aiSafetyMode == n) return;
    _aiSafetyMode = n;
    save();
    emit aiConfigChanged();
}

void SmartGCSAiSettings::setAiSystemPrompt(const QString &v)
{
    if (_aiSystemPrompt == v) return;
    _aiSystemPrompt = v;
    save();
    emit aiConfigChanged();
}

void SmartGCSAiSettings::setAiTemperature(double v)
{
    const auto n = qBound(0.0, v, 2.0);
    if (qFuzzyCompare(_aiTemperature, n)) return;
    _aiTemperature = n;
    save();
    emit aiConfigChanged();
}

void SmartGCSAiSettings::setAiMaxToolSteps(int v)
{
    const auto n = qBound(1, v, 20);
    if (_aiMaxToolSteps == n) return;
    _aiMaxToolSteps = n;
    save();
    emit aiConfigChanged();
}

void SmartGCSAiSettings::applyAiSettings(const QString &url, const QString &key, const QString &model,
                                         const QString &safety, const QString &prompt, double temp, int steps)
{
    _aiApiBaseUrl = url.trimmed();
    if (!key.trimmed().isEmpty()) {
        _aiApiKey = key.trimmed();
    }
    _aiModel = model.trimmed();
    if (safety == QLatin1String("readonly")
        || safety == QLatin1String("confirm_write")
        || safety == QLatin1String("auto")
        || safety == QLatin1String("unrestricted")) {
        _aiSafetyMode = safety;
    }
    _aiSystemPrompt = prompt;
    _aiTemperature = qBound(0.0, temp, 2.0);
    _aiMaxToolSteps = qBound(1, steps, 20);
    save();
    emit aiConfigChanged();
    emit sttConfigChanged();
    emit paramExplainConfigChanged();
}

QString SmartGCSAiSettings::sttEffectiveBaseUrl() const
{
    return _sttUseAiConfig ? _aiApiBaseUrl : _sttBaseUrl;
}

QString SmartGCSAiSettings::sttEffectiveApiKey() const
{
    return _sttUseAiConfig ? _aiApiKey : _sttApiKey;
}

bool SmartGCSAiSettings::sttConfigured() const
{
    const QString url = sttEffectiveBaseUrl().trimmed();
    if (url.isEmpty()) {
        return false;
    }
    return !sttEffectiveApiKey().isEmpty() || isLocalUrl(url);
}

void SmartGCSAiSettings::setSttUseAiConfig(bool use)
{
    if (_sttUseAiConfig == use) return;
    _sttUseAiConfig = use;
    save();
    emit sttConfigChanged();
}

void SmartGCSAiSettings::setSttBaseUrl(const QString &url)
{
    const auto n = url.trimmed();
    if (_sttBaseUrl == n) return;
    _sttBaseUrl = n;
    save();
    emit sttConfigChanged();
}

void SmartGCSAiSettings::setSttModel(const QString &model)
{
    const auto n = model.trimmed();
    if (_sttModel == n) return;
    _sttModel = n;
    save();
    emit sttConfigChanged();
}

void SmartGCSAiSettings::setSttLanguage(const QString &lang)
{
    const auto n = lang.trimmed();
    if (_sttLanguage == n) return;
    _sttLanguage = n;
    save();
    emit sttConfigChanged();
}

void SmartGCSAiSettings::setSttAutoSend(bool autoSend)
{
    if (_sttAutoSend == autoSend) return;
    _sttAutoSend = autoSend;
    save();
    emit sttConfigChanged();
}

void SmartGCSAiSettings::saveSttApiKey(const QString &key)
{
    _sttApiKey = key.trimmed();
    save();
    emit sttConfigChanged();
}

void SmartGCSAiSettings::clearSttApiKey()
{
    if (_sttApiKey.isEmpty()) return;
    _sttApiKey.clear();
    save();
    emit sttConfigChanged();
}

void SmartGCSAiSettings::applySttSettings(bool useAiConfig,
                                          const QString &baseUrl,
                                          const QString &apiKey,
                                          const QString &model,
                                          const QString &language,
                                          bool autoSend)
{
    _sttUseAiConfig = useAiConfig;
    const QString cleanUrl = baseUrl.trimmed();
    if (!cleanUrl.isEmpty()) {
        _sttBaseUrl = cleanUrl;
    }
    if (!apiKey.trimmed().isEmpty()) {
        _sttApiKey = apiKey.trimmed();
    }
    const QString cleanModel = model.trimmed();
    if (!cleanModel.isEmpty()) {
        _sttModel = cleanModel;
    }
    _sttLanguage = language.trimmed().isEmpty() ? QStringLiteral("auto") : language.trimmed();
    _sttAutoSend = autoSend;
    save();
    emit sttConfigChanged();
}

QString SmartGCSAiSettings::paramExplainEffectiveBaseUrl() const
{
    return (_paramExplainUseAiConfig || _paramExplainBaseUrl.isEmpty()) ? _aiApiBaseUrl : _paramExplainBaseUrl;
}

QString SmartGCSAiSettings::paramExplainEffectiveApiKey() const
{
    return _paramExplainUseAiConfig ? _aiApiKey : _paramExplainApiKey;
}

QString SmartGCSAiSettings::paramExplainEffectiveModel() const
{
    return _paramExplainModel.isEmpty() ? _aiModel : _paramExplainModel;
}

bool SmartGCSAiSettings::paramExplainConfigured() const
{
    const QString url = paramExplainEffectiveBaseUrl().trimmed();
    const QString model = paramExplainEffectiveModel().trimmed();
    if (url.isEmpty() || model.isEmpty()) {
        return false;
    }
    return !paramExplainEffectiveApiKey().trimmed().isEmpty() || isLocalUrl(url);
}

void SmartGCSAiSettings::setParamExplainUseAiConfig(bool use)
{
    if (_paramExplainUseAiConfig == use) return;
    _paramExplainUseAiConfig = use;
    save();
    emit paramExplainConfigChanged();
}

void SmartGCSAiSettings::setParamExplainBaseUrl(const QString &url)
{
    const auto n = url.trimmed();
    if (_paramExplainBaseUrl == n) return;
    _paramExplainBaseUrl = n;
    save();
    emit paramExplainConfigChanged();
}

void SmartGCSAiSettings::setParamExplainModel(const QString &model)
{
    const auto n = model.trimmed();
    if (_paramExplainModel == n) return;
    _paramExplainModel = n;
    save();
    emit paramExplainConfigChanged();
}

void SmartGCSAiSettings::saveParamExplainApiKey(const QString &key)
{
    _paramExplainApiKey = key.trimmed();
    save();
    emit paramExplainConfigChanged();
}

void SmartGCSAiSettings::clearParamExplainApiKey()
{
    if (_paramExplainApiKey.isEmpty()) return;
    _paramExplainApiKey.clear();
    save();
    emit paramExplainConfigChanged();
}

void SmartGCSAiSettings::applyParamExplainSettings(bool useAiConfig,
                                                   const QString &baseUrl,
                                                   const QString &apiKey,
                                                   const QString &model)
{
    _paramExplainUseAiConfig = useAiConfig;
    const QString cleanUrl = baseUrl.trimmed();
    if (!cleanUrl.isEmpty() || !useAiConfig) {
        _paramExplainBaseUrl = cleanUrl;
    }
    if (!apiKey.trimmed().isEmpty()) {
        _paramExplainApiKey = apiKey.trimmed();
    }
    _paramExplainModel = model.trimmed();
    save();
    emit paramExplainConfigChanged();
}
