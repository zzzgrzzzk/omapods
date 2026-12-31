import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "pinepods.companion"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  property var service: null

  readonly property var barIdentity: hostWidget || root
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property int queueLimit: Math.max(3, Math.min(12, Number(setting("queueLimit", service && service.queueLimit ? service.queueLimit : 6)) || 6))
  readonly property var queueRows: service ? Model.queueRows(service.queue, queueLimit) : []
  readonly property var inboxRows: service && service.inboxPageReady ? service.inboxPage : (service ? Model.inboxRows(service.inbox, queueLimit) : [])
  readonly property int inboxOffset: service ? service.inboxOffset : 0
  readonly property int inboxTotal: service ? Math.max(service.inboxTotal, service.inboxCount) : 0
  readonly property bool canInboxPrev: inboxOffset > 0
  readonly property bool canInboxNext: inboxOffset + inboxRows.length < inboxTotal
  readonly property string inboxPageLabel: {
    if (inboxRows.length === 0) return "0 из " + inboxTotal
    return (inboxOffset + 1) + "–" + (inboxOffset + inboxRows.length) + " из " + inboxTotal
  }
  readonly property bool showQueue: root.service && root.service.linkState === "ready" && (root.queueRows.length > 0 || root.service.inboxSupported !== true)
  readonly property bool needsSetup: !service || service.linkState === "missing_key" || service.linkState === "bad_key" || service.linkState === "bad_url" || service.hasKey !== true
  readonly property bool editing: urlField.activeFocus || keyField.activeFocus

  property string draftUrl: ""
  property string draftKey: ""
  property string setupNotice: ""

  readonly property string typedUrl: String((urlField && urlField.text) || root.draftUrl || "").trim()
  readonly property string typedKey: String((keyField && keyField.text) || root.draftKey || "").trim()
  readonly property bool showKeyHint: root.typedKey === "" && !(root.service && root.service.hasKey === true)
  readonly property string setupFeedback: {
    if (root.setupNotice) return root.setupNotice
    if (root.service && root.service.lastActionMessage) return String(root.service.lastActionMessage)
    if (root.service && root.service.message && root.service.linkState !== "ready") return String(root.service.message)
    return ""
  }

  implicitWidth: 0
  implicitHeight: 0

  function saveDraft() {
    root.setupNotice = ""
    if (!root.service) {
      root.setupNotice = "Служба плагина ещё не запущена. Подождите секунду и нажмите ещё раз."
      return
    }
    var url = root.typedUrl
    var key = root.typedKey
    if (!url) {
      root.setupNotice = "Укажите адрес сервера PinePods, например https://pods.example.com."
      return
    }
    if (!key && root.service.hasKey !== true) {
      root.setupNotice = "Адрес есть, но API-ключа нет. Пароль аккаунта — это не ключ. Откройте подсказку ниже и создайте ключ на сервере."
      return
    }
    root.service.saveCredentials(url, key)
  }

  function openApiKeysHint() {
    root.setupNotice = ""
    var url = root.typedUrl
    if (!url) {
      root.setupNotice = "Сначала укажите адрес сервера, затем откройте страницу API-ключей."
      return
    }
    if (!root.service || typeof root.service.openApiKeysPage !== "function") {
      root.setupNotice = "Служба плагина ещё не запущена. Подождите секунду и нажмите подсказку ещё раз."
      return
    }
    root.service.openApiKeysPage(url)
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function") {
      if (root.bar.switchPanelFrom(root.barIdentity, direction)) return
    }
    root.close()
  }

  onOpenedChanged: {
    if (!opened) return
    draftKey = ""
    setupNotice = ""
    if (service && service.serverUrl) draftUrl = String(service.serverUrl)
    if (service && typeof service.refresh === "function") service.refresh()
    if (service && typeof service.loadInboxPage === "function") service.loadInboxPage(0)
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(420))
    contentHeight: panel.fittedContentHeight(column.implicitHeight, Style.space(820))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: root.editing

      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        if (!root.service) return
        if (t === "r" || t === "R") root.service.refresh()
        if (t === " " || t === "k" || t === "K") root.service.togglePlayback()
      }

      Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height

        Column {
          id: column
          width: flick.width
          spacing: Style.space(6)

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: "PinePods"
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.subtitle
            font.bold: true
            renderType: Text.NativeRendering
          }

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: root.service ? Model.statusLabel(root.service.linkState) : "Служба плагина ещё не запущена"
            color: root.service && root.service.linkState === "ready" ? root.dim : root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
            renderType: Text.NativeRendering
          }

          Text {
            width: parent.width
            visible: text !== ""
            textFormat: Text.PlainText
            text: root.service && root.service.linkState === "ready" ? "" : root.setupFeedback
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
            renderType: Text.NativeRendering
          }

          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: root.needsSetup || root.service.linkState === "unreachable"

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: "Адрес сервера"
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              renderType: Text.NativeRendering
            }

            Rectangle {
              width: parent.width
              height: Style.space(32)
              radius: Style.space(6)
              color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.08)
              border.width: 1
              border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.25)

              TextInput {
                id: urlField
                anchors.fill: parent
                anchors.margins: Style.space(8)
                text: root.draftUrl
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                clip: true
                selectByMouse: true
                onTextChanged: root.draftUrl = text
                Keys.onReturnPressed: keyField.forceActiveFocus()
              }
            }

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: "API-ключ создаётся в PinePods: Settings → Account & security → API Keys. Пароль аккаунта — это не ключ."
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
              renderType: Text.NativeRendering
            }

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: root.service && root.service.hasKey ? "API-ключ уже сохранён. Введите новый, только если хотите заменить." : "API-ключ"
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
              renderType: Text.NativeRendering
            }

            Rectangle {
              width: parent.width
              height: Style.space(32)
              radius: Style.space(6)
              color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.08)
              border.width: 1
              border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.25)

              TextInput {
                id: keyField
                anchors.fill: parent
                anchors.margins: Style.space(8)
                text: root.draftKey
                echoMode: TextInput.Password
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                clip: true
                selectByMouse: true
                onTextChanged: root.draftKey = text
                Keys.onReturnPressed: root.saveDraft()
              }
            }

            Text {
              width: parent.width
              visible: root.showKeyHint
              textFormat: Text.PlainText
              text: "Ключ создаётся на сервере, это не пароль аккаунта. Кнопка ниже открывает страницу API-ключей."
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
              renderType: Text.NativeRendering
            }

            Button {
              visible: root.showKeyHint
              width: parent.width
              text: "Открыть страницу API-ключей"
              foreground: root.foreground
              fontFamily: root.fontFamily
              bordered: true
              onClicked: root.openApiKeysHint()
            }

            Button {
              id: saveButton
              text: "Сохранить и проверить"
              foreground: root.foreground
              fontFamily: root.fontFamily
              bordered: true
              onClicked: root.saveDraft()
            }

            Text {
              width: parent.width
              visible: text !== ""
              textFormat: Text.PlainText
              text: root.service && root.service.linkState === "ready" ? "" : root.setupFeedback
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
              renderType: Text.NativeRendering
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(8)
            visible: root.service && root.service.playerPlaying === true

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: root.service && root.service.playerPlaying ? "Сейчас играет" : "Пауза"
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              renderType: Text.NativeRendering
            }

            RowLayout {
              width: parent.width
              spacing: Style.space(10)

              ColumnLayout {
                Layout.fillWidth: true
                spacing: Style.space(2)

                Text {
                  Layout.fillWidth: true
                  textFormat: Text.PlainText
                  text: root.service ? (root.service.playerTitle || "Без названия") : ""
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  wrapMode: Text.WordWrap
                  maximumLineCount: 2
                  elide: Text.ElideRight
                  renderType: Text.NativeRendering
                }

                Text {
                  Layout.fillWidth: true
                  visible: text !== ""
                  textFormat: Text.PlainText
                  text: root.service ? String(root.service.playerPodcast || "") : ""
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  elide: Text.ElideRight
                  renderType: Text.NativeRendering
                }
              }

              Button {
                iconText: root.service && root.service.playerPlaying ? "󰏤" : "󰐊"
                tooltipText: root.service && root.service.playerPlaying ? "Пауза" : "Продолжить"
                foreground: root.foreground
                fontFamily: root.fontFamily
                bordered: true
                onClicked: if (root.service) root.service.togglePlayback()
              }
            }

            RowLayout {
              width: parent.width
              spacing: Style.space(8)

              Text {
                textFormat: Text.PlainText
                text: root.service ? Model.formatClock(root.service.playerPosition) : "0:00"
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                renderType: Text.NativeRendering
              }

              Item {
                id: progressTrack
                Layout.fillWidth: true
                Layout.preferredHeight: Style.space(18)

                Rectangle {
                  anchors.verticalCenter: parent.verticalCenter
                  width: parent.width
                  height: Style.space(6)
                  radius: Style.space(3)
                  color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.12)

                  Rectangle {
                    height: parent.height
                    radius: parent.radius
                    width: {
                      if (!root.service || root.service.playerDuration <= 0) return 0
                      return Math.max(0, Math.min(parent.width, parent.width * (root.service.playerPosition / root.service.playerDuration)))
                    }
                    color: root.foreground
                  }
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: function(mouse) {
                    if (!root.service || root.service.playerDuration <= 0 || progressTrack.width <= 0) return
                    var ratio = Math.max(0, Math.min(1, mouse.x / progressTrack.width))
                    root.service.seekLocal(ratio * root.service.playerDuration)
                  }
                }
              }

              Text {
                textFormat: Text.PlainText
                text: root.service ? Model.formatClock(root.service.playerDuration) : "0:00"
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                renderType: Text.NativeRendering
              }
            }
          }

          Rectangle {
            id: inboxBlock
            width: parent.width
            visible: root.service && root.service.linkState === "ready" && root.service.inboxSupported === true
            radius: Style.cornerRadius
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.05)
            border.width: 1
            border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.22)
            implicitHeight: inboxColumn.implicitHeight + Style.space(12)

            Column {
              id: inboxColumn
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.leftMargin: Style.space(10)
              anchors.rightMargin: Style.space(10)
              anchors.topMargin: Style.space(6)
              anchors.bottomMargin: Style.space(6)
              spacing: 0

              Text {
                width: parent.width
                topPadding: Style.space(2)
                bottomPadding: Style.space(6)
                textFormat: Text.PlainText
                text: "Входящие: " + (root.service ? root.service.inboxCount : 0)
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                renderType: Text.NativeRendering
              }

              Text {
                width: parent.width
                visible: root.service && root.service.inboxCount === 0
                topPadding: Style.space(8)
                textFormat: Text.PlainText
                text: "Входящие пусты"
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                renderType: Text.NativeRendering
              }

              Repeater {
                model: root.inboxRows

                Column {
                  id: inboxItem
                  required property var modelData
                  required property int index
                  width: inboxColumn.width

                  Rectangle {
                    width: parent.width
                    height: 1
                    color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.16)
                  }

                  RowLayout {
                    width: parent.width
                    spacing: Style.space(8)

                    ColumnLayout {
                      Layout.fillWidth: true
                      Layout.topMargin: Style.space(4)
                      Layout.bottomMargin: Style.space(4)
                      spacing: Style.space(2)

                      Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: inboxItem.modelData.title || "Без названия"
                        color: root.foreground
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.bodySmall
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        renderType: Text.NativeRendering
                      }

                      Text {
                        Layout.fillWidth: true
                        visible: text !== ""
                        textFormat: Text.PlainText
                        text: inboxItem.modelData.podcast || ""
                        color: root.dim
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption
                        elide: Text.ElideRight
                        renderType: Text.NativeRendering
                      }
                    }

                    Button {
                      iconText: root.service && root.service.playerEpisodeId === inboxItem.modelData.episodeId && root.service.playerPlaying ? "󰏤" : "󰐊"
                      tooltipText: root.service && root.service.playerEpisodeId === inboxItem.modelData.episodeId && root.service.playerPlaying ? "Пауза" : "Играть"
                      foreground: root.foreground
                      fontFamily: root.fontFamily
                      bordered: true
                      onClicked: if (root.service) root.service.toggleInboxEpisode(inboxItem.modelData.episodeId, inboxItem.modelData.isYoutube === true)
                    }

                    Button {
                      iconText: "󰒭"
                      tooltipText: "Играть следующим"
                      foreground: root.foreground
                      fontFamily: root.fontFamily
                      bordered: true
                      onClicked: if (root.service) root.service.queueNext(inboxItem.modelData.episodeId, inboxItem.modelData.isYoutube === true)
                    }
                  }
                }
              }

              RowLayout {
                width: parent.width
                spacing: Style.space(8)

                Button {
                  iconText: "󰅁"
                  tooltipText: "Предыдущие"
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                  bordered: true
                  enabled: root.canInboxPrev
                  opacity: root.canInboxPrev ? 1 : 0.4
                  onClicked: if (root.service) root.service.loadInboxPage(root.inboxOffset - root.queueLimit)
                }

                Text {
                  Layout.fillWidth: true
                  horizontalAlignment: Text.AlignHCenter
                  textFormat: Text.PlainText
                  text: root.inboxPageLabel
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  renderType: Text.NativeRendering
                }

                Button {
                  iconText: "󰅂"
                  tooltipText: "Следующие"
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                  bordered: true
                  enabled: root.canInboxNext
                  opacity: root.canInboxNext ? 1 : 0.4
                  onClicked: if (root.service) root.service.loadInboxPage(root.inboxOffset + root.queueLimit)
                }
              }
            }
          }

          Rectangle {
            id: queueBlock
            width: parent.width
            visible: root.showQueue
            radius: Style.cornerRadius
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.05)
            border.width: 1
            border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.22)
            implicitHeight: queueColumn.implicitHeight + Style.space(12)

            Column {
              id: queueColumn
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.leftMargin: Style.space(10)
              anchors.rightMargin: Style.space(10)
              anchors.topMargin: Style.space(6)
              anchors.bottomMargin: Style.space(6)
              spacing: 0

              Text {
                width: parent.width
                topPadding: Style.space(2)
                bottomPadding: Style.space(6)
                textFormat: Text.PlainText
                text: root.queueRows.length === 0 ? "Очередь пуста" : "Очередь"
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
                renderType: Text.NativeRendering
              }

              Repeater {
                model: root.queueRows

                Column {
                  id: queueItem
                  required property var modelData
                  required property int index
                  width: queueColumn.width

                  Rectangle {
                    width: parent.width
                    height: 1
                    color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.16)
                  }

                  RowLayout {
                    width: parent.width
                    spacing: Style.space(8)

                    ColumnLayout {
                      Layout.fillWidth: true
                      Layout.topMargin: Style.space(4)
                      Layout.bottomMargin: Style.space(4)
                      spacing: Style.space(2)

                      Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: queueItem.modelData.title || "Без названия"
                        color: root.foreground
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.bodySmall
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        renderType: Text.NativeRendering
                      }

                      Text {
                        Layout.fillWidth: true
                        visible: text !== ""
                        textFormat: Text.PlainText
                        text: queueItem.modelData.podcast || ""
                        color: root.dim
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption
                        elide: Text.ElideRight
                        renderType: Text.NativeRendering
                      }
                    }

                    Button {
                      iconText: "󰒭"
                      tooltipText: "Играть следующим"
                      foreground: root.foreground
                      fontFamily: root.fontFamily
                      bordered: true
                      onClicked: if (root.service) root.service.playNext(queueItem.modelData.episodeId, queueItem.modelData.isYoutube === true)
                    }

                    Button {
                      iconText: "󰐓"
                      tooltipText: "Убрать"
                      foreground: root.foreground
                      fontFamily: root.fontFamily
                      bordered: true
                      onClicked: if (root.service) root.service.removeFromQueue(queueItem.modelData.episodeId, queueItem.modelData.isYoutube === true)
                    }
                  }
                }
              }

              Text {
                width: parent.width
                visible: root.service && root.service.queueTotal > root.queueRows.length
                topPadding: Style.space(4)
                textFormat: Text.PlainText
                text: "Ещё в очереди: " + (root.service ? root.service.queueTotal - root.queueRows.length : 0)
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                renderType: Text.NativeRendering
              }
            }
          }

          Row {
            spacing: Style.space(6)

            Button {
              iconText: "󰑐"
              tooltipText: "Обновить"
              foreground: root.foreground
              fontFamily: root.fontFamily
              bordered: true
              onClicked: {
                if (!root.service) return
                root.service.refresh()
                root.service.loadInboxPage(root.inboxOffset)
              }
            }

            Button {
              iconText: "󰖟"
              tooltipText: "Сайт"
              foreground: root.foreground
              fontFamily: root.fontFamily
              bordered: true
              onClicked: if (root.service) root.service.openPinepods()
            }
          }

          RowLayout {
            width: parent.width
            spacing: Style.space(8)

            Text {
              Layout.fillWidth: true
              textFormat: Text.PlainText
              text: "Уведомлять о новых входящих"
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              wrapMode: Text.WordWrap
              renderType: Text.NativeRendering
            }

            Button {
              text: root.service && root.service.notifyInbox ? "Вкл" : "Выкл"
              foreground: root.foreground
              fontFamily: root.fontFamily
              bordered: true
              selected: root.service && root.service.notifyInbox === true
              onClicked: if (root.service) root.service.setNotifyInbox(!(root.service.notifyInbox === true))
            }
          }

          Text {
            width: parent.width
            visible: text !== ""
            textFormat: Text.PlainText
            text: root.service && root.service.linkState === "ready" ? String(root.service.lastActionMessage || "") : ""
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
            renderType: Text.NativeRendering
          }
        }
      }
    }
  }
}
