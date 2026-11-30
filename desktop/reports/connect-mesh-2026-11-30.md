# Connect mesh transport and playback transfer — 2026-11-30

## Implemented behavior

- Desktop keeps the same listening port while attaching, following another device, and explicitly detaching. Only process shutdown closes the listener. This removes the close/rebind path that left advertised endpoints refusing connections.
- Mobile starts a TLS listener and advertises itself as well as discovering peers. It can coordinate a session and render or control playback; TV remains able to change songs and select an output.
- Selecting a device already in the session requests an ownership transfer without detaching or replacing the queue. Selecting a member through its advertised endpoint receives an authenticated `redirect` to the current coordinator. `transferTarget` preserves the selected output across that redirect.
- Redirects accept bounded numeric LAN endpoints, verify the destination certificate again, reject repeated identities, and do not replay a transfer after an ambiguous disconnect.
- Updated members advertise `listeningPort` and `meshVersion: 1` in their join message. The coordinator includes their observed addresses and capabilities in its existing device list. Members establish additional direct TLS links, with the lower certificate fingerprint dialing each pair. Older members without this capability do not receive mesh connection attempts.
- Auxiliary `mesh`/`meshReady` links require the current session and authenticated membership. They carry audio and asset RPC directly between members, with heartbeats, bounded frames, reconnects, and cleanup on membership/session changes. They do not change audio ownership.
- Audio transfer still prepares the destination paused, waits for source release acknowledgement, and commits a new ownership epoch. Destination preparation permits up to 145 seconds, within the coordinator's 150-second preparation deadline. Failure after an uncertain release remains paused.

## Scope and remaining work

This is the first mesh transport stage. Playback state, commands, and ownership commits still use one session coordinator, which can be a phone, desktop, or TV. There is no automatic coordinator election, migration, or alternate control route if that coordinator disappears. A surviving auxiliary media link does not grant playback ownership. This work does not yet provide an uninterrupted session after coordinator loss.

Auxiliary endpoint dialing currently uses numeric IPv4 LAN addresses. Newly advertised member endpoints and redirects require updated participants for the new behavior. Installed applications were not replaced or launched during implementation validation; see the later deployment status below.

## Changed implementation and tests

- `app/src/main/kotlin/com/nikhil/yt/connect/ConnectPolicy.kt`
- `app/src/main/kotlin/com/nikhil/yt/connect/ConnectTransport.kt`
- `app/src/main/kotlin/com/nikhil/yt/handover/HandoverController.kt`
- `app/src/test/kotlin/com/nikhil/yt/connect/ConnectPolicyTest.kt`
- `app/src/test/kotlin/com/nikhil/yt/connect/ConnectTransportTest.kt`
- `desktop/CMakeLists.txt` (adds `ConnectMesh.cpp`; existing UI changes retained)
- `desktop/src/services/ConnectClient.cpp` and `ConnectClient.h`
- `desktop/src/services/ConnectHost.cpp` and `ConnectHost.h`
- `desktop/src/services/ConnectMesh.cpp` and `ConnectMesh.h`
- `desktop/src/services/MusicServiceConnect.cpp`
- `desktop/tests/ConnectHandoverTests.cpp`

## Validation

- `bash desktop/scripts/build-linux.sh`: passed, including the Qt Quick application and native helper build.
- `ctest --test-dir desktop/build-qml -R '^connect-handover$' --output-on-failure`: passed (43.92 seconds); includes real isolated loopback TLS and fake audio-engine acknowledgement. Covers three-device state/seek/song synchronization, stable listener ports, selecting a member through another coordinator, cyclic routes, preparation failure and retry, direct cached audio in both directions, interrupted mesh link reconnect, and delayed preparation beyond the old 24-second timeout.
- `JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64 ./gradlew :app:compileMobileUniversalDebugKotlin :app:compileTvUniversalDebugKotlin --console=plain`: passed; shared controller compiled for both device variants.
- `JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64 ./gradlew -p tools/connect-core-tests test --console=plain`: 36 JVM tests passed, including real TLS transport, capability exchange, route validation, transfer policy, and library merge tests.
- `git diff --check`: passed.

A real phone/desktop/TV check remains necessary for NSD discovery, Android service lifecycle, actual audio output, and Wi-Fi interruption/reconnect. Next check: use updated participants, transfer phone → desktop → TV → phone, then change songs and seek from each controller; verify one audible renderer and a preserved queue/position. Test coordinator loss separately; automatic failover is outside this stage.

## Requested deployment

- Desktop package rebuilt using the existing audited audio/tools/QML runtime. Dependency checks passed.
- Installed at `/home/mohamed/.local/lib/velune`; the installed main executable and native audio helper SHA-256 hashes match `desktop/build-qml`. The preceding installation is retained at `/home/mohamed/.local/lib/velune-previous-20261130-231435`. The application was not launched by the installer.
- Phone ADB connection at `192.168.1.12:40371` succeeded. Existing package: `com.nikhil.yt`, version `1.4.9` / `10409`. An in-place update requires its existing Release signing credentials, which are unavailable. The user requested proceeding without those keys, so a separate test APK was built: `com.nikhil.yt.debug`, `1.4.10-connect-test` / `10410`, signed with the local debug certificate. `:app:assembleMobileUniversalDebug` passed; APK signature and package/version checks passed. No installed phone data was removed. Wireless ADB disconnected, then USB device `b631c7e0` became available. `adb -s b631c7e0 install -r` succeeded. Package inspection confirmed test version `10410`, while the original `com.nikhil.yt` remains at `10409`. The test activity was launched successfully for user testing. APK: `app/build/outputs/apk/mobileUniversal/debug/app-mobile-universal-debug.apk`.
- TV at its documented address `192.168.1.3:5555` was unreachable (`No route to host`), so deployment there was deferred as requested.

## Follow-up: playback presence and volume permissions

The TV was subsequently reached at `192.168.1.11:5555`. Its first test installation (`10410`) succeeded and its activity ran. The later fixes below were built and installed as `10411` (`1.4.11-connect-test` on mobile; `1.4.11-connect-test-tv` on TV). Both test apps were launched and their package versions checked. Original Release apps remain at `10409`, with their data retained.

### Playback discovery and transfer

- Desktop polls a bounded set of discovered endpoints over authenticated, read-only `status`/`presence` connections. The response includes renderer identity, playing/paused status and queue availability, without joining or exchanging a library. It refreshes every five seconds; stale or disconnected status is cleared.
- The device list shows `Playing here` / `Playback paused here` and a direct `Play on this computer` or `Transfer playback` action instead of an unqualified `Join session`. The local output button can take playback from a uniquely identified remote session before joining it.
- `preservePlayback` separates pulling a remote session from sending the computer's own queue. Taking playback keeps the source queue/index/position, even when the computer has a different paused checkpoint.
- Connecting no longer releases a local desktop source before the destination is ready. An already running matching source adopts session ownership without reopening audio. Mobile similarly avoids rebuilding its current source merely to adopt its first local ownership state.
- Closing a status probe cannot emit primary peer-loss cleanup or cancel that peer's audio requests.

### Volume permissions

- Mobile advertises `deviceVolume.remoteControllable: false`; desktop disables mute/volume controls for that renderer and also rejects outgoing volume commands at the Connect boundary. Mobile's existing receiver-side refusal of remote system-volume commands remains in force.
- Desktop and TV keep remote volume support. Mobile routes volume to the current renderer, including a desktop peer behind a TV coordinator, rather than requiring the renderer to be the coordinator.
- The optional capability survives full and incremental frames, with legacy desktop/TV compatibility retained. It is separate from the device's hardware fixed-volume flag.

### Verification and deployment

- Desktop source/QML/native build passed; Connect handover suite passed in 51.15 seconds. New cases cover passive presence, preserving a remote queue when taking playback, preserving an already loaded source on preparation failure, volume refusal for a phone renderer, and phone-to-desktop volume through a coordinator.
- `-PconnectTestBuildType=debug :app:testMobileUniversalDebugUnitTest --tests com.nikhil.yt.handover.HandoverVolumeTest`: eight tests passed. Combined mobile/TV Debug APK builds passed. APK signatures, package IDs and `10411` version codes were verified before `adb install -r`; both installations returned `Success`.
- Desktop was repackaged and installed, with the installed executable SHA-256 matching the verified build. Packaging now accepts `--plugins` so an audited existing Qt plugin set can be retained when the host lacks optional image plugins. The previous audited SVG plugin/runtime were included and dependency-checked rather than dropping the user's existing SVG icons. Packaging-script syntax and `git diff --check` passed.
- Additional changed files for this follow-up: `desktop/src/DesktopController.cpp`, `desktop/qml/Main.qml`, `desktop/src/services/MusicService.cpp`, `desktop/scripts/package-linux.py`, `app/src/main/kotlin/com/nikhil/yt/handover/HandoverProtocol.kt`, `HandoverSession.kt`, and `app/src/test/kotlin/com/nikhil/yt/handover/HandoverVolumeTest.kt`, alongside the Connect services/controller and handover tests listed above. Existing unrelated edits were preserved.

Manual next check: play a song on mobile or TV, wait for Desktop's device status to refresh, then take playback onto the computer and back. Verify track, queue and position, one audible renderer, disabled computer-to-phone volume, and working phone-to-computer volume. Full real-device audio/interaction validation is still needed; automatic coordinator failover remains outside this stage.

### Transfer to a discovered device outside the current session

Selecting a discovered TV after moving playback to a laptop previously disconnected the phone from the laptop's session and seeded a separate TV session. The laptop continued rendering. Android and Desktop now invite the new output over authenticated TLS. It attaches passively through the selecting peer's listener, follows the coordinator redirect and requests the existing session ID. The controller waits for the coordinator to list the destination and checks the session and epoch before requesting prepare/release/commit. A busy or unavailable destination leaves the source in its original session.

Changed implementation files for this fix are `app/src/main/kotlin/com/nikhil/yt/handover/HandoverController.kt` and `desktop/src/services/{ConnectClient,ConnectHost,ConnectMesh}.{h,cpp}`. The new case in `desktop/tests/ConnectHandoverTests.cpp` starts with a TV outside the session, exercises busy rejection and retry, withholds the laptop engine's pause confirmation, then verifies a single renderer, the original session ID and the transferred position. The complete Desktop Connect suite and 27 Android handover unit tests passed. The Desktop engine in the regression test is a fixture.

Installed and launched the rebuilt Linux executable and both Android test packages (version code 10412) on the USB phone and network TV. Installed Desktop SHA-256 matched the built executable. The physical three-device listening test remains for the user.
