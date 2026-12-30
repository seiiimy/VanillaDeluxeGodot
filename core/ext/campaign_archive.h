// Data-only reader for the exact, digest-checked Windows offline package.
// Its first solid block is one raw LZMA2 stream. Only the verified US delta
// is exposed. No extraction paths, executable loading or shell commands.
#pragma once
#include "campaign_delta.h"
#include "lzma/Lzma2Dec.h"
#include <stdlib.h>

namespace vd_archive {
constexpr uint32_t ArchiveBytes = 29835248;
constexpr uint32_t BlockStart = 32, PackedBytes = 11558280;
constexpr uint32_t UnpackedBytes = 57554654, DeltaStart = 46052601, DeltaBytes = 11452880;
static_assert(BlockStart + PackedBytes <= ArchiveBytes && DeltaStart + DeltaBytes <= UnpackedBytes, "archive layout");

struct Offline {
    uint8_t *buffer = nullptr;
    ~Offline() { free(buffer); }
    Offline() = default;
    Offline(const Offline &) = delete;
    Offline &operator=(const Offline &) = delete;
    bool open(vd_delta::Input &blob) {
        if (blob.left != ArchiveBytes || !blob.data || memcmp(blob.data, "7z\xbc\xaf\x27\x1c", 6)) return false;
        const ISzAlloc allocator = {
            [](ISzAllocPtr, size_t n) -> void * { return malloc(n); },
            [](ISzAllocPtr, void *p) { free(p); }
        };
        buffer = static_cast<uint8_t *>(malloc(UnpackedBytes));
        if (!buffer) return false;
        size_t input = PackedBytes, output = UnpackedBytes;
        ELzmaStatus status = LZMA_STATUS_NOT_SPECIFIED;
        if (Lzma2Decode(buffer, &output, blob.data + BlockStart, &input, 28,
                        LZMA_FINISH_END, &status, &allocator) != SZ_OK ||
                status != LZMA_STATUS_FINISHED_WITH_MARK || input != PackedBytes || output != UnpackedBytes) return false;
        blob = {buffer + DeltaStart, DeltaBytes};
        return true;
    }
};
}
