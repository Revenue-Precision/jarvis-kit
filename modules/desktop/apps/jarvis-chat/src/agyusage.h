#pragma once

#include <QDateTime>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QVariantList>

// Antigravity's usage limits (Gemini, and the Claude and GPT models it also
// offers), from `agy usage --json`: a quick local read, no AI call. Each group
// of models shares a weekly and a 5-hour limit.
class AgyUsage : public QObject {
    Q_OBJECT
    // checking (before the first answer), ok, or off (agy missing, signed
    // out, or it printed something we can't read).
    Q_PROPERTY(QString state READ state NOTIFY changed)
    Q_PROPERTY(bool installed READ installed CONSTANT)
    Q_PROPERTY(bool loading READ loading NOTIFY changed)
    // [{name, models, buckets: [{id, window, used (0..1), reset (ms since the epoch, 0 when unused)}]}]
    Q_PROPERTY(QVariantList groups READ groups NOTIFY changed)
    // The fullest limit across every group, 0..1, for the HUD.
    Q_PROPERTY(double peak READ peak NOTIFY changed)
    Q_PROPERTY(QString peakGroup READ peakGroup NOTIFY changed)
    Q_PROPERTY(QString peakWindow READ peakWindow NOTIFY changed)

public:
    explicit AgyUsage(const QString &agy, QObject *parent = nullptr);
    ~AgyUsage() override;

    QString state() const { return m_state; }
    bool installed() const { return !m_agy.isEmpty(); }
    bool loading() const { return !m_process.isNull(); }
    QVariantList groups() const { return m_groups; }
    double peak() const { return m_peak; }
    QString peakGroup() const { return m_peakGroup; }
    QString peakWindow() const { return m_peakWindow; }

    // Runs `agy usage --json` in the background (once at a time).
    Q_INVOKABLE void refresh();

    // The groups from that JSON, checked; empty when it isn't usage data.
    static QVariantList parse(const QByteArray &json);

signals:
    void changed();

private:
    void take(const QByteArray &out, bool ok);

    QString m_agy;
    QString m_state = "checking";
    QVariantList m_groups;
    double m_peak = 0;
    QString m_peakGroup;
    QString m_peakWindow;
    QPointer<QProcess> m_process;
};
