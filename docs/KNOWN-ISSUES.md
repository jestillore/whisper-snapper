# Known MetalWhisper 0.2.2 issues

Whisper Snapper works around these bugs in the MetalWhisper binaries it uses. Once they are fixed
upstream, bump the package version in `project.yml` and relax the matching guard.

1. **Every file fails with "Audio decode failed … (OSStatus error -39)".**
   The library reads audio with `AVAudioFile.read(into:)` and treats any error as fatal, but current
   macOS throws `eofErr` (-39) after the last frame. Whisper Snapper decodes audio itself with
   `AVAssetReader` (`Sources/SnapperCore/AudioDecoder.swift`) and calls `transcribeAudio` with
   16 kHz mono samples. Regression test: `AudioDecoderTests`.

2. **tiny, base, small and medium models return an empty transcript.**
   `generateWithEncoderOutput:` guesses the encoder's hidden size by trying 1280 first, and 1500 × d is
   divisible by 1280 for every Whisper size, so only 1280-wide models (large-v1/v2/v3, turbo,
   distil-large-v2/v3) decode. The built-in list offers only those, and a pasted Hugging Face model is
   checked after loading (`ModelCompatibility`), so you get an explanation instead of an empty result.
   Regression test: `ModelCompatibilityTests`.

3. **Word timestamps give wrong times.**
   With word timestamps on, later segments restart at 0:00 or repeat earlier times; with them off, all
   times are correct. This can't be fixed from outside the library, so the app shows a warning under
   the toggle.
