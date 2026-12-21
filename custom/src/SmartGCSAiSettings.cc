#include "SmartGCSAiSettings.h"
SmartGCSAiSettings::SmartGCSAiSettings(QObject *parent)
    : QObject(parent), _settings(QSettings::NativeFormat, QSettings::UserScope, QStringLiteral("SmartGCS"), QStringLiteral("AiAssistant")) { load(); }
void SmartGCSAiSettings::load() {
    _aiApiBaseUrl=_settings.value(QStringLiteral("aiApiBaseUrl"),_aiApiBaseUrl).toString().trimmed();
    _aiApiKey=_settings.value(QStringLiteral("aiApiKey"),QString()).toString().trimmed();
    _aiModel=_settings.value(QStringLiteral("aiModel"),_aiModel).toString().trimmed();
    _aiSafetyMode=_settings.value(QStringLiteral("aiSafetyMode"),_aiSafetyMode).toString();
    if (_aiSafetyMode!=QLatin1String("readonly")&&_aiSafetyMode!=QLatin1String("confirm_write")&&_aiSafetyMode!=QLatin1String("auto")&&_aiSafetyMode!=QLatin1String("unrestricted")) _aiSafetyMode=QStringLiteral("confirm_write");
    _aiSystemPrompt=_settings.value(QStringLiteral("aiSystemPrompt"),QString()).toString();
    _aiTemperature=qBound(0.0,_settings.value(QStringLiteral("aiTemperature"),0.2).toDouble(),2.0);
    _aiMaxToolSteps=qBound(1,_settings.value(QStringLiteral("aiMaxToolSteps"),8).toInt(),20);
}
void SmartGCSAiSettings::save() { _settings.setValue(QStringLiteral("aiApiBaseUrl"),_aiApiBaseUrl); _settings.setValue(QStringLiteral("aiApiKey"),_aiApiKey); _settings.setValue(QStringLiteral("aiModel"),_aiModel); _settings.setValue(QStringLiteral("aiSafetyMode"),_aiSafetyMode); _settings.setValue(QStringLiteral("aiSystemPrompt"),_aiSystemPrompt); _settings.setValue(QStringLiteral("aiTemperature"),_aiTemperature); _settings.setValue(QStringLiteral("aiMaxToolSteps"),_aiMaxToolSteps); _settings.sync(); }
void SmartGCSAiSettings::setAiApiBaseUrl(const QString &v) { const auto n=v.trimmed(); if (_aiApiBaseUrl==n)return; _aiApiBaseUrl=n; save(); emit aiConfigChanged(); }
void SmartGCSAiSettings::saveAiApiKey(const QString &v) { _aiApiKey=v.trimmed(); save(); emit aiConfigChanged(); }
void SmartGCSAiSettings::clearAiApiKey() { if (_aiApiKey.isEmpty())return; _aiApiKey.clear(); save(); emit aiConfigChanged(); }
void SmartGCSAiSettings::setAiModel(const QString &v) { const auto n=v.trimmed(); if (_aiModel==n)return; _aiModel=n; save(); emit aiConfigChanged(); }
void SmartGCSAiSettings::setAiSafetyMode(const QString &v) { const auto n=v.trimmed(); if(n!=QLatin1String("readonly")&&n!=QLatin1String("confirm_write")&&n!=QLatin1String("auto")&&n!=QLatin1String("unrestricted"))return; if(_aiSafetyMode==n)return; _aiSafetyMode=n; save(); emit aiConfigChanged(); }
void SmartGCSAiSettings::setAiSystemPrompt(const QString &v) { if(_aiSystemPrompt==v)return; _aiSystemPrompt=v; save(); emit aiConfigChanged(); }
void SmartGCSAiSettings::setAiTemperature(double v) { const auto n=qBound(0.0,v,2.0); if(qFuzzyCompare(_aiTemperature,n))return; _aiTemperature=n; save(); emit aiConfigChanged(); }
void SmartGCSAiSettings::setAiMaxToolSteps(int v) { const auto n=qBound(1,v,20); if(_aiMaxToolSteps==n)return; _aiMaxToolSteps=n; save(); emit aiConfigChanged(); }
void SmartGCSAiSettings::applyAiSettings(const QString &url,const QString &key,const QString &model,const QString &safety,const QString &prompt,double temp,int steps) { _aiApiBaseUrl=url.trimmed(); if(!key.trimmed().isEmpty())_aiApiKey=key.trimmed(); _aiModel=model.trimmed(); _aiSafetyMode=safety; _aiSystemPrompt=prompt; _aiTemperature=qBound(0.0,temp,2.0); _aiMaxToolSteps=qBound(1,steps,20); save(); emit aiConfigChanged(); }