// The CLI's `--from-json src dst` path (main.cpp fromJson()): decode the file as UTF-8, parse it
// with JsonConverter::parse (vendored json-parser.c), build a Bencode tree with Bencode::fromJson
// and serialize it with Bencode::toRaw.
#include "bencode.h"
#include "jsonconverter.h"

#include <QByteArray>
#include <QString>
#include <QVariant>

#include <cstddef>
#include <cstdint>

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size)
{
    QString str = QString::fromUtf8(reinterpret_cast<const char *>(data), static_cast<int>(size));
    QVariant variant = JsonConverter::parse(str);
    if (!variant.isValid())
        return 0;
    Bencode *bencode = Bencode::fromJson(variant);
    if (!bencode)
        return 0;
    QByteArray raw = bencode->toRaw();
    (void)raw;
    delete bencode;
    return 0;
}
