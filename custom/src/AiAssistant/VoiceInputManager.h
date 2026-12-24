#pragma once

#include <QtCore/QBuffer>
#include <QtCore/QByteArray>
#include <QtCore/QElapsedTimer>
#include <QtCore/QObject>
#include <QtCore/QPointer>
#include <QtCore/QString>
#include <QtCore/QTimer>
#include <QtMultimedia/QAudioFormat>

class QAudioSource;
class QNetworkAccessManager;
class QNetworkReply;
class SmartGCSAiSettings;

/// Captures microphone audio via Qt6 Multimedia and transcribes it using any OpenAI-compatible STT endpoint.
class VoiceInputManager : public QObject
{
    Q_OBJECT

    Q_PROPERTY(bool recording READ recording NOTIFY stateChanged)
    Q_PROPERTY(bool transcribing READ transcribing NOTIFY stateChanged)
    Q_PROPERTY(bool configured READ configured NOTIFY configChanged)
    Q_PROPERTY(bool autoSend READ autoSend NOTIFY configChanged)
    Q_PROPERTY(bool micAvailable READ micAvailable NOTIFY stateChanged)
    Q_PROPERTY(double audioLevel READ audioLevel NOTIFY audioLevelChanged)
    Q_PROPERTY(QString elapsedText READ elapsedText NOTIFY elapsedChanged)
    Q_PROPERTY(QString statusText READ statusText NOTIFY stateChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY stateChanged)
    Q_PROPERTY(QString lastTranscript READ lastTranscript NOTIFY stateChanged)

public:
    explicit VoiceInputManager(SmartGCSAiSettings *settings, QObject *parent = nullptr);
    ~VoiceInputManager() override;

    bool recording() const { return _recording; }
    bool transcribing() const { return _transcribing; }
    bool configured() const;
    bool autoSend() const;
    bool micAvailable() const;
    double audioLevel() const { return _audioLevel; }
    QString elapsedText() const { return _elapsedText; }
    QString statusText() const { return _statusText; }
    QString lastError() const { return _lastError; }
    QString lastTranscript() const { return _lastTranscript; }

    Q_INVOKABLE void toggleRecording();
    Q_INVOKABLE void startRecording();
    Q_INVOKABLE void stopAndTranscribe();
    Q_INVOKABLE void cancelRecording();
    Q_INVOKABLE void clearError();

signals:
    void stateChanged();
    void configChanged();
    void audioLevelChanged();
    void elapsedChanged();
    void transcriptionReady(const QString &text, bool autoSend);
    void errorOccurred(const QString &message);

private:
    void _onAudioDataReady();
    void _setError(const QString &msg);
    void _cleanupAudio();
    void _sendTranscriptionRequest(const QByteArray &wavBytes);
    static QByteArray _wrapPcmAsWav(const QByteArray &pcm, const QAudioFormat &fmt);
    static QString _buildEndpointUrl(const QString &baseUrl);
    static QString _formatDurationMs(qint64 ms);

    static constexpr qint64 kMaxRecordingMs = 60 * 1000;

    SmartGCSAiSettings *_settings = nullptr;
    QNetworkAccessManager *_nam = nullptr;
    QAudioSource *_audioSource = nullptr;
    QIODevice *_audioDevice = nullptr;
    QAudioFormat _format;
    QByteArray _pcmBuffer;
    QPointer<QNetworkReply> _activeReply;
    QTimer _elapsedTimer;
    QElapsedTimer _recordTimer;

    bool _recording = false;
    bool _transcribing = false;
    double _audioLevel = 0.0;
    QString _elapsedText = QStringLiteral("00:00");
    QString _statusText;
    QString _lastError;
    QString _lastTranscript;
};
