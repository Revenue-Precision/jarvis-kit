#pragma once

#include <QFileSystemWatcher>
#include <QHash>
#include <QJsonValue>
#include <QLocale>
#include <QTimer>
#include <QTranslator>

// Follows the language picked in the app's Settings, else the one picked under
// Omarchy's Setup > Language, else the system's own (a Mac's preferred
// language). Catalogs are
// flat JSON objects from English source text to translation, one per Omarchy
// language code (i18n/da.json, i18n/pt-BR.json), so QML keeps plain
// qsTr("Save") and C++ keeps tr("Save"). A counted string,
// qsTr("%n clips", "", count), maps to an object of plural forms keyed by
// CLDR category ({"one": "%n klip", "other": "%n klip"}).
class Translator : public QTranslator {
    Q_OBJECT
    Q_PROPERTY(QString language READ language NOTIFY changed)
    // What Settings shows: "auto" (follow the desktop) or a catalog code.
    Q_PROPERTY(QString choice READ choice NOTIFY changed)

public:
    // With no languageFile, the real setup: the app's own choice file, then
    // Omarchy's, then the system language. Tests pass one file and nothing
    // else is consulted.
    explicit Translator(const QString &languageFile = {}, const QString &catalogDirectory = ":/i18n",
                        QObject *parent = nullptr);

    QString language() const { return m_language; }
    QString choice() const;
    // "auto" forgets the choice; anything else is kept in the choice file.
    Q_INVOKABLE void choose(const QString &code);
    bool isEmpty() const override { return m_strings.isEmpty(); }
    QString translate(const char *context, const char *sourceText, const char *disambiguation = nullptr,
                      int n = -1) const override;

    static QString readLanguage(const QString &path);
    // The system's preferred language as a catalog code ("pt", "pt-BR", "en").
    static QString systemLanguage(const QStringList &uiLanguages);
    static QString pluralCategory(const QString &language, long long count);
    static QLocale formatLocale(const QString &language);

signals:
    void changed();

private:
    void reload();

    QString resolve() const;

    QString m_languageFile;
    QString m_choiceFile;  // empty in tests
    bool m_followSystem = false;
    QString m_catalogDirectory;
    QString m_language;
    QHash<QString, QJsonValue> m_strings;
    QFileSystemWatcher m_watcher;
    QTimer m_debounce;
};
