#pragma once

#include <QList>
#include <QObject>
#include <QUrl>

// Open dialogs, behind an interface so tests can inject a fake picker.
// After Omacut's src/filepicker.h (MIT, David Heinemeier Hansson).
class FilePicker : public QObject {
    Q_OBJECT

public:
    explicit FilePicker(QObject *parent = nullptr) : QObject(parent) {}
    virtual ~FilePicker() = default;

    virtual void pickFolder(const QString &current) = 0;
    virtual void pickFiles(const QString &current) = 0;

signals:
    void folderSelected(const QUrl &url);
    void filesSelected(const QList<QUrl> &urls);
    void failed(const QString &message);
};
