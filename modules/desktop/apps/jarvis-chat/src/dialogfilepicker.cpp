#include "dialogfilepicker.h"

#include <QFileDialog>

void DialogFilePicker::pickFolder(const QString &current) {
    const QUrl url = QFileDialog::getExistingDirectoryUrl(nullptr, tr("Choose a working folder"),
                                                          QUrl::fromLocalFile(current));
    if (!url.isEmpty())
        emit folderSelected(url);
}

void DialogFilePicker::pickFiles(const QString &current) {
    const QList<QUrl> urls = QFileDialog::getOpenFileUrls(nullptr, tr("Attach files"), QUrl::fromLocalFile(current));
    if (!urls.isEmpty())
        emit filesSelected(urls);
}
