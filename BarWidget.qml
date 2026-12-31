import QtQuick
import QtQuick.Effects
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

BarWidget {
  id: root
  moduleName: "pinepods.companion"

  property var service: null
  property bool fallbackArmed: false

  function bindService() {
    if (root.service) return
    if (!root.bar || !root.bar.shell || typeof root.bar.shell.serviceFor !== "function") return
    var found = root.bar.shell.serviceFor(root.moduleName)
    if (found) root.service = found
  }

  function activeService() {
    if (root.service) return root.service
    if (fallbackLoader.item) return fallbackLoader.item
    return null
  }

  function pushSettings() {
    var svc = root.activeService()
    if (svc && typeof svc.configure === "function") svc.configure(root.settings)
  }

  onBarChanged: { bindService(); pushSettings(); injectPanel() }
  onSettingsChanged: { pushSettings(); injectPanel() }
  onServiceChanged: { pushSettings(); injectPanel() }

  Timer {
    interval: 250
    repeat: true
    running: root.service === null
    onTriggered: root.bindService()
  }

  Timer {
    interval: 1500
    repeat: false
    running: true
    onTriggered: root.fallbackArmed = root.service === null
  }

  readonly property var svc: activeService()
  readonly property string linkState: svc ? String(svc.linkState || "") : "checking"
  readonly property bool inboxSupported: svc ? svc.inboxSupported === true : false
  readonly property int inboxCount: svc ? Number(svc.inboxCount) || 0 : 0
  readonly property bool showTitle: setting("showTitle", true) === true
  readonly property int maxTitleChars: Math.max(8, Math.min(48, Number(setting("maxTitleChars", 28)) || 28))
  readonly property bool playingNow: svc ? (svc.playerPlaying === true && svc.playerPaused !== true) : false
  readonly property string playingTitle: playingNow && svc ? String(svc.playerTitle || "") : ""
  readonly property string barTitle: showTitle && playingNow && playingTitle !== "" ? Model.clip(playingTitle, maxTitleChars) : ""
  readonly property bool showCount: inboxSupported && inboxCount > 0
  readonly property color foreground: bar ? bar.barForeground : Commons.Color.foreground
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false

  function open() { if (panelLoader.item) panelLoader.item.open() }
  function close() { if (panelLoader.item) panelLoader.item.close() }
  function toggle() { if (panelLoader.item) panelLoader.item.toggle() }
  function closeForPopoutSwitch() { if (panelLoader.item) panelLoader.item.closeForPopoutSwitch() }

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("bar" in target) target.bar = root.bar
    if ("settings" in target) target.settings = root.settings
    if ("anchorItem" in target) target.anchorItem = button
    if ("hostWidget" in target) target.hostWidget = root
    if ("service" in target) target.service = root.activeService()
  }

  function tooltip() {
    if (!svc) return "PinePods"
    if (linkState !== "ready") return "PinePods — " + Model.statusLabel(linkState)
    var parts = ["PinePods"]
    if (inboxSupported) parts.push("входящие: " + inboxCount)
    if (playingNow && playingTitle !== "") parts.push(Model.clip(playingTitle, 80))
    return parts.join(" · ")
  }

  implicitWidth: vertical ? barSize : Math.round(row.implicitWidth + Style.spaceReal(14))
  implicitHeight: vertical ? Style.bar.iconSlot : barSize

  Loader {
    id: fallbackLoader
    active: root.fallbackArmed && root.service === null
    source: Qt.resolvedUrl("Service.qml")
    onLoaded: {
      root.pushSettings()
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

  Connections {
    target: root.svc
    ignoreUnknownSignals: true
    function onLinkStateChanged() { root.injectPanel() }
    function onQueueChanged() { root.injectPanel() }
    function onInboxChanged() { root.injectPanel() }
    function onPlayerPlayingChanged() { root.injectPanel() }
    function onPlayerPausedChanged() { root.injectPanel() }
    function onPlayerTitleChanged() { root.injectPanel() }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    labelVisible: false
    hasVisualContent: true
    fixedWidth: root.vertical ? -1 : root.implicitWidth
    fixedHeight: root.vertical ? root.implicitHeight : -1
    tooltipText: root.tooltip()

    onPressed: function(buttonPressed) {
      if (buttonPressed === Qt.MiddleButton) {
        if (root.svc) root.svc.refresh()
      } else if (buttonPressed === Qt.RightButton) {
        if (root.svc) root.svc.openPinepods()
      } else {
        root.toggle()
      }
    }

    Row {
      id: row
      anchors.centerIn: parent
      spacing: Style.space(6)

      Item {
        width: Style.bar.iconCanvas
        height: Style.bar.iconCanvas
        anchors.verticalCenter: parent.verticalCenter

        Image {
          id: coneIcon
          anchors.fill: parent
          source: Qt.resolvedUrl("pine-cone.svg")
          sourceSize.width: Math.round(width * Screen.devicePixelRatio)
          sourceSize.height: Math.round(height * Screen.devicePixelRatio)
          fillMode: Image.PreserveAspectFit
          smooth: true
          visible: false
          layer.enabled: true
        }

        Rectangle {
          anchors.fill: coneIcon
          color: root.linkState === "ready" ? root.foreground : Qt.darker(root.foreground, 1.4)
          layer.enabled: true
          layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: coneIcon
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
          }
        }
      }

      Text {
        visible: root.showCount && !root.vertical
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: String(root.inboxCount)
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        renderType: Text.NativeRendering
      }

      Text {
        visible: !root.vertical && root.barTitle !== ""
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.barTitle
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
        width: Math.min(implicitWidth, Style.space(root.maxTitleChars * 8))
        renderType: Text.NativeRendering
      }
    }
  }
}
