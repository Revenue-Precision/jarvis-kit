#include "pictures.h"

#include "backend.h"
#include "filepicker.h"
#include "platform.h"

#include <QClipboard>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSaveFile>
#include <QSet>
#include <QStandardPaths>
#include <algorithm>
#include <cmath>

namespace {
QString parseErrorFromReply(QNetworkReply *reply, const QByteArray &body) {
    const QJsonDocument doc = QJsonDocument::fromJson(body);
    if (doc.isObject()) {
        const QString msg = doc.object().value("error").toString().trimmed();
        if (!msg.isEmpty())
            return msg;
    }
    return reply->errorString();
}
}  // namespace

PicturesPaths PicturesPaths::defaults() {
    PicturesPaths paths;
    const QString overrideBin = qEnvironmentVariable("JARVIS_IMAGE_BIN").trimmed();
    if (!overrideBin.isEmpty() && Platform::isProgram(overrideBin)) {
        paths.program = overrideBin;
    } else {
        const QString localBin = QDir::homePath() + "/.local/bin/jarvis-image";
        if (Platform::isProgram(localBin))
            paths.program = localBin;
        else
            paths.program = BackendPaths::findProgram(QStringLiteral("jarvis-image"));
    }

    const QString own = qEnvironmentVariable("JARVIS_CHAT_DATA_DIR");
    const QString dataDir = own.isEmpty()
                                ? QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/jarvis-chat"
                                : own;
    paths.historyFile = dataDir + "/pictures-history.json";
    paths.picturesDir = QDir::homePath() + "/Pictures/Jarvis";
    return paths;
}

Pictures::Pictures(const PicturesPaths &paths, FilePicker *picker, QObject *parent)
    : QObject(parent), m_paths(paths), m_picker(picker), m_picturesPath(paths.picturesDir) {
    loadHistory();
    if (m_picker) {
        connect(m_picker, &FilePicker::filesSelected, this, &Pictures::addReferenceUrls);
        connect(m_picker, &FilePicker::failed, this, &Pictures::problem);
    }
}

Pictures::~Pictures() {
    if (m_server) {
        m_server->disconnect(this);
        if (m_server->state() != QProcess::NotRunning) {
            m_server->terminate();
            if (!m_server->waitForFinished(800))
                m_server->kill();
        }
    }
}

// ---- Pure logic helpers ----

double Pictures::computeTotal(double unitPriceUsd, int variations) {
    const int n = qBound(1, variations, 4);
    if (unitPriceUsd <= 0.0 || !std::isfinite(unitPriceUsd))
        return 0.0;
    return unitPriceUsd * n;
}

bool Pictures::isExpensiveUnit(double unitPriceUsd) {
    return std::isfinite(unitPriceUsd) && unitPriceUsd > kExpensiveThreshold;
}

QString Pictures::formatPrice(double usd, bool detailed) {
    if (!std::isfinite(usd) || usd <= 0.0)
        return {};
    if (detailed && usd < 0.10) {
        QString s = QString::number(usd, 'f', 3);
        if (s.endsWith('0'))
            s.chop(1);
        return QStringLiteral("$") + s;
    }
    return QStringLiteral("$") + QString::number(usd, 'f', 2);
}

QVariantList Pictures::buildVersionChain(const QVariantList &gallery, const QString &filename) {
    if (filename.isEmpty())
        return {};
    QHash<QString, QVariantMap> byName;
    byName.reserve(gallery.size());
    for (const QVariant &v : gallery) {
        const QVariantMap map = v.toMap();
        const QString name = map.value("filename").toString();
        if (!name.isEmpty())
            byName.insert(name, map);
    }
    if (!byName.contains(filename))
        return {};

    QVariantMap root = byName.value(filename);
    QSet<QString> seen{root.value("filename").toString()};
    while (true) {
        const QString parentName = root.value("editOf").toString();
        if (parentName.isEmpty() || !byName.contains(parentName) || seen.contains(parentName))
            break;
        root = byName.value(parentName);
        seen.insert(parentName);
    }

    QVariantList chain;
    chain.append(root);
    QSet<QString> visited{root.value("filename").toString()};
    QString headName = root.value("filename").toString();
    while (true) {
        QList<QVariantMap> children;
        for (const QVariant &v : gallery) {
            const QVariantMap m = v.toMap();
            const QString name = m.value("filename").toString();
            if (m.value("editOf").toString() == headName && !visited.contains(name))
                children.append(m);
        }
        if (children.isEmpty())
            break;
        std::sort(children.begin(), children.end(), [](const QVariantMap &a, const QVariantMap &b) {
            const QString ca = a.value("createdAt").toString();
            const QString cb = b.value("createdAt").toString();
            if (ca != cb)
                return ca < cb;
            return a.value("filename").toString() < b.value("filename").toString();
        });
        const QVariantMap &next = children.last();
        headName = next.value("filename").toString();
        visited.insert(headName);
        chain.append(next);
    }
    return chain;
}

// ---- Model & pricing accessors ----

QVariantMap Pictures::currentModelMap() const {
    for (const QVariant &v : m_models) {
        const QVariantMap m = v.toMap();
        if (m.value("id").toString() == m_selectedModel)
            return m;
    }
    return m_models.isEmpty() ? QVariantMap{} : m_models.first().toMap();
}

QString Pictures::selectedModelLabel() const {
    const QVariantMap m = currentModelMap();
    const QString label = m.value("label").toString();
    return label.isEmpty() ? QStringLiteral("Nano Banana 3") : label;
}

QStringList Pictures::availableSizes() const {
    const QVariantMap m = currentModelMap();
    QStringList out;
    for (const QVariant &s : m.value("sizes").toList())
        out.append(s.toString());
    return out;
}

double Pictures::priceFor(const QString &modelId, const QString &size) const {
    QVariantMap target;
    for (const QVariant &v : m_models) {
        const QVariantMap m = v.toMap();
        if (m.value("id").toString() == modelId) {
            target = m;
            break;
        }
    }
    if (target.isEmpty())
        return 0.0;
    const QVariantMap prices = target.value("prices").toMap();
    if (!size.isEmpty() && prices.contains(size))
        return prices.value(size).toDouble();
    if (prices.contains("1K"))
        return prices.value("1K").toDouble();
    return target.value("price").toDouble();
}

double Pictures::unitPrice() const {
    const QVariantMap m = currentModelMap();
    const QString id = m.value("id").toString();
    if (id.isEmpty())
        return 0.0;
    return priceFor(id, m_selectedSize);
}

double Pictures::totalPrice() const {
    return computeTotal(unitPrice(), m_variations);
}

bool Pictures::expensive() const {
    return isExpensiveUnit(unitPrice());
}

QString Pictures::formatUsd(double usd, bool detailed) const {
    return formatPrice(usd, detailed);
}

QVariantList Pictures::versionChain(const QString &filename) const {
    return buildVersionChain(m_gallery, filename);
}

void Pictures::normalizeSizeForModel() {
    const QStringList sizes = availableSizes();
    if (sizes.isEmpty()) {
        m_selectedSize.clear();
        return;
    }
    if (!sizes.contains(m_selectedSize)) {
        const QString def = currentModelMap().value("defaultSize").toString();
        m_selectedSize = sizes.contains(def) ? def : sizes.first();
    }
}

void Pictures::setSelectedModel(const QString &modelId) {
    if (modelId == m_selectedModel || modelId.isEmpty())
        return;
    m_selectedModel = modelId;
    normalizeSizeForModel();
    emit selectionChanged();
}

void Pictures::setSelectedAspect(const QString &aspect) {
    if (aspect == m_selectedAspect || aspect.isEmpty())
        return;
    m_selectedAspect = aspect;
    emit selectionChanged();
}

void Pictures::setSelectedSize(const QString &size) {
    if (size == m_selectedSize)
        return;
    m_selectedSize = size;
    emit selectionChanged();
}

void Pictures::setVariations(int count) {
    const int clamped = qBound(1, count, 4);
    if (clamped == m_variations)
        return;
    m_variations = clamped;
    emit selectionChanged();
}

void Pictures::setModelsForTest(const QVariantList &models, const QString &defaultModel) {
    m_models = models;
    if (!defaultModel.isEmpty())
        m_selectedModel = defaultModel;
    else if (!m_models.isEmpty())
        m_selectedModel = m_models.first().toMap().value("id").toString();
    normalizeSizeForModel();
    emit modelsChanged();
    emit selectionChanged();
}

void Pictures::setGalleryForTest(const QVariantList &gallery) {
    m_gallery = gallery;
    emit galleryChanged();
}

// ---- Server lifecycle ----

void Pictures::ensureStarted() {
    if (!m_paths.baseUrl.isEmpty()) {
        if (m_baseUrl != m_paths.baseUrl || m_status != "ready") {
            m_baseUrl = m_paths.baseUrl;
            m_status = QStringLiteral("ready");
            m_error.clear();
            emit stateChanged();
        }
        refresh();
        return;
    }

    if (m_status == "ready" && !m_baseUrl.isEmpty() && m_server && m_server->state() == QProcess::Running) {
        refresh();
        return;
    }
    if (m_status == "starting")
        return;

    if (m_paths.program.isEmpty()) {
        m_status = QStringLiteral("missing");
        m_error = tr("jarvis-image isn't installed in ~/.local/bin.");
        emit stateChanged();
        return;
    }

    if (m_server) {
        m_server->disconnect(this);
        if (m_server->state() != QProcess::NotRunning)
            m_server->kill();
        m_server->deleteLater();
    }

    m_server = new QProcess(this);
    m_stdoutBuf.clear();
    m_port = 0;
    m_baseUrl.clear();
    m_status = QStringLiteral("starting");
    m_error.clear();
    emit stateChanged();

    connect(m_server, &QProcess::readyReadStandardOutput, this, [this] {
        if (!m_server || m_port > 0)
            return;
        m_stdoutBuf += m_server->readAllStandardOutput();
        const int nl = m_stdoutBuf.indexOf('\n');
        if (nl < 0)
            return;
        const QString firstLine = QString::fromUtf8(m_stdoutBuf.left(nl)).trimmed();
        bool ok = false;
        const int port = firstLine.toInt(&ok);
        if (ok && port > 0 && port <= 65535) {
            m_port = port;
            m_baseUrl = QStringLiteral("http://127.0.0.1:%1").arg(port);
            m_status = QStringLiteral("ready");
            m_error.clear();
            emit stateChanged();
            refresh();
        } else {
            m_status = QStringLiteral("error");
            m_error = tr("jarvis-image didn't report a port.");
            emit stateChanged();
        }
    });

    connect(m_server, &QProcess::errorOccurred, this, [this](QProcess::ProcessError) {
        if (m_status == "ready")
            return;
        m_status = QStringLiteral("error");
        m_error = tr("Couldn't start jarvis-image.");
        emit stateChanged();
    });

    connect(m_server, qOverload<int, QProcess::ExitStatus>(&QProcess::finished), this,
            [this](int code, QProcess::ExitStatus) {
                if (m_status == "starting") {
                    const QString err = QString::fromUtf8(m_server ? m_server->readAllStandardError() : QByteArray()).trimmed();
                    m_status = QStringLiteral("error");
                    m_error = err.isEmpty() ? tr("jarvis-image exited (%1).").arg(code) : err;
                    emit stateChanged();
                } else if (m_status == "ready") {
                    m_status = QStringLiteral("idle");
                    m_port = 0;
                    m_baseUrl.clear();
                    emit stateChanged();
                }
            });

    Platform::start(m_server, m_paths.program, {QStringLiteral("--serve")});
}

void Pictures::refresh() {
    if (m_baseUrl.isEmpty())
        return;
    loadModels();
    loadGallery();
}

void Pictures::loadModels() {
    if (m_baseUrl.isEmpty())
        return;
    QNetworkRequest req(QUrl(m_baseUrl + QStringLiteral("/api/models")));
    QNetworkReply *reply = m_net.get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        reply->deleteLater();
        const QByteArray body = reply->readAll();
        if (reply->error() != QNetworkReply::NoError) {
            emit problem(parseErrorFromReply(reply, body));
            return;
        }
        const QJsonObject obj = QJsonDocument::fromJson(body).object();
        m_hasKey = obj.value("hasKey").toBool();
        if (obj.contains("picturesDir"))
            m_picturesDir = obj.value("picturesDir").toString();
        if (obj.contains("picturesPath"))
            m_picturesPath = obj.value("picturesPath").toString();

        QVariantList models;
        for (const QJsonValue &val : obj.value("models").toArray())
            models.append(val.toObject().toVariantMap());
        m_models = models;

        QStringList aspects;
        for (const QJsonValue &val : obj.value("aspects").toArray())
            aspects.append(val.toString());
        if (!aspects.isEmpty())
            m_aspects = aspects;

        const QString defModel = obj.value("defaultModel").toString();
        bool found = false;
        for (const QVariant &v : m_models) {
            if (v.toMap().value("id").toString() == m_selectedModel) {
                found = true;
                break;
            }
        }
        if (!found) {
            if (!defModel.isEmpty())
                m_selectedModel = defModel;
            else if (!m_models.isEmpty())
                m_selectedModel = m_models.first().toMap().value("id").toString();
        }
        normalizeSizeForModel();
        emit modelsChanged();
        emit selectionChanged();
    });
}

void Pictures::loadGallery() {
    if (m_baseUrl.isEmpty())
        return;
    m_loadingGallery = true;
    emit galleryChanged();
    QNetworkRequest req(QUrl(m_baseUrl + QStringLiteral("/api/gallery")));
    QNetworkReply *reply = m_net.get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        reply->deleteLater();
        m_loadingGallery = false;
        const QByteArray body = reply->readAll();
        if (reply->error() != QNetworkReply::NoError) {
            emit galleryChanged();
            return;
        }
        const QJsonObject obj = QJsonDocument::fromJson(body).object();
        QVariantList items;
        for (const QJsonValue &val : obj.value("images").toArray()) {
            QVariantMap m = val.toObject().toVariantMap();
            const QString relUrl = m.value("url").toString();
            if (relUrl.startsWith('/'))
                m.insert("url", m_baseUrl + relUrl);
            items.append(m);
        }
        m_gallery = items;
        emit galleryChanged();
    });
}

// ---- API key (never printed or logged) ----

void Pictures::saveApiKey(const QString &key) {
    const QString trimmed = key.trimmed();
    if (trimmed.isEmpty() || m_baseUrl.isEmpty()) {
        m_keyError = tr("Paste a Gemini API key first.");
        emit stateChanged();
        return;
    }
    m_savingKey = true;
    m_keyError.clear();
    emit stateChanged();

    QNetworkRequest req(QUrl(m_baseUrl + QStringLiteral("/api/key")));
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    const QByteArray payload = QJsonDocument(QJsonObject{{QStringLiteral("key"), trimmed}}).toJson(QJsonDocument::Compact);
    QNetworkReply *reply = m_net.post(req, payload);
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        reply->deleteLater();
        m_savingKey = false;
        const QByteArray body = reply->readAll();
        if (reply->error() != QNetworkReply::NoError) {
            m_keyError = parseErrorFromReply(reply, body);
            emit stateChanged();
            return;
        }
        m_hasKey = true;
        m_keyError.clear();
        emit stateChanged();
        emit modelsChanged();
        loadGallery();
        emit done(tr("Gemini key saved."));
    });
}

// ---- Generation & Edit ----

void Pictures::syncPendingList() {
    QVariantList out;
    out.reserve(m_jobs.size());
    for (const PendingJob &j : m_jobs) {
        out.append(QVariantMap{
            {QStringLiteral("id"), j.id},
            {QStringLiteral("kind"), j.kind},
            {QStringLiteral("status"), j.status},
            {QStringLiteral("aspect"), j.aspect},
            {QStringLiteral("prompt"), j.prompt},
            {QStringLiteral("model"), j.model},
            {QStringLiteral("size"), j.size},
            {QStringLiteral("error"), j.error},
        });
    }
    m_pending = out;
    emit pendingChanged();
}

void Pictures::generate(const QString &prompt) {
    const QString clean = prompt.trimmed();
    if (clean.isEmpty() || m_baseUrl.isEmpty())
        return;
    recordPrompt(clean);

    QVariantList encodedRefs;
    for (const QVariant &v : m_references) {
        const QString path = v.toMap().value("path").toString();
        const QVariantMap enc = encodeRefFile(path);
        if (!enc.isEmpty())
            encodedRefs.append(enc);
    }

    const int n = qBound(1, m_variations, 4);
    QStringList ids;
    for (int i = n - 1; i >= 0; --i) {
        PendingJob job;
        job.id = QStringLiteral("job-%1").arg(m_nextJobSeq++);
        job.kind = QStringLiteral("loading");
        job.status = n > 1 ? tr("Generating %1/%2…").arg(i + 1).arg(n) : tr("Generating…");
        job.aspect = m_selectedAspect;
        job.prompt = clean;
        job.model = m_selectedModel;
        job.size = m_selectedSize;
        job.refsPayload = encodedRefs;
        m_jobs.prepend(job);
        ids.prepend(job.id);
    }
    syncPendingList();
    for (const QString &id : ids)
        dispatchJob(id);
}

void Pictures::generateMoreLike(const QVariantMap &item) {
    const QString prompt = item.value("prompt").toString().trimmed();
    if (prompt.isEmpty() || m_baseUrl.isEmpty())
        return;
    PendingJob job;
    job.id = QStringLiteral("job-%1").arg(m_nextJobSeq++);
    job.kind = QStringLiteral("loading");
    job.status = tr("Generating…");
    job.aspect = item.value("aspect").toString().isEmpty() ? m_selectedAspect : item.value("aspect").toString();
    job.prompt = prompt;
    job.model = item.value("model").toString().isEmpty() ? m_selectedModel : item.value("model").toString();
    job.size = item.value("size").toString();
    m_jobs.prepend(job);
    syncPendingList();
    dispatchJob(job.id);
}

void Pictures::dispatchJob(const QString &id) {
    auto it = std::find_if(m_jobs.begin(), m_jobs.end(), [&](const PendingJob &j) { return j.id == id; });
    if (it == m_jobs.end() || m_baseUrl.isEmpty())
        return;

    it->kind = QStringLiteral("loading");
    it->error.clear();
    syncPendingList();

    QJsonObject obj{
        {QStringLiteral("prompt"), it->prompt},
        {QStringLiteral("model"), it->model},
        {QStringLiteral("aspect"), it->aspect},
    };
    if (!it->size.isEmpty())
        obj.insert(QStringLiteral("size"), it->size);
    if (!it->refsPayload.isEmpty()) {
        QJsonArray arr;
        for (const QVariant &r : it->refsPayload)
            arr.append(QJsonObject::fromVariantMap(r.toMap()));
        obj.insert(QStringLiteral("refs"), arr);
    }

    QNetworkRequest req(QUrl(m_baseUrl + QStringLiteral("/api/generate")));
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    QNetworkReply *reply = m_net.post(req, QJsonDocument(obj).toJson(QJsonDocument::Compact));
    connect(reply, &QNetworkReply::finished, this, [this, reply, id] {
        reply->deleteLater();
        const QByteArray body = reply->readAll();
        auto jt = std::find_if(m_jobs.begin(), m_jobs.end(), [&](const PendingJob &j) { return j.id == id; });
        if (reply->error() != QNetworkReply::NoError) {
            if (jt != m_jobs.end()) {
                jt->kind = QStringLiteral("error");
                jt->error = parseErrorFromReply(reply, body);
                syncPendingList();
            }
            return;
        }
        if (jt != m_jobs.end()) {
            m_jobs.erase(jt);
            syncPendingList();
        }
        loadGallery();
    });
}

void Pictures::retryPending(const QString &id) {
    dispatchJob(id);
}

void Pictures::dismissPending(const QString &id) {
    auto it = std::find_if(m_jobs.begin(), m_jobs.end(), [&](const PendingJob &j) { return j.id == id; });
    if (it == m_jobs.end())
        return;
    m_jobs.erase(it);
    syncPendingList();
}

void Pictures::editImage(const QString &filename, const QString &instruction, const QString &maskDataUrl) {
    const QString clean = instruction.trimmed();
    if (filename.isEmpty() || clean.isEmpty() || m_baseUrl.isEmpty() || m_editing)
        return;
    m_editing = true;
    m_editError.clear();
    emit editingChanged();

    QJsonObject obj{
        {QStringLiteral("image"), filename},
        {QStringLiteral("instruction"), clean},
    };
    if (!m_selectedModel.isEmpty())
        obj.insert(QStringLiteral("model"), m_selectedModel);
    if (!maskDataUrl.trimmed().isEmpty())
        obj.insert(QStringLiteral("mask"), maskDataUrl.trimmed());

    QNetworkRequest req(QUrl(m_baseUrl + QStringLiteral("/api/edit")));
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    QNetworkReply *reply = m_net.post(req, QJsonDocument(obj).toJson(QJsonDocument::Compact));
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        reply->deleteLater();
        m_editing = false;
        const QByteArray body = reply->readAll();
        if (reply->error() != QNetworkReply::NoError) {
            m_editError = parseErrorFromReply(reply, body);
            emit editingChanged();
            return;
        }
        const QJsonObject resObj = QJsonDocument::fromJson(body).object();
        QVariantMap img = resObj.value("image").toObject().toVariantMap();
        const QString relUrl = img.value("url").toString();
        if (relUrl.startsWith('/'))
            img.insert("url", m_baseUrl + relUrl);
        if (!img.isEmpty())
            m_gallery.prepend(img);
        emit galleryChanged();
        emit editingChanged();
        loadGallery();
        if (!img.isEmpty())
            emit editFinished(img);
    });
}

// ---- References ----

QString Pictures::mimeForPath(const QString &path) {
    const QString ext = QFileInfo(path).suffix().toLower();
    if (ext == "png")
        return QStringLiteral("image/png");
    if (ext == "jpg" || ext == "jpeg")
        return QStringLiteral("image/jpeg");
    if (ext == "webp")
        return QStringLiteral("image/webp");
    return {};
}

QVariantMap Pictures::encodeRefFile(const QString &path) {
    const QString mime = mimeForPath(path);
    if (mime.isEmpty())
        return {};
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return {};
    const QByteArray bytes = file.readAll();
    if (bytes.isEmpty())
        return {};
    return QVariantMap{
        {QStringLiteral("mimeType"), mime},
        {QStringLiteral("data"), QString::fromLatin1(bytes.toBase64())},
    };
}

void Pictures::pickReferences() {
    if (!m_picker)
        return;
    const QString startDir = QDir(m_picturesPath).exists() ? m_picturesPath : QDir::homePath();
    m_picker->pickFiles(startDir);
}

void Pictures::addReferencePath(const QString &localPath) {
    const QFileInfo info(localPath);
    const QString mime = mimeForPath(localPath);
    if (!info.exists() || !info.isFile() || mime.isEmpty()) {
        emit problem(tr("Reference pictures must be PNG, JPEG or WebP files."));
        return;
    }
    const QString abs = info.absoluteFilePath();
    for (const QVariant &v : m_references) {
        if (v.toMap().value("path").toString() == abs)
            return;
    }
    m_references.append(QVariantMap{
        {QStringLiteral("name"), info.fileName()},
        {QStringLiteral("path"), abs},
        {QStringLiteral("previewUrl"), QUrl::fromLocalFile(abs).toString()},
        {QStringLiteral("mimeType"), mime},
    });
    emit referencesChanged();
}

void Pictures::addReferenceUrls(const QList<QUrl> &urls) {
    for (const QUrl &u : urls) {
        const QString local = u.isLocalFile() ? u.toLocalFile() : u.toString();
        if (!local.isEmpty())
            addReferencePath(local);
    }
}

void Pictures::removeReference(int index) {
    if (index < 0 || index >= m_references.size())
        return;
    m_references.removeAt(index);
    emit referencesChanged();
}

void Pictures::clearReferences() {
    if (m_references.isEmpty())
        return;
    m_references.clear();
    emit referencesChanged();
}

// ---- Prompt history (last 30) ----

void Pictures::loadHistory() {
    QFile file(m_paths.historyFile);
    if (!file.open(QIODevice::ReadOnly))
        return;
    const QJsonArray arr = QJsonDocument::fromJson(file.readAll()).array();
    QStringList out;
    for (const QJsonValue &v : arr) {
        const QString s = v.toString().trimmed();
        if (!s.isEmpty() && !out.contains(s))
            out.append(s);
        if (out.size() >= kMaxHistory)
            break;
    }
    m_history = out;
}

void Pictures::saveHistory() {
    if (m_paths.historyFile.isEmpty())
        return;
    QDir().mkpath(QFileInfo(m_paths.historyFile).absolutePath());
    QSaveFile file(m_paths.historyFile);
    QJsonArray arr;
    for (const QString &s : m_history)
        arr.append(s);
    if (file.open(QIODevice::WriteOnly)) {
        file.write(QJsonDocument(arr).toJson(QJsonDocument::Compact));
        file.commit();
    }
}

void Pictures::recordPrompt(const QString &prompt) {
    const QString clean = prompt.trimmed();
    if (clean.isEmpty())
        return;
    m_history.removeAll(clean);
    m_history.prepend(clean);
    while (m_history.size() > kMaxHistory)
        m_history.removeLast();
    saveHistory();
    emit historyChanged();
}

void Pictures::clearHistory() {
    if (m_history.isEmpty())
        return;
    m_history.clear();
    saveHistory();
    emit historyChanged();
}

// ---- Clipboard & Reveal ----

bool Pictures::copyImageToClipboard(const QString &localPath) {
    QImage img(localPath);
    if (img.isNull())
        return false;
    if (QClipboard *cb = QGuiApplication::clipboard()) {
        cb->setImage(img);
        emit done(tr("Copied picture to clipboard."));
        return true;
    }
    return false;
}

void Pictures::revealInFolder(const QString &localPath) {
    const QFileInfo info(localPath);
    const QString target = info.exists() ? info.absoluteFilePath() : m_picturesPath;
#ifdef Q_OS_MACOS
    if (QFileInfo(target).isFile()) {
        QProcess::startDetached(QStringLiteral("open"), {QStringLiteral("-R"), target});
        return;
    }
#elif defined(Q_OS_WIN)
    if (QFileInfo(target).isFile()) {
        QProcess::startDetached(QStringLiteral("explorer.exe"),
                                {QStringLiteral("/select,") + QDir::toNativeSeparators(target)});
        return;
    }
#endif
    const QString folder = QFileInfo(target).isDir() ? target : QFileInfo(target).absolutePath();
    QDesktopServices::openUrl(QUrl::fromLocalFile(folder));
}
