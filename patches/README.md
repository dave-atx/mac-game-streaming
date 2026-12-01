# Patches

`winecoreaudio-render-buffer.patch` fixes crackling audio by halving the CoreAudio device buffer for render streams.
Its `unix_create_stream` hunk comes from Bridgeplay ([`winecoreaudio-patch/winecx-render-buffer.patch`](https://github.com/raymondchins/Bridgeplay/blob/6cf4b007985f9924a90a3bdf5325031bfe5be476/winecoreaudio-patch/winecx-render-buffer.patch),
commit `6cf4b00`), a fork of NotProton, unchanged apart from line offsets. For runtime-v4.9.0 it was rebased onto
winecx `aa8cf4a` plus winecx-gptk's `patches/` series, and a second hunk applies the same half-period buffer in
`move_stream_to_device` (added by that series' 0005), which otherwise resets the device buffer to a full period when a
stream follows the default output to another device. The patch keeps Bridgeplay's license, GPL-3.0. It patches Wine's
`dlls/winecoreaudio.drv/coreaudio.c`, which is LGPL-2.1-or-later, so the patched file and the `winecoreaudio.so`
built from it are distributed under GPL-3.0.
