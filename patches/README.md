# Patches

`winecoreaudio-render-buffer.patch` fixes crackling audio by halving the CoreAudio device buffer for render streams.
Its `unix_create_stream` hunk comes from Bridgeplay ([`winecoreaudio-patch/winecx-render-buffer.patch`](https://github.com/raymondchins/Bridgeplay/blob/6cf4b007985f9924a90a3bdf5325031bfe5be476/winecoreaudio-patch/winecx-render-buffer.patch),
commit `6cf4b00`), a fork of NotProton, unchanged apart from line offsets. For runtime-v4.9.0 it was rebased onto
winecx `aa8cf4a` plus winecx-gptk's `patches/` series, and a second hunk applies the same half-period buffer in
`move_stream_to_device` (added by that series' 0005), which otherwise resets the device buffer to a full period when a
stream follows the default output to another device. The patch keeps Bridgeplay's license, GPL-3.0. It patches Wine's
`dlls/winecoreaudio.drv/coreaudio.c`, which is LGPL-2.1-or-later, so the patched file and the `winecoreaudio.so`
built from it are distributed under GPL-3.0.

Measured on an M3 Pro (built-in speakers, 48 kHz, 2026-12-01) with counters in `ca_render_cb`: ME LE asks for a
512-frame period and the device accepts 15 - 4096, so the patch does halve the device buffer. Even stock, though, ME1
itself had no underruns over several minutes of play (70 - 80 ms queued); only the ME LE launcher's streams ran short
now and then. The crackle heard over the stream came from after Wine, so this patch didn't change it there.
