#include "VoiceInputManager.h"

#include <QtCore/QDataStream>
#include <QtCore/QIODevice>
#include <QtCore/QJsonDocument>
#include <QtCore/QJsonObject>
#include <QtCore/QtEndian>
#include <QtCore/QUrl>
#include <QtMultimedia/QAudioDevice>
#include <QtMultimedia/QAudioSource>
#include <QtMultimedia/QMediaDevices>
#include <QtNetwork/QHttpMultiPart>
#include <QtNetwork/QNetworkAccessManager>
#include <QtNetwork/QNetworkReply>
#include <QtNetwork/QNetworkRequest>

#include <cmath>
#include <cstring>

#include "SmartGCSAiSettings.h"

VoiceInputManager::VoiceInputManager(SmartGCSAiSettings *settings, QObject *parent)
    : QObject(parent)
    , _settings(settings)
    , _nam(new QNetworkAccessManager(this))
{
    _elapsedTimer.setInterval(120);
    connect(&_elapsedTimer, &QTimer::timeout, this, [this]() {
        if (!_recording) {
            _elapsedTimer.stop();
            return;
        }
        const qint64 elapsed = _recordTimer.elapsed();
        const QString next = _formatDurationMs(elapsed);
        if (_elapsedText != next) {
            _elapsedText = next;
            emit elapsedChanged();
        }
        if (elapsed >= kMaxRecordingMs) {
            stopAndTranscribe();
        }
    });

    if (_settings) {
        connect(_settings, &SmartGCSAiSettings::sttConfigChanged, this, &VoiceInputManager::configChanged);
    }
}

VoiceInputManager::~VoiceInputManager()
{
    cancelRecording();
}

bool VoiceInputManager::configured() const
{
    return _settings && _settings->sttConfigured();
}

bool VoiceInputManager::autoSend() const
{
    return _settings && _settings->sttAutoSend();
}

bool VoiceInputManager::micAvailable() const
{
    return !QMediaDevices::defaultAudioInput().isNull();
}

void VoiceInputManager::toggleRecording()
{
    if (_recording) {
        stopAndTranscribe();
    } else if (!_transcribing) {
        startRecording();
    }
}

void VoiceInputManager::startRecording()
{
    if (_recording || _transcribing) {
        return;
    }

    _lastError.clear();
    if (!_settings || !_settings->sttConfigured()) {
        _setError(QStringLiteral("请先在「设置 → AI 助手 → 语音输入」中配置 STT 接口地址与 API Key"));
        return;
    }

    const QAudioDevice device = QMediaDevices::defaultAudioInput();
    if (device.isNull()) {
        _setError(QStringLiteral("未检测到可用的麦克风设备"));
        return;
    }

    QAudioFormat desired;
    desired.setSampleRate(16000);
    desired.setChannelCount(1);
    desired.setSampleFormat(QAudioFormat::Int16);

    if (device.isFormatSupported(desired)) {
        _format = desired;
    } else {
        QAudioFormat fallback = device.preferredFormat();
        fallback.setSampleFormat(QAudioFormat::Int16);
        if (!device.isFormatSupported(fallback)) {
            fallback = device.preferredFormat();
        }
        _format = fallback;
    }

    _pcmBuffer.clear();
    _audioLevel = 0.0;
    _elapsedText = QStringLiteral("00:00");

    _audioSource = new QAudioSource(device, _format, this);
    _audioDevice = _audioSource->start();
    if (!_audioDevice || _audioSource->error() != QAudio::NoError) {
        const QString err = _audioSource->error() == QAudio::OpenError
            ? QStringLiteral("无法打开麦克风，请检查系统录音权限")
            : QStringLiteral("启动录音失败");
        _cleanupAudio();
        _setError(err);
        return;
    }

    connect(_audioDevice, &QIODevice::readyRead, this, &VoiceInputManager::_onAudioDataReady);

    _recording = true;
    _statusText = QStringLiteral("正在录音...");
    _recordTimer.restart();
    _elapsedTimer.start();
    emit audioLevelChanged();
    emit elapsedChanged();
    emit stateChanged();
}

void VoiceInputManager::_onAudioDataReady()
{
    if (!_audioDevice || !_recording) {
        return;
    }
    const QByteArray chunk = _audioDevice->readAll();
    if (chunk.isEmpty()) {
        return;
    }
    _pcmBuffer.append(chunk);

    // Compute normalized RMS level for live waveform feedback
    double sumSq = 0.0;
    int count = 0;
    if (_format.sampleFormat() == QAudioFormat::Int16) {
        const auto *samples = reinterpret_cast<const qint16 *>(chunk.constData());
        count = static_cast<int>(chunk.size() / static_cast<qsizetype>(sizeof(qint16)));
        for (int i = 0; i < count; ++i) {
            const double v = static_cast<double>(samples[i]) / 32768.0;
            sumSq += v * v;
        }
    } else if (_format.sampleFormat() == QAudioFormat::Float) {
        const auto *samples = reinterpret_cast<const float *>(chunk.constData());
        count = static_cast<int>(chunk.size() / static_cast<qsizetype>(sizeof(float)));
        for (int i = 0; i < count; ++i) {
            const double v = static_cast<double>(samples[i]);
            sumSq += v * v;
        }
    }
    if (count > 0) {
        const double rms = std::sqrt(sumSq / count);
        const double scaled = qBound(0.0, rms * 4.5, 1.0);
        if (qAbs(scaled - _audioLevel) > 0.02) {
            _audioLevel = scaled;
            emit audioLevelChanged();
        }
    }
}

void VoiceInputManager::stopAndTranscribe()
{
    if (!_recording) {
        return;
    }

    _elapsedTimer.stop();
    if (_audioDevice) {
        _pcmBuffer.append(_audioDevice->readAll());
    }
    QByteArray pcm = std::move(_pcmBuffer);
    _pcmBuffer.clear();
    _pcmBuffer.squeeze();
    const QAudioFormat fmt = _format;
    _cleanupAudio();

    _recording = false;
    _audioLevel = 0.0;
    emit audioLevelChanged();

    const int minBytes = qMax(1000, fmt.sampleRate() * fmt.bytesPerFrame() / 5); // >= 0.2s
    if (pcm.size() < minBytes) {
        _statusText.clear();
        _setError(QStringLiteral("录音时间过短，请按住或稍作停顿后再结束"));
        return;
    }

    const QByteArray wav = _wrapPcmAsWav(pcm, fmt);
    if (wav.isEmpty()) {
        _setError(QStringLiteral("音频编码失败"));
        return;
    }

    _sendTranscriptionRequest(wav);
}

void VoiceInputManager::cancelRecording()
{
    _elapsedTimer.stop();
    _cleanupAudio();
    _pcmBuffer.clear();
    _pcmBuffer.squeeze();

    if (_activeReply) {
        _activeReply->abort();
        _activeReply->deleteLater();
        _activeReply = nullptr;
    }

    const bool changed = _recording || _transcribing || !_statusText.isEmpty();
    _recording = false;
    _transcribing = false;
    _audioLevel = 0.0;
    _statusText.clear();
    if (changed) {
        emit audioLevelChanged();
        emit stateChanged();
    }
}

void VoiceInputManager::clearError()
{
    if (_lastError.isEmpty()) {
        return;
    }
    _lastError.clear();
    emit stateChanged();
}

void VoiceInputManager::_cleanupAudio()
{
    if (_audioSource) {
        _audioSource->stop();
        _audioSource->deleteLater();
        _audioSource = nullptr;
    }
    _audioDevice = nullptr;
}

void VoiceInputManager::_setError(const QString &msg)
{
    _lastError = msg;
    _transcribing = false;
    _recording = false;
    _statusText.clear();
    emit stateChanged();
    emit errorOccurred(msg);
}

QString VoiceInputManager::_buildEndpointUrl(const QString &baseUrl)
{
    QString url = baseUrl.trimmed();
    while (url.endsWith(QLatin1Char('/'))) {
        url.chop(1);
    }
    if (url.endsWith(QLatin1String("/audio/transcriptions"), Qt::CaseInsensitive)) {
        return url;
    }
    return url + QStringLiteral("/audio/transcriptions");
}

QByteArray VoiceInputManager::_wrapPcmAsWav(const QByteArray &pcm, const QAudioFormat &fmt)
{
    const quint16 channels = static_cast<quint16>(qMax(1, fmt.channelCount()));
    const quint32 sampleRate = static_cast<quint32>(qMax(8000, fmt.sampleRate()));
    quint16 audioFormat = 1; // PCM
    quint16 bitsPerSample = 16;

    if (fmt.sampleFormat() == QAudioFormat::Float) {
        audioFormat = 3; // IEEE float
        bitsPerSample = 32;
    } else if (fmt.sampleFormat() == QAudioFormat::Int32) {
        audioFormat = 1;
        bitsPerSample = 32;
    } else if (fmt.sampleFormat() == QAudioFormat::UInt8) {
        audioFormat = 1;
        bitsPerSample = 8;
    }

    const quint16 blockAlign = static_cast<quint16>(channels * (bitsPerSample / 8));
    const quint32 byteRate = sampleRate * blockAlign;
    const quint32 dataSize = static_cast<quint32>(pcm.size());
    const quint32 riffSize = 36 + dataSize;

    QByteArray wav;
    wav.reserve(44 + pcm.size());
    QDataStream ds(&wav, QIODevice::WriteOnly);
    ds.setByteOrder(QDataStream::LittleEndian);

    ds.writeRawData("RIFF", 4);
    ds << riffSize;
    ds.writeRawData("WAVE", 4);
    ds.writeRawData("fmt ", 4);
    ds << static_cast<quint32>(16); // PCM fmt chunk size
    ds << audioFormat;
    ds << channels;
    ds << sampleRate;
    ds << byteRate;
    ds << blockAlign;
    ds << bitsPerSample;
    ds.writeRawData("data", 4);
    ds << dataSize;
    ds.writeRawData(pcm.constData(), pcm.size());

    return wav;
}

void VoiceInputManager::_sendTranscriptionRequest(const QByteArray &wavBytes)
{
    if (!_settings) {
        _setError(QStringLiteral("语音设置未初始化"));
        return;
    }

    const QString endpoint = _buildEndpointUrl(_settings->sttEffectiveBaseUrl());
    const QString apiKey = _settings->sttEffectiveApiKey();
    const QString model = _settings->sttModel().trimmed().isEmpty()
        ? QStringLiteral("whisper-1")
        : _settings->sttModel().trimmed();
    const QString lang = _settings->sttLanguage().trimmed();

    auto *multiPart = new QHttpMultiPart(QHttpMultiPart::FormDataType);

    QHttpPart filePart;
    filePart.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("audio/wav"));
    filePart.setHeader(QNetworkRequest::ContentDispositionHeader,
                       QStringLiteral("form-data; name=\"file\"; filename=\"voice.wav\""));
    filePart.setBody(wavBytes);
    multiPart->append(filePart);

    QHttpPart modelPart;
    modelPart.setHeader(QNetworkRequest::ContentDispositionHeader,
                        QStringLiteral("form-data; name=\"model\""));
    modelPart.setBody(model.toUtf8());
    multiPart->append(modelPart);

    if (!lang.isEmpty() && lang.compare(QLatin1String("auto"), Qt::CaseInsensitive) != 0) {
        QHttpPart langPart;
        langPart.setHeader(QNetworkRequest::ContentDispositionHeader,
                           QStringLiteral("form-data; name=\"language\""));
        langPart.setBody(lang.toUtf8());
        multiPart->append(langPart);
    }

    QNetworkRequest req{QUrl(endpoint)};
    if (!apiKey.isEmpty()) {
        req.setRawHeader(QByteArrayLiteral("Authorization"), QByteArrayLiteral("Bearer ") + apiKey.toUtf8());
    }
    req.setTransferTimeout(45000);

    _transcribing = true;
    _statusText = QStringLiteral("正在转写文字...");
    emit stateChanged();

    QNetworkReply *reply = _nam->post(req, multiPart);
    multiPart->setParent(reply);
    _activeReply = reply;

    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        const QByteArray body = reply->readAll();
        const auto netErr = reply->error();
        const QString errStr = reply->errorString();
        const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        reply->deleteLater();
        if (_activeReply == reply) {
            _activeReply = nullptr;
        }

        _transcribing = false;
        _statusText.clear();

        if (netErr == QNetworkReply::OperationCanceledError) {
            emit stateChanged();
            return;
        }

        if (netErr != QNetworkReply::NoError || httpStatus >= 400) {
            QString detail = errStr;
            const QJsonDocument errDoc = QJsonDocument::fromJson(body);
            if (errDoc.isObject()) {
                const QJsonObject obj = errDoc.object();
                if (obj.value(QStringLiteral("error")).isObject()) {
                    detail = obj.value(QStringLiteral("error")).toObject().value(QStringLiteral("message")).toString(detail);
                } else if (obj.contains(QStringLiteral("message"))) {
                    detail = obj.value(QStringLiteral("message")).toString(detail);
                }
            }
            _setError(QStringLiteral("语音转写失败 (%1)：%2").arg(httpStatus > 0 ? QString::number(httpStatus) : QStringLiteral("网络")).arg(detail));
            return;
        }

        QString text;
        const QJsonDocument doc = QJsonDocument::fromJson(body);
        if (doc.isObject()) {
            const QJsonObject obj = doc.object();
            text = obj.value(QStringLiteral("text")).toString().trimmed();
            if (text.isEmpty()) {
                text = obj.value(QStringLiteral("transcript")).toString().trimmed();
            }
        } else {
            text = QString::fromUtf8(body).trimmed();
        }

        if (text.isEmpty()) {
            _setError(QStringLiteral("未识别到有效语音内容，请靠近麦克风重试"));
            return;
        }

        _lastTranscript = text;
        _lastError.clear();
        emit stateChanged();
        emit transcriptionReady(text, _settings && _settings->sttAutoSend());
    });
}

QString VoiceInputManager::_formatDurationMs(qint64 ms)
{
    const qint64 secs = qMax<qint64>(0, ms / 1000);
    return QStringLiteral("%1:%2")
        .arg(secs / 60, 2, 10, QLatin1Char('0'))
        .arg(secs % 60, 2, 10, QLatin1Char('0'));
}
