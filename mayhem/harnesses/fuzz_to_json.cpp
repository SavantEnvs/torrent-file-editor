// The CLI's `--to-json src dst` path (main.cpp toJson()): parse a bencoded .torrent with
// Bencode::fromRaw, convert it with Bencode::toJson, serialize it with JsonConverter::stringify.
// main.cpp dereferences the fromRaw() result without a null check; the harness checks it so that
// every malformed file does not stop the fuzzer at the same (CLI-only) null dereference.
#include "bencode.h"
#include "jsonconverter.h"

#include <QByteArray>
#include <QString>
#include <QVariant>

#include <cstddef>
#include <cstdint>

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
    QByteArray raw(reinterpret_cast<const char *>(data), static_cast<int>(size));
    Bencode *bencode = Bencode::fromRaw(raw);
    if (!bencode)
        return 0;
    QVariant json = bencode->toJson();
    // Round trip back to bencode as the GUI's save does.
    QByteArray again = bencode->toRaw();
    (void)again;
    delete bencode;
    if (!json.isValid())
        return 0;
    QString str = JsonConverter::stringify(json);
    (void)str;
    return 0;
}
