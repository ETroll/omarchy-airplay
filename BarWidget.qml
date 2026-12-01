import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "i18n/I18n.js" as I18n

BarWidget {
  id: root
  moduleName: "io.github.etroll.omarchy-airplay"

  readonly property string ctlPath: String(Qt.resolvedUrl("bin/omarchy-airplay-run")).replace(/^file:\/\//, "")
  readonly property string runnerPath: ctlPath
  readonly property string localeName: Qt.locale().name

  property var receivers: []
  property string selectedName: ""
  property string selectedAddress: ""
  property string selectedDeviceId: ""
  property bool receiverAvailable: false
  property bool pairingRequired: false
  property bool pairingPromptActive: false
  property string discoveryError: ""
  property string streamError: ""
  property string networkDescription: ""
  property string firewallError: ""
  property bool firewallManaged: false
  property bool virtualDisplayActive: false
  property string virtualDisplayInfo: ""
  property string virtualDisplayError: ""
  property string forgettingAddress: ""
  property bool deliberateStop: false
  property bool pairingAttemptInFlight: false
  property string streamingAddress: ""
  property bool extendSessionActive: false
  property bool pendingExtendStart: false
  property bool virtualDisablePending: false
  property bool cancelLaunch: false

  readonly property bool mirroring: mirrorProcess.running
  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false

  readonly property var mirroredProperties: [
    "bar", "settings", "receivers", "selectedName", "selectedAddress",
    "selectedDeviceId", "receiverAvailable", "pairingRequired", "pairingPromptActive", "discoveryError", "streamError", "mirroring",
    "streamingAddress", "extendSessionActive", "pendingExtendStart",
    "networkDescription", "firewallError", "firewallManaged",
    "virtualDisplayActive", "virtualDisplayInfo", "virtualDisplayError"
  ]

  function boolSetting(key, fallback) {
    var value = root.setting(key, fallback)
    if (typeof value === "boolean") return value
    return String(value).toLowerCase() === "true"
  }

  function t(key, values) { return I18n.t(root.localeName, key, values) }

  function notify(title, message) {
    Quickshell.execDetached(["omarchy-notification-send", "-g", "󰐨", title, message])
  }

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("anchorItem" in target) target.anchorItem = button
    if ("hostWidget" in target) target.hostWidget = root
    for (var i = 0; i < root.mirroredProperties.length; i++) {
      var name = root.mirroredProperties[i]
      if (name in target) target[name] = root[name]
    }
  }

  function open() {
    if (panelLoader.item) panelLoader.item.open()
    root.discover()
    root.refreshNetwork()
    root.refreshVirtualDisplay()
  }

  function close() {
    if (panelLoader.item) panelLoader.item.close()
  }

  function togglePanel() {
    if (root.opened) root.close()
    else root.open()
  }

  function discover() {
    if (discoverProcess.running) return
    root.discoveryError = ""
    discoverProcess.command = [root.ctlPath, "discover"]
    discoverProcess.running = true
    root.injectPanel()
  }

  function parseReceivers(text) {
    var found = []
    var lines = String(text).trim().split("\n")
    for (var i = 0; i < lines.length; i++) {
      if (lines[i] === "") continue
      var fields = lines[i].split("\t")
      if (fields.length >= 2) found.push({
        name: fields[0],
        address: fields[1],
        deviceId: fields[2] || "",
        paired: fields[3] === "1"
      })
    }
    return found
  }

  function selectReceiver(name, address, deviceId) {
    root.selectedName = name
    root.selectedAddress = address
    root.selectedDeviceId = deviceId || ""
    root.receiverAvailable = true
    root.pairingPromptActive = false
    for (var i = 0; i < root.receivers.length; i++) {
      if (root.receivers[i].address === address) root.pairingRequired = !root.receivers[i].paired
    }
    saveProcess.command = [root.ctlPath, "save", name, address, root.selectedDeviceId]
    saveProcess.running = true
    root.checkPairing()
    root.refreshFirewallState()
    root.injectPanel()
  }

  function refreshNetwork() {
    networkProcess.command = [root.ctlPath, "network"]
    networkProcess.running = true
  }

  function refreshVirtualDisplay() {
    if (virtualStatusProcess.running) return
    virtualStatusProcess.command = [root.ctlPath, "virtual-status"]
    virtualStatusProcess.running = true
  }

  function enableVirtualDisplay() {
    if (virtualToggleProcess.running) return "busy"
    var mode = String(root.setting("virtualDisplayMode", "3840x2160@60"))
    var scale = String(root.setting("virtualDisplayScale", "2"))
    root.virtualDisplayError = ""
    root.virtualDisablePending = false
    virtualToggleProcess.forExtend = false
    virtualToggleProcess.targetState = true
    virtualToggleProcess.command = [root.ctlPath, "virtual-on", mode, scale]
    virtualToggleProcess.running = true
    root.injectPanel()
    return "enabling"
  }

  function disableVirtualDisplay() {
    if (virtualToggleProcess.running) {
      root.virtualDisablePending = true
      return "queued"
    }
    root.virtualDisablePending = false
    root.virtualDisplayError = ""
    virtualToggleProcess.forExtend = false
    virtualToggleProcess.targetState = false
    virtualToggleProcess.command = [root.ctlPath, "virtual-off"]
    virtualToggleProcess.running = true
    root.injectPanel()
    return "disabling"
  }

  function toggleVirtualDisplay() {
    return root.virtualDisplayActive ? root.disableVirtualDisplay() : root.enableVirtualDisplay()
  }

  function startMirror() {
    if (root.mirroring) return "already-running"
    if (root.pendingExtendStart || root.extendSessionActive) return "busy"
    return root.start()
  }

  function startExtend() {
    if (root.mirroring) return "already-running"
    if (root.pendingExtendStart) return "busy"
    if (root.selectedAddress === "") {
      root.open()
      return "no-receiver"
    }
    if (clearRestoreProcess.running) return "preparing-capture"
    if (root.cancelLaunch) return "cancelling"
    if (virtualToggleProcess.running) {
      if (!virtualToggleProcess.targetState) return "busy"
      root.virtualDisablePending = false
      virtualToggleProcess.forExtend = true
      root.pendingExtendStart = true
      root.extendSessionActive = true
      root.injectPanel()
      return "enabling"
    }
    var mode = String(root.setting("virtualDisplayMode", "3840x2160@60"))
    var scale = String(root.setting("virtualDisplayScale", "2"))
    root.streamError = ""
    root.virtualDisplayError = ""
    root.virtualDisablePending = false
    root.cancelLaunch = false
    root.pendingExtendStart = true
    root.extendSessionActive = true
    virtualToggleProcess.forExtend = true
    virtualToggleProcess.targetState = true
    virtualToggleProcess.command = [root.ctlPath, "virtual-on", mode, scale]
    virtualToggleProcess.running = true
    root.injectPanel()
    return "enabling"
  }

  function refreshFirewallState() {
    root.firewallManaged = false
    root.firewallError = ""
    if (root.selectedDeviceId === "") { root.injectPanel(); return }
    firewallLoadProcess.command = [root.ctlPath, "firewall-load", root.selectedDeviceId]
    firewallLoadProcess.running = true
  }

  function allowSelectedReceiver() {
    if (root.selectedDeviceId === "" || root.selectedAddress === "") return "no-receiver"
    root.firewallError = ""
    firewallAllowProcess.command = [root.runnerPath, "--timeout", "120", "--", "pkexec", "/usr/bin/ufw", "allow", "from", root.selectedAddress,
      "to", "any", "port", String(root.setting("portRange", "60000-60010")).replace("-", ":"), "proto", "udp"]
    firewallAllowProcess.running = true
    root.injectPanel()
    return "authorizing-firewall"
  }

  function clearSelection() {
    if (root.mirroring) root.stop()
    root.selectedName = ""
    root.selectedAddress = ""
    root.selectedDeviceId = ""
    root.receiverAvailable = false
    root.pairingRequired = false
    root.pairingPromptActive = false
    clearProcess.command = [root.ctlPath, "clear"]
    clearProcess.running = true
    root.injectPanel()
  }

  function checkPairing() {
    if (root.selectedDeviceId === "") {
      root.pairingRequired = true
      root.injectPanel()
      return
    }
    pairingCheckProcess.command = [root.ctlPath, "paired", root.selectedDeviceId]
    pairingCheckProcess.running = true
  }

  function forgetReceiver(receiver) {
    if (!receiver || receiver.deviceId === "") {
      root.streamError = root.t("pairingCannotForget")
      root.injectPanel()
      return
    }
    if (root.mirroring && receiver.address === (root.streamingAddress !== "" ? root.streamingAddress : root.selectedAddress)) root.stop()
    else if (!root.mirroring && receiver.address === root.selectedAddress && (root.pendingExtendStart || root.extendSessionActive)) root.stop()
    root.forgettingAddress = receiver.address
    pendingForgetReceiver = receiver
    firewallLookupForForgetProcess.command = [root.ctlPath, "firewall-load", receiver.deviceId]
    firewallLookupForForgetProcess.running = true
    if (receiver.address === root.selectedAddress) {
      root.pairingRequired = true
      root.pairingPromptActive = false
      root.injectPanel()
    }
  }

  function setReceiverPairing(address, paired) {
    var updated = []
    for (var i = 0; i < root.receivers.length; i++) {
      var receiver = root.receivers[i]
      updated.push({
        name: receiver.name,
        address: receiver.address,
        deviceId: receiver.deviceId,
        paired: receiver.address === address ? paired : receiver.paired
      })
    }
    root.receivers = updated
    if (root.selectedAddress === address) root.pairingRequired = !paired
    root.injectPanel()
  }

  function streamCommand() {
    var executable = String(root.setting("doubletakePath", "doubletake"))
    var portRange = String(root.setting("portRange", "60000-60010"))
    var codec = String(root.setting("videoCodec", "h264"))
    var encoder = String(root.setting("hardwareEncoder", "auto"))
    var fps = Number(root.setting("fps", 30))
    var latency = Number(root.setting("targetLatencyMs", 180))
    if (!(executable === "doubletake" || /^\/[A-Za-z0-9._/-]*\/doubletake$/.test(executable))) return null
    if (!/^\d{1,5}-\d{1,5}$/.test(portRange) || ["h264", "hevc", "auto"].indexOf(codec) < 0 ||
        ["auto", "vaapi", "nvenc", "openh264", "none"].indexOf(encoder) < 0 || fps < 15 || fps > 60 || latency < 0 || latency > 1000) return null
    var command = ["env"]
    var vaapiDriver = String(root.setting("vaapiDriver", ""))
    if (vaapiDriver !== "") command.push("LIBVA_DRIVER_NAME=" + vaapiDriver)
    command.push(executable)
    command.push("-target", root.selectedAddress)
    command.push("-port-range", portRange, "-video-codec", codec, "-hwaccel", encoder, "-fps", String(fps), "-target-latency-ms", String(latency))
    if (!root.boolSetting("audio", false)) command.push("-no-audio")
    return [root.runnerPath, "--timeout", "0", "--"].concat(command)
  }

  function launchStream() {
    root.streamError = ""
    root.deliberateStop = false
    root.cancelLaunch = false
    var command = root.streamCommand()
    if (command === null) {
      root.streamError = root.t("invalidSettings")
      if (root.extendSessionActive || root.pendingExtendStart) {
        root.extendSessionActive = false
        root.pendingExtendStart = false
        root.disableVirtualDisplay()
      }
      root.injectPanel()
      return "invalid-settings"
    }
    root.streamingAddress = root.selectedAddress
    mirrorProcess.command = command
    mirrorProcess.running = true
    root.notify(root.t("mirroringTitle"), root.t("connecting", { name: root.selectedName }))
    root.injectPanel()
    return "starting"
  }

  function start() {
    if (root.mirroring) return "already-running"
    if (clearRestoreProcess.running) return "preparing-capture"
    if (root.cancelLaunch) return "cancelling"
    if (root.selectedAddress === "") {
      root.open()
      return "no-receiver"
    }
    root.streamError = ""
    root.pairingPromptActive = false
    if (root.boolSetting("alwaysPromptForCapture", true) && root.selectedDeviceId !== "") {
      clearRestoreProcess.command = [root.ctlPath, "clear-restore", root.selectedDeviceId]
      clearRestoreProcess.running = true
      root.injectPanel()
      return "preparing-capture"
    }
    return root.launchStream()
  }

  function stop(silent) {
    if (root.pendingExtendStart) {
      root.pendingExtendStart = false
      root.extendSessionActive = false
      if (clearRestoreProcess.running) {
        root.cancelLaunch = true
        clearRestoreProcess.running = false
      }
      if (!root.mirroring) {
        root.disableVirtualDisplay()
        if (!silent) root.notify(root.t("mirroringTitle"), root.t("stopped", { name: root.selectedName }))
        root.injectPanel()
        return "stopping"
      }
    }
    if (!root.mirroring) {
      if (root.extendSessionActive || clearRestoreProcess.running) {
        var wasExtend = root.extendSessionActive
        root.extendSessionActive = false
        if (clearRestoreProcess.running) {
          root.cancelLaunch = true
          clearRestoreProcess.running = false
        }
        if (wasExtend) root.disableVirtualDisplay()
        if (!silent) root.notify(root.t("mirroringTitle"), root.t("stopped", { name: root.selectedName }))
        root.injectPanel()
        return "stopping"
      }
      return "stopped"
    }
    root.deliberateStop = true
    mirrorProcess.running = false
    if (!silent) root.notify(root.t("mirroringTitle"), root.t("stopped", { name: root.selectedName }))
    root.injectPanel()
    return "stopping"
  }

  function pair(code) {
    var clean = String(code).replace(/\s/g, "")
    if (!/^\d{4}$/.test(clean)) return "invalid-code"
    if (root.mirroring) {
      root.pairingAttemptInFlight = true
      root.pairingPromptActive = false
      pairingCompleteTimer.restart()
      mirrorProcess.write(clean + "\n")
      root.injectPanel()
      return "pairing"
    }
    root.pairingPromptActive = true
    var result = root.start()
    if (result === "preparing-capture" || result === "starting") root.pairingPromptActive = true
    else root.pairingPromptActive = false
    root.injectPanel()
    return result
  }

  function handleStreamLine(line) {
    var text = String(line || "")
    var lower = text.toLowerCase()
    if (lower.indexOf("enter the pin") >= 0 && !root.pairingPromptActive) {
      root.pairingPromptActive = true
      root.pairingRequired = true
      root.injectPanel()
    }
    if (lower.indexOf("pairing complete") >= 0 || lower.indexOf("pairing successful") >= 0 ||
        lower.indexOf("paired successfully") >= 0) {
      root.pairingAttemptInFlight = false
      pairingCompleteTimer.stop()
      root.pairingPromptActive = false
      var pairedAddress = root.streamingAddress !== "" ? root.streamingAddress : root.selectedAddress
      if (pairedAddress !== "") root.setReceiverPairing(pairedAddress, true)
      root.discover()
    } else if (lower.indexOf("pairing failed") >= 0 || lower.indexOf("invalid pin") >= 0) {
      root.pairingAttemptInFlight = false
      pairingCompleteTimer.stop()
      root.pairingPromptActive = true
      root.injectPanel()
    }
  }

  function toggleStream() {
    if (root.mirroring) return root.stop()
    return root.start()
  }

  Component.onCompleted: {
    loadProcess.command = [root.ctlPath, "load"]
    loadProcess.running = true
    root.discover()
    root.refreshNetwork()
    root.refreshVirtualDisplay()
  }

  Component.onDestruction: {
    loadProcess.running = false; networkProcess.running = false; firewallLoadProcess.running = false
    virtualStatusProcess.running = false; virtualToggleProcess.running = false
    firewallAllowProcess.running = false; firewallLookupForForgetProcess.running = false; firewallRemoveProcess.running = false
    saveProcess.running = false; clearProcess.running = false; clearRestoreProcess.running = false
    pairingCheckProcess.running = false; forgetProcess.running = false; discoverProcess.running = false; mirrorProcess.running = false
  }

  onBarChanged: root.injectPanel()
  onSettingsChanged: root.injectPanel()

  Process {
    id: loadProcess
    property string outText: ""
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: loadProcess.outText = text }
    onExited: function(code) {
      if (code === 0) {
        var fields = String(loadProcess.outText).trim().split("\t")
        if (fields.length >= 2) {
          root.selectedName = fields[0]
          root.selectedAddress = fields[1]
          root.selectedDeviceId = fields[2] || ""
          root.receiverAvailable = false
          root.checkPairing()
        }
      }
      loadProcess.outText = ""
      root.injectPanel()
    }
  }

  property var pendingForgetReceiver: null

  function finishForget() {
    if (!pendingForgetReceiver) return
    forgetProcess.command = [root.ctlPath, "forget", pendingForgetReceiver.deviceId]
    forgetProcess.running = true
    pendingForgetReceiver = null
  }

  Process {
    id: networkProcess
    property string outText: ""
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: networkProcess.outText = text }
    onExited: function(code) {
      if (code === 0) {
        var fields = String(networkProcess.outText).trim().split("\t")
        root.networkDescription = fields.length >= 4
          ? ((fields[1] || fields[0]) + " · " + (fields[2] || fields[0]) + " · " + fields[3]) : ""
      } else root.networkDescription = ""
      networkProcess.outText = ""
      root.injectPanel()
    }
  }

  Process {
    id: virtualStatusProcess
    property string outText: ""
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: virtualStatusProcess.outText = text }
    onExited: function(code) {
      root.virtualDisplayActive = code === 0
      root.virtualDisplayInfo = code === 0 ? String(virtualStatusProcess.outText).trim() : ""
      virtualStatusProcess.outText = ""
      root.injectPanel()
    }
  }

  Process {
    id: virtualToggleProcess
    property bool targetState: false
    property bool forExtend: false
    property string outText: ""
    property string errText: ""
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: virtualToggleProcess.outText = text }
    stderr: StdioCollector { waitForEnd: true; onStreamFinished: virtualToggleProcess.errText = text }
    onExited: function(code) {
      var wasExtend = virtualToggleProcess.forExtend
      var targetState = virtualToggleProcess.targetState
      virtualToggleProcess.forExtend = false
      if (code === 0) {
        root.virtualDisplayActive = targetState
        root.virtualDisplayInfo = targetState ? String(virtualToggleProcess.outText).trim() : ""
        root.virtualDisplayError = ""
      } else {
        root.virtualDisplayError = String(virtualToggleProcess.errText).trim() || root.t("virtualDisplayFailed")
        root.refreshVirtualDisplay()
      }
      virtualToggleProcess.outText = ""
      virtualToggleProcess.errText = ""
      if (wasExtend) {
        if (code === 0 && targetState && root.pendingExtendStart && root.selectedAddress !== "") {
          root.pendingExtendStart = false
          var result = root.start()
          if (result === "no-receiver" || result === "already-running" || result === "cancelling") {
            root.extendSessionActive = false
            root.disableVirtualDisplay()
          }
        } else {
          root.pendingExtendStart = false
          if (root.extendSessionActive) {
            root.extendSessionActive = false
            root.disableVirtualDisplay()
          }
        }
      }
      if (root.virtualDisablePending) {
        root.virtualDisablePending = false
        Qt.callLater(function() {
          if (!virtualToggleProcess.running) root.disableVirtualDisplay()
        })
      }
      root.injectPanel()
    }
  }

  Process {
    id: firewallLoadProcess
    property string outText: ""
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: firewallLoadProcess.outText = text }
    onExited: function(code) {
      var fields = String(firewallLoadProcess.outText).trim().split("\t")
      root.firewallManaged = code === 0 && fields.length >= 3 && fields[1] === root.selectedAddress
      firewallLoadProcess.outText = ""
      root.injectPanel()
    }
  }

  Process {
    id: firewallAllowProcess
    property string errText: ""
    stderr: StdioCollector { waitForEnd: true; onStreamFinished: firewallAllowProcess.errText = text }
    onExited: function(code) {
      if (code === 0) {
        firewallSaveProcess.command = [root.ctlPath, "firewall-save", root.selectedDeviceId, root.selectedAddress,
          String(root.setting("portRange", "60000-60010"))]
        firewallSaveProcess.running = true
        root.firewallManaged = true
        root.notify(root.t("firewallAllowedTitle"), root.t("firewallAllowed", { address: root.selectedAddress }))
      } else root.firewallError = root.t("firewallAllowFailed")
      firewallAllowProcess.errText = ""
      root.injectPanel()
    }
  }

  Process { id: firewallSaveProcess }

  Process {
    id: firewallLookupForForgetProcess
    property string outText: ""
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: firewallLookupForForgetProcess.outText = text }
    onExited: function(code) {
      var fields = String(firewallLookupForForgetProcess.outText).trim().split("\t")
      firewallLookupForForgetProcess.outText = ""
      if (code !== 0 || fields.length < 3) { root.finishForget(); return }
      firewallRemoveProcess.command = [root.runnerPath, "--timeout", "120", "--", "pkexec", "/usr/bin/ufw", "--force", "delete", "allow", "from", fields[1],
        "to", "any", "port", String(fields[2]).replace("-", ":"), "proto", "udp"]
      firewallRemoveProcess.running = true
    }
  }

  Process {
    id: firewallRemoveProcess
    onExited: function(code) {
      if (code === 0 && pendingForgetReceiver) {
        if (pendingForgetReceiver.address === root.selectedAddress) root.firewallManaged = false
        firewallClearProcess.command = [root.ctlPath, "firewall-clear", pendingForgetReceiver.deviceId]
        firewallClearProcess.running = true
        root.finishForget()
      } else {
        root.firewallError = root.t("firewallRemoveFailed")
        pendingForgetReceiver = null
      }
      root.injectPanel()
    }
  }

  Process { id: firewallClearProcess }

  Timer {
    id: pairingCompleteTimer
    interval: 8000
    repeat: false
    onTriggered: {
      root.pairingAttemptInFlight = false
      root.discover()
    }
  }

  Process {
    id: saveProcess
    stderr: StdioCollector { waitForEnd: true }
  }

  Process { id: clearProcess }

  Process {
    id: clearRestoreProcess
    property string errText: ""
    stderr: StdioCollector { waitForEnd: true; onStreamFinished: clearRestoreProcess.errText = text }
    onExited: function(code) {
      var cancelled = root.cancelLaunch
      root.cancelLaunch = false
      if (cancelled) {
        clearRestoreProcess.errText = ""
        root.injectPanel()
        return
      }
      if (code === 0) root.launchStream()
      else {
        root.streamError = String(clearRestoreProcess.errText).trim() || root.t("capturePreparationFailed")
        if (root.extendSessionActive) {
          root.extendSessionActive = false
          root.pendingExtendStart = false
          root.disableVirtualDisplay()
        }
        root.injectPanel()
      }
      clearRestoreProcess.errText = ""
    }
  }

  Process {
    id: pairingCheckProcess
    onExited: function(code) {
      root.pairingRequired = code !== 0
      root.injectPanel()
    }
  }

  Process {
    id: forgetProcess
    property string errText: ""
    stderr: StdioCollector { waitForEnd: true; onStreamFinished: forgetProcess.errText = text }
    onExited: function(code) {
      if (code !== 0) root.streamError = String(forgetProcess.errText).trim() || root.t("pairingForgetFailed")
      else {
        if (root.forgettingAddress === root.selectedAddress) root.firewallManaged = false
        root.notify(root.t("pairingForgottenTitle"), root.t("pairingForgotten"))
        root.discover()
      }
      root.forgettingAddress = ""
      forgetProcess.errText = ""
      root.injectPanel()
    }
  }

  Process {
    id: discoverProcess
    property string outText: ""
    property string errText: ""
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: discoverProcess.outText = text }
    stderr: StdioCollector { waitForEnd: true; onStreamFinished: discoverProcess.errText = text }
    onExited: function(code) {
      if (code === 0) {
        root.receivers = root.parseReceivers(discoverProcess.outText)
        root.receiverAvailable = root.selectedAddress !== "" && root.receivers.some(function(receiver) {
          return receiver.address === root.selectedAddress
        })
        root.discoveryError = root.receivers.length === 0 ? root.t("noReceivers") : ""
      } else {
        root.receivers = []
        root.receiverAvailable = false
        root.discoveryError = String(discoverProcess.errText).trim() || root.t("discoveryFailed")
      }
      discoverProcess.outText = ""
      discoverProcess.errText = ""
      root.injectPanel()
    }
  }

  Process {
    id: mirrorProcess
    stdinEnabled: true
    stdout: SplitParser {
      onRead: function(line) { root.handleStreamLine(line) }
    }
    stderr: SplitParser {
      onRead: function(line) { root.handleStreamLine(line) }
    }
    onExited: function(code) {
      var wasDeliberate = root.deliberateStop
      root.deliberateStop = false
      var streamedAddress = root.streamingAddress !== "" ? root.streamingAddress : root.selectedAddress
      var ownsExtend = root.extendSessionActive
      root.extendSessionActive = false
      root.pendingExtendStart = false
      root.streamingAddress = ""
      root.pairingPromptActive = false
      root.cancelLaunch = false
      if (ownsExtend) root.disableVirtualDisplay()
      if (!wasDeliberate && code !== 0) {
        if (root.pairingAttemptInFlight) {
          root.pairingAttemptInFlight = false
          pairingCompleteTimer.stop()
          if (streamedAddress !== "") root.setReceiverPairing(streamedAddress, false)
          root.pairingPromptActive = true
        }
        root.streamError = root.t("connectionFailed", { code: code })
        root.notify(root.t("connectionFailedTitle"), root.streamError)
      }
      root.injectPanel()
    }
  }

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  IpcHandler {
    target: "io.github.etroll.omarchy-airplay"
    function open(): void { root.open() }
    function close(): void { root.close() }
    function discover(): void { root.discover() }
    function select(name: string, address: string, deviceId: string): string {
      root.selectReceiver(name, address, deviceId)
      return "selected " + name + " (" + address + ")"
    }
    function unselect(): void { root.clearSelection() }
    function start(): string { return root.start() }
    function startMirror(): string { return root.startMirror() }
    function startExtend(): string { return root.startExtend() }
    function stop(): string { return root.stop() }
    function toggle(): string { return root.toggleStream() }
    function pair(code: string): string { return root.pair(code) }
    function virtualDisplayOn(): string { return root.enableVirtualDisplay() }
    function virtualDisplayOff(): string { return root.disableVirtualDisplay() }
    function virtualDisplayToggle(): string { return root.toggleVirtualDisplay() }
    function status(): string {
      if (root.mirroring) return "mirroring " + root.selectedName + " (" + root.selectedAddress + ")"
      if (root.selectedAddress !== "") return "stopped; selected " + root.selectedName + " (" + root.selectedAddress + ")"
      return "stopped; no receiver selected"
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰐨"
    active: root.mirroring
    dimmed: !root.mirroring
    slotSize: Style.bar.statusSlot
    fontSize: Style.font.icon
    tooltipText: root.mirroring
      ? root.t("tooltipMirroring", { name: root.selectedName })
      : root.t("tooltipChoose")
    onPressed: function(mouseButton) {
      root.togglePanel()
    }
  }
}
