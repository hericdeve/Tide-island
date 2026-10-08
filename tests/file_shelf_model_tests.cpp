#include "FileShelfModel.h"

#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>
#include <QUrl>

class FileShelfModelTests final : public QObject {
    Q_OBJECT

private:
    QTemporaryDir m_tempDir;

private slots:
    void initTestCase();
    void addsLocalFilesAndFoldersWithoutDuplicates();
    void parsesStandardAndGnomeUriLists();
    void reordersEntriesWithoutChangingCount();
    void refreshRemovesMissingEntries();
    void removeDoesNotDeleteSourceFiles();
    void removesEntryByFilePath();
    void clearDoesNotDeleteSourceFiles();
    void addsTextSnippetAsFileEntry();
    void rejectsEmptyTextSnippet();
    void pasteFromClipboardSafelyReturnsZeroWithoutGui();
    void addsLocalFilesFromRawPathStrings();
    void resolvesObsidianUrisAndWikilinks();
    void addsObsidianNotesToFileShelf();
};

namespace {
QString createFile(const QString &path)
{
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly))
        return QString();
    file.write("tide-file-shelf-test");
    file.close();
    return path;
}
}

void FileShelfModelTests::initTestCase()
{
    QVERIFY(m_tempDir.isValid());
    qputenv("XDG_DATA_HOME", m_tempDir.path().toLocal8Bit());
}

void FileShelfModelTests::addsLocalFilesAndFoldersWithoutDuplicates()
{
    QTemporaryDir directory;
    QVERIFY(directory.isValid());

    const QString longName = QStringLiteral("a very-long-file-name-for-the-shelf.txt");
    const QString filePath = createFile(directory.filePath(longName));
    QVERIFY(!filePath.isEmpty());

    FileShelfModel model;
    const QVariantList urls{
        QUrl::fromLocalFile(filePath),
        QUrl::fromLocalFile(directory.path()),
        QUrl::fromLocalFile(filePath),
    };
    QCOMPARE(model.addUrls(urls), 2);
    QCOMPARE(model.rowCount(), 2);

    const QVariantMap fileEntry = model.get(0);
    QCOMPARE(fileEntry.value(QStringLiteral("fileName")).toString(), longName);
    QVERIFY(fileEntry.value(QStringLiteral("uri")).toString().contains(QStringLiteral("%20")));
    QCOMPARE(fileEntry.value(QStringLiteral("displayName")).toString().size(), 22);
    QVERIFY(fileEntry.value(QStringLiteral("displayName")).toString().contains(QChar(0x2026)));
    QVERIFY(!fileEntry.value(QStringLiteral("iconName")).toString().isEmpty());
    QVERIFY(!fileEntry.value(QStringLiteral("directory")).toBool());

    const QVariantMap folderEntry = model.get(1);
    QCOMPARE(folderEntry.value(QStringLiteral("iconName")).toString(), QStringLiteral("folder"));
    QVERIFY(folderEntry.value(QStringLiteral("directory")).toBool());
}

void FileShelfModelTests::parsesStandardAndGnomeUriLists()
{
    QTemporaryDir directory;
    QVERIFY(directory.isValid());

    const QString firstPath = createFile(directory.filePath(QStringLiteral("first file.txt")));
    const QString secondPath = createFile(directory.filePath(QStringLiteral("second.txt")));
    QVERIFY(!firstPath.isEmpty());
    QVERIFY(!secondPath.isEmpty());

    FileShelfModel model;
    const QString payload = QStringLiteral("copy\n# ignored\n%1\r\n%2\n")
        .arg(QUrl::fromLocalFile(firstPath).toEncoded(), QUrl::fromLocalFile(secondPath).toEncoded());
    QCOMPARE(model.addUriList(payload), 2);
    QCOMPARE(model.rowCount(), 2);
}

void FileShelfModelTests::refreshRemovesMissingEntries()
{
    QTemporaryDir directory;
    QVERIFY(directory.isValid());

    const QString filePath = createFile(directory.filePath(QStringLiteral("temporary.txt")));
    QVERIFY(!filePath.isEmpty());

    FileShelfModel model;
    QCOMPARE(model.addUrls(QVariantList{QUrl::fromLocalFile(filePath)}), 1);
    QCOMPARE(model.rowCount(), 1);
    QVERIFY(QFile::remove(filePath));

    model.refresh();
    QCOMPARE(model.rowCount(), 0);
}

void FileShelfModelTests::reordersEntriesWithoutChangingCount()
{
    QTemporaryDir directory;
    QVERIFY(directory.isValid());

    const QString firstPath = createFile(directory.filePath(QStringLiteral("first.txt")));
    const QString secondPath = createFile(directory.filePath(QStringLiteral("second.txt")));
    const QString thirdPath = createFile(directory.filePath(QStringLiteral("third.txt")));
    FileShelfModel model;
    QCOMPARE(model.addUrls(QVariantList{
        QUrl::fromLocalFile(firstPath),
        QUrl::fromLocalFile(secondPath),
        QUrl::fromLocalFile(thirdPath),
    }), 3);

    QVERIFY(model.move(0, 2));
    QCOMPARE(model.rowCount(), 3);
    QCOMPARE(model.get(0).value(QStringLiteral("fileName")).toString(), QStringLiteral("second.txt"));
    QCOMPARE(model.get(2).value(QStringLiteral("fileName")).toString(), QStringLiteral("first.txt"));
    QVERIFY(model.move(2, 0));
    QCOMPARE(model.get(0).value(QStringLiteral("fileName")).toString(), QStringLiteral("first.txt"));
}

void FileShelfModelTests::clearDoesNotDeleteSourceFiles()
{
    QTemporaryDir directory;
    QVERIFY(directory.isValid());

    const QString filePath = createFile(directory.filePath(QStringLiteral("keep-me.txt")));
    QVERIFY(!filePath.isEmpty());

    FileShelfModel model;
    QCOMPARE(model.addUrls(QVariantList{QUrl::fromLocalFile(filePath)}), 1);
    model.clear();

    QCOMPARE(model.rowCount(), 0);
    QVERIFY(QFileInfo::exists(filePath));
}

void FileShelfModelTests::removeDoesNotDeleteSourceFiles()
{
    QTemporaryDir directory;
    QVERIFY(directory.isValid());

    const QString filePath = createFile(directory.filePath(QStringLiteral("remove-from-shelf.txt")));
    QVERIFY(!filePath.isEmpty());

    FileShelfModel model;
    QCOMPARE(model.addUrls(QVariantList{QUrl::fromLocalFile(filePath)}), 1);
    QVERIFY(model.removeAt(0));

    QCOMPARE(model.rowCount(), 0);
    QVERIFY(QFileInfo::exists(filePath));
}

void FileShelfModelTests::removesEntryByFilePath()
{
    QTemporaryDir directory;
    QVERIFY(directory.isValid());

    const QString path1 = createFile(directory.filePath(QStringLiteral("first.txt")));
    const QString path2 = createFile(directory.filePath(QStringLiteral("second.txt")));
    QVERIFY(!path1.isEmpty() && !path2.isEmpty());

    FileShelfModel model;
    QCOMPARE(model.addUrls(QVariantList{QUrl::fromLocalFile(path1), QUrl::fromLocalFile(path2)}), 2);
    QCOMPARE(model.rowCount(), 2);

    QVERIFY(model.removeFilePath(path1));
    QCOMPARE(model.rowCount(), 1);
    QCOMPARE(model.get(0).value(QStringLiteral("fileName")).toString(), QStringLiteral("second.txt"));

    QVERIFY(!model.removeFilePath(QStringLiteral("nonexistent.txt")));
    QCOMPARE(model.rowCount(), 1);

    QVERIFY(model.removeFilePath(path2));
    QCOMPARE(model.rowCount(), 0);
}

void FileShelfModelTests::addsTextSnippetAsFileEntry()
{
    FileShelfModel model;
    const QString snippet = QStringLiteral("echo 'Hello Tide Island!'\nSecond line of snippet.");
    const int added = model.addTextSnippet(snippet, QStringLiteral("Custom Shell Snippet"));
    QCOMPARE(added, 1);
    QCOMPARE(model.rowCount(), 1);

    const QVariantMap entry = model.get(0);
    QVERIFY(entry.value(QStringLiteral("isSnippet")).toBool());
    QCOMPARE(entry.value(QStringLiteral("snippetText")).toString(), snippet);
    QVERIFY(entry.value(QStringLiteral("fileName")).toString().contains(QStringLiteral("Custom Shell Snippet")));
    QVERIFY(entry.value(QStringLiteral("filePath")).toString().endsWith(QStringLiteral(".txt")));
    QVERIFY(QFile::exists(entry.value(QStringLiteral("filePath")).toString()));

    QFile file(entry.value(QStringLiteral("filePath")).toString());
    QVERIFY(file.open(QIODevice::ReadOnly | QIODevice::Text));
    QCOMPARE(QString::fromUtf8(file.readAll()), snippet);
}

void FileShelfModelTests::rejectsEmptyTextSnippet()
{
    FileShelfModel model;
    QCOMPARE(model.addTextSnippet(QStringLiteral("")), 0);
    QCOMPARE(model.addTextSnippet(QStringLiteral("   \n\t   ")), 0);
    QCOMPARE(model.rowCount(), 0);
}

void FileShelfModelTests::pasteFromClipboardSafelyReturnsZeroWithoutGui()
{
    FileShelfModel model;
    QCOMPARE(model.pasteFromClipboard(), 0);
}

void FileShelfModelTests::addsLocalFilesFromRawPathStrings()
{
    QTemporaryDir directory;
    QVERIFY(directory.isValid());

    const QString filePath = createFile(directory.filePath(QStringLiteral("raw_path.txt")));
    QVERIFY(!filePath.isEmpty());

    FileShelfModel model;
    // Pass raw string path instead of QUrl
    const QVariantList stringList{filePath, directory.path()};
    QCOMPARE(model.addUrls(stringList), 2);
    QCOMPARE(model.rowCount(), 2);

    const QVariantMap entry = model.get(0);
    QCOMPARE(entry.value(QStringLiteral("filePath")).toString(), filePath);
    QVERIFY(entry.value(QStringLiteral("exists")).toBool());
}

void FileShelfModelTests::resolvesObsidianUrisAndWikilinks()
{
    QTemporaryDir obsidianDir;
    QVERIFY(obsidianDir.isValid());

    QTemporaryDir vaultDir;
    QVERIFY(vaultDir.isValid());

    // Create a mock obsidian.json
    const QString configFile = obsidianDir.filePath(QStringLiteral("obsidian.json"));
    QFile file(configFile);
    QVERIFY(file.open(QIODevice::WriteOnly | QIODevice::Text));
    const QString jsonContent = QStringLiteral(
        "{\"vaults\":{\"test_vault_id\":{\"path\":\"%1\",\"open\":true}}}"
    ).arg(vaultDir.path());
    file.write(jsonContent.toUtf8());
    file.close();

    qputenv("OBSIDIAN_CONFIG_DIR", obsidianDir.path().toLocal8Bit());

    // Create note files in vault
    const QString dailyPath = createFile(vaultDir.filePath(QStringLiteral("DailyNote.md")));
    QVERIFY(!dailyPath.isEmpty());

    QDir(vaultDir.path()).mkpath(QStringLiteral("Subfolder"));
    const QString deepPath = createFile(vaultDir.filePath(QStringLiteral("Subfolder/DeepNote.md")));
    QVERIFY(!deepPath.isEmpty());

    FileShelfModel model;

    // 1. Resolve obsidian:// with vault ID and explicit file name
    QCOMPARE(model.resolveToFilePath(QStringLiteral("obsidian://open?vault=test_vault_id&file=DailyNote")), dailyPath);

    // 2. Resolve obsidian:// with vault directory name
    const QString vaultName = QFileInfo(vaultDir.path()).fileName();
    const QString encodedPath = QStringLiteral("Subfolder%2FDeepNote.md");
    QCOMPARE(model.resolveToFilePath(QStringLiteral("obsidian://open?vault=%1&file=%2").arg(vaultName, encodedPath)), deepPath);

    // 3. Resolve obsidian:// across subdirectories by note name
    QCOMPARE(model.resolveToFilePath(QStringLiteral("obsidian://open?vault=test_vault_id&file=DeepNote")), deepPath);

    // 4. Resolve obsidian:// with path parameter
    QCOMPARE(model.resolveToFilePath(QStringLiteral("obsidian://open?path=%1").arg(QString::fromUtf8(QUrl::toPercentEncoding(dailyPath)))), dailyPath);

    // 5. Resolve wikilink [[DailyNote]]
    QCOMPARE(model.resolveToFilePath(QStringLiteral("[[DailyNote]]")), dailyPath);
    QCOMPARE(model.resolveToFilePath(QStringLiteral("[[DailyNote|My Custom Alias]]")), dailyPath);
    QCOMPARE(model.resolveToFilePath(QStringLiteral("[[DeepNote#Heading 1]]")), deepPath);

    // 6. Resolve markdown link
    QCOMPARE(model.resolveToFilePath(QStringLiteral("[Note Link](obsidian://open?vault=test_vault_id&file=DailyNote)")), dailyPath);

    // 7. Non-existent note returns empty string
    QCOMPARE(model.resolveToFilePath(QStringLiteral("obsidian://open?vault=test_vault_id&file=GhostNote")), QString());
}

void FileShelfModelTests::addsObsidianNotesToFileShelf()
{
    QTemporaryDir obsidianDir;
    QVERIFY(obsidianDir.isValid());

    QTemporaryDir vaultDir;
    QVERIFY(vaultDir.isValid());

    const QString configFile = obsidianDir.filePath(QStringLiteral("obsidian.json"));
    QFile file(configFile);
    QVERIFY(file.open(QIODevice::WriteOnly | QIODevice::Text));
    file.write(QStringLiteral("{\"vaults\":{\"v1\":{\"path\":\"%1\",\"open\":true}}}").arg(vaultDir.path()).toUtf8());
    file.close();

    qputenv("OBSIDIAN_CONFIG_DIR", obsidianDir.path().toLocal8Bit());

    const QString notePath = createFile(vaultDir.filePath(QStringLiteral("Standup.md")));
    QVERIFY(!notePath.isEmpty());

    FileShelfModel model;

    // Add via QUrl
    const QVariantList urls{QUrl(QStringLiteral("obsidian://open?vault=v1&file=Standup"))};
    QCOMPARE(model.addUrls(urls), 1);
    QCOMPARE(model.rowCount(), 1);

    const QVariantMap entry = model.get(0);
    QCOMPARE(entry.value(QStringLiteral("filePath")).toString(), notePath);
    QCOMPARE(entry.value(QStringLiteral("fileName")).toString(), QStringLiteral("Standup.md"));
    QVERIFY(entry.value(QStringLiteral("exists")).toBool());

    // Duplicate check: adding again should return 0
    QCOMPARE(model.addUrls(urls), 0);
    QCOMPARE(model.rowCount(), 1);

    // Add another note via addUriList
    const QString subNotePath = createFile(vaultDir.filePath(QStringLiteral("Sprint.md")));
    QVERIFY(!subNotePath.isEmpty());
    QCOMPARE(model.addUriList(QStringLiteral("obsidian://open?vault=v1&file=Sprint\r\n")), 1);
    QCOMPARE(model.rowCount(), 2);
    QCOMPARE(model.get(1).value(QStringLiteral("fileName")).toString(), QStringLiteral("Sprint.md"));
}

QTEST_GUILESS_MAIN(FileShelfModelTests)

#include "file_shelf_model_tests.moc"
