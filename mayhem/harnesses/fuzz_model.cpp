// The GUI's open path: MainWindow::open() reads a .torrent and hands the bytes to
// BencodeModel::setRaw(), then fills the window from the model's getters. This harness drives the
// model the same way without a window (a QCoreApplication is enough for a QAbstractItemModel).
// One model per input, so no state is carried between inputs.
#include "bencodemodel.h"

#include <QByteArray>
#include <QCoreApplication>
#include <QDateTime>
#include <QModelIndex>
#include <QStringList>
#include <QTextCodec>

#include <cstddef>
#include <cstdint>

static void walk(BencodeModel &model, const QModelIndex &parent, int depth)
{
    if (depth > 64)
        return;
    int rows = model.rowCount(parent);
    for (int r = 0; r < rows; ++r) {
        for (int c = 0; c < model.columnCount(parent); ++c) {
            QModelIndex idx = model.index(r, c, parent);
            model.data(idx, Qt::DisplayRole);
            model.data(idx, Qt::EditRole);
            model.flags(idx);
        }
        walk(model, model.index(r, 0, parent), depth + 1);
    }
}

extern "C" int LLVMFuzzerInitialize(int *argc, char ***argv)
{
    static QCoreApplication *app = new QCoreApplication(*argc, *argv);
    (void)app;
    return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
    QByteArray raw(reinterpret_cast<const char *>(data), static_cast<int>(size));
    BencodeModel model;
    model.setRaw(raw);
    // MainWindow::open: pick the codec the torrent declares (as upstream's "use encoding from
    // torrent file" does), then read every field the window shows.
    QTextCodec *codec = QTextCodec::codecForName(model.encoding().toLatin1());
    if (codec)
        model.setTextCodec(codec);
    model.name();
    model.privateTorrent();
    model.source();
    model.url();
    model.publisher();
    model.createdBy();
    model.creationTime();
    model.pieceSize();
    model.pieces();
    model.hash();
    model.magnetLink();
    model.comment();
    model.trackers();
    model.files();
    model.totalSize();
    model.isValid();
    walk(model, QModelIndex(), 0);
    model.toJson();
    model.toRaw();
    return 0;
}
