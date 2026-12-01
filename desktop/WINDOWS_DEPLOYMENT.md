# Windows deployment

The [Desktop packages workflow](../.github/workflows/desktop-packages.yml) targets Windows x64 with MSVC 2022 and Qt 6.8.3. Its Windows ZIP contains `Velune-Desktop/velune.exe`. Extract the entire folder before launching and install the Microsoft Visual C++ 2015–2022 Redistributable (x64) if needed.

The workflow builds `velune` and `velune-login` with matching Qt Quick and WebEngine modules, OpenSSL and QtKeychain. The Windows packager stages the dependencies with `windeployqt` and checks that the packaged program and audio helper start. Google sign-in, actual audio output, library access and Connect still require functional validation on Windows.

The packager verifies the pinned downloads for libmpv, FFmpeg, yt-dlp and Deno before staging them. It records their download URLs and checksums under `notices/`. The Qt-free helper stays in `native/` and loads `native/lib/mpv-2.dll`.

To attach both Desktop archives to a published GitHub Release, run **Velune Desktop packages** from `main` with its existing tag in `release_tag`. Both packaging jobs must succeed and the tagged Desktop sources must match the built sources. For build artifacts only, leave `release_tag` blank.
