#pragma once

#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QStringList>
#include <QUrl>
#include <QVariantList>
#include <QVariantMap>

class FilePicker;

struct PicturesPaths {
    QString program;          // jarvis-image executable, empty when not found
    QString historyFile;      // ~/.local/share/jarvis-chat/pictures-history.json
    QString picturesDir;      // default ~/Pictures/Jarvis
    QString baseUrl;          // optional override (for tests against a local stub server)

    static PicturesPaths defaults();
};

// Local Nano Banana picture studio backend for Jarvis Chat.
// Starts `jarvis-image --serve` lazily when the Pictures view opens, talks to it
// over loopback HTTP, tracks pending multi-variation generations, edit version
// chains (sidecar editOf), reference image chips, and the last 30 prompts.
// Never logs or persists the Gemini API key.
class Pictures : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString status READ status NOTIFY stateChanged)
    Q_PROPERTY(QString error READ error NOTIFY stateChanged)
    Q_PROPERTY(int port READ port NOTIFY stateChanged)
    Q_PROPERTY(QString baseUrl READ baseUrl NOTIFY stateChanged)
    Q_PROPERTY(bool hasKey READ hasKey NOTIFY modelsChanged)
    Q_PROPERTY(QString picturesDir READ picturesDir NOTIFY modelsChanged)
    Q_PROPERTY(QString picturesPath READ picturesPath NOTIFY modelsChanged)
    Q_PROPERTY(bool savingKey READ savingKey NOTIFY stateChanged)
    Q_PROPERTY(QString keyError READ keyError NOTIFY stateChanged)
    Q_PROPERTY(bool loadingGallery READ loadingGallery NOTIFY galleryChanged)
    Q_PROPERTY(QVariantList models READ models NOTIFY modelsChanged)
    Q_PROPERTY(QStringList aspects READ aspects NOTIFY modelsChanged)
    Q_PROPERTY(QString selectedModel READ selectedModel WRITE setSelectedModel NOTIFY selectionChanged)
    Q_PROPERTY(QString selectedModelLabel READ selectedModelLabel NOTIFY selectionChanged)
    Q_PROPERTY(QString selectedAspect READ selectedAspect WRITE setSelectedAspect NOTIFY selectionChanged)
    Q_PROPERTY(QString selectedSize READ selectedSize WRITE setSelectedSize NOTIFY selectionChanged)
    Q_PROPERTY(QStringList availableSizes READ availableSizes NOTIFY selectionChanged)
    Q_PROPERTY(int variations READ variations WRITE setVariations NOTIFY selectionChanged)
    Q_PROPERTY(double unitPrice READ unitPrice NOTIFY selectionChanged)
    Q_PROPERTY(double totalPrice READ totalPrice NOTIFY selectionChanged)
    Q_PROPERTY(bool expensive READ expensive NOTIFY selectionChanged)
    Q_PROPERTY(QVariantList gallery READ gallery NOTIFY galleryChanged)
    Q_PROPERTY(QVariantList pending READ pending NOTIFY pendingChanged)
    Q_PROPERTY(QVariantList references READ references NOTIFY referencesChanged)
    Q_PROPERTY(QStringList history READ history NOTIFY historyChanged)
    Q_PROPERTY(bool editing READ editing NOTIFY editingChanged)
    Q_PROPERTY(QString editError READ editError NOTIFY editingChanged)

public:
    static constexpr int kMaxHistory = 30;
    static constexpr double kExpensiveThreshold = 0.20;

    explicit Pictures(const PicturesPaths &paths = PicturesPaths::defaults(), FilePicker *picker = nullptr,
                      QObject *parent = nullptr);
    ~Pictures() override;

    QString status() const { return m_status; }
    QString error() const { return m_error; }
    int port() const { return m_port; }
    QString baseUrl() const { return m_baseUrl; }
    bool hasKey() const { return m_hasKey; }
    QString picturesDir() const { return m_picturesDir; }
    QString picturesPath() const { return m_picturesPath; }
    bool savingKey() const { return m_savingKey; }
    QString keyError() const { return m_keyError; }
    bool loadingGallery() const { return m_loadingGallery; }
    QVariantList models() const { return m_models; }
    QStringList aspects() const { return m_aspects; }
    QString selectedModel() const { return m_selectedModel; }
    QString selectedModelLabel() const;
    QString selectedAspect() const { return m_selectedAspect; }
    QString selectedSize() const { return m_selectedSize; }
    QStringList availableSizes() const;
    int variations() const { return m_variations; }
    double unitPrice() const;
    double totalPrice() const;
    bool expensive() const;
    QVariantList gallery() const { return m_gallery; }
    QVariantList pending() const { return m_pending; }
    QVariantList references() const { return m_references; }
    QStringList history() const { return m_history; }
    bool editing() const { return m_editing; }
    QString editError() const { return m_editError; }

    void setSelectedModel(const QString &modelId);
    void setSelectedAspect(const QString &aspect);
    void setSelectedSize(const QString &size);
    void setVariations(int count);

    // Pure helpers (unit-tested).
    static double computeTotal(double unitPriceUsd, int variations);
    static bool isExpensiveUnit(double unitPriceUsd);
    static QString formatPrice(double usd, bool detailed = false);
    static QVariantList buildVersionChain(const QVariantList &gallery, const QString &filename);

    Q_INVOKABLE void ensureStarted();
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void loadModels();
    Q_INVOKABLE void loadGallery();
    Q_INVOKABLE double priceFor(const QString &modelId, const QString &size) const;
    Q_INVOKABLE QString formatUsd(double usd, bool detailed = false) const;
    Q_INVOKABLE QVariantList versionChain(const QString &filename) const;
    Q_INVOKABLE void generate(const QString &prompt);
    Q_INVOKABLE void generateMoreLike(const QVariantMap &item);
    Q_INVOKABLE void retryPending(const QString &id);
    Q_INVOKABLE void dismissPending(const QString &id);
    Q_INVOKABLE void editImage(const QString &filename, const QString &instruction, const QString &maskDataUrl);
    Q_INVOKABLE void saveApiKey(const QString &key);
    Q_INVOKABLE void pickReferences();
    Q_INVOKABLE void addReferencePath(const QString &localPath);
    Q_INVOKABLE void addReferenceUrls(const QList<QUrl> &urls);
    Q_INVOKABLE void removeReference(int index);
    Q_INVOKABLE void clearReferences();
    Q_INVOKABLE void recordPrompt(const QString &prompt);
    Q_INVOKABLE void clearHistory();
    Q_INVOKABLE bool copyImageToClipboard(const QString &localPath);
    Q_INVOKABLE void revealInFolder(const QString &localPath);

    // Exposed for unit tests (avoids needing a running HTTP server for pure model checks).
    void setModelsForTest(const QVariantList &models, const QString &defaultModel = {});
    void setGalleryForTest(const QVariantList &gallery);

signals:
    void stateChanged();
    void modelsChanged();
    void selectionChanged();
    void galleryChanged();
    void pendingChanged();
    void referencesChanged();
    void historyChanged();
    void editingChanged();
    void editFinished(const QVariantMap &image);
    void problem(const QString &message);
    void done(const QString &message);

private:
    struct PendingJob {
        QString id;
        QString kind;    // "loading" or "error"
        QString status;
        QString aspect;
        QString prompt;
        QString model;
        QString size;
        QString error;
        QVariantList refsPayload;
    };

    void loadHistory();
    void saveHistory();
    void syncPendingList();
    void dispatchJob(const QString &id);
    QVariantMap currentModelMap() const;
    void normalizeSizeForModel();
    static QString mimeForPath(const QString &path);
    static QVariantMap encodeRefFile(const QString &path);

    PicturesPaths m_paths;
    FilePicker *m_picker = nullptr;
    QNetworkAccessManager m_net;
    QPointer<QProcess> m_server;
    QByteArray m_stdoutBuf;

    QString m_status = QStringLiteral("idle");
    QString m_error;
    int m_port = 0;
    QString m_baseUrl;
    bool m_hasKey = false;
    QString m_picturesDir = QStringLiteral("~/Pictures/Jarvis");
    QString m_picturesPath;
    bool m_savingKey = false;
    QString m_keyError;
    bool m_loadingGallery = false;

    QVariantList m_models;
    QStringList m_aspects = {QStringLiteral("1:1"), QStringLiteral("16:9"), QStringLiteral("9:16"),
                             QStringLiteral("4:5"), QStringLiteral("3:2")};
    QString m_selectedModel = QStringLiteral("gemini-nano-banana-3");
    QString m_selectedAspect = QStringLiteral("16:9");
    QString m_selectedSize = QStringLiteral("1K");
    int m_variations = 1;

    QVariantList m_gallery;
    QList<PendingJob> m_jobs;
    QVariantList m_pending;
    QVariantList m_references;
    QStringList m_history;
    int m_nextJobSeq = 1;
    bool m_editing = false;
    QString m_editError;
};
