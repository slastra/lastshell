# Harness body: open every modal that is safe to open unattended, one at a
# time, and screenshot it. For a before/after contact sheet of the modals.
#
#   LASTSHELL_TINT=/bin/true LASTSHELL_PATH=$PWD scripts/test-harness.sh test/modals.sh OUT
#
# LASTSHELL_TINT must be a no-op: the scheme picker previews on the real
# desktop otherwise. Dictation is left out (it opens the microphone), and so
# are the polkit, Wi-Fi password and upload dialogs, which need an event.
sleep 3
ipc() { WAYLAND_DISPLAY=$NWL qs -p "${LASTSHELL_PATH:-$REPO}/shell.qml" ipc call overlays "$@"; }
for fn in toggleLauncher toggleSwitcher toggleAudio toggleMixer toggleEffects toggleSchemes \
          toggleLook toggleClipboard toggleNotifications toggleHotkeys toggleRadar toggleEco toggleCapture; do
    ipc $fn; sleep 1.4; [ $fn = toggleLauncher ] && sleep 1.5
    shot ${fn#toggle}
    key -k Escape; sleep 0.6
done
