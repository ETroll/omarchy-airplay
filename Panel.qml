import QtQuick
import QtQuick.Controls
import Quickshell
import qs.Commons
import qs.Ui
import "i18n/I18n.js" as I18n

Panel {
  id: root
  moduleName: "io.github.etroll.omarchy-airplay"

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  property var receivers: []
  property string selectedName: ""
  property string selectedAddress: ""
  property string selectedDeviceId: ""
  property bool receiverAvailable: false
  property bool pairingRequired: false
  property bool pairingPromptActive: false
  property string discoveryError: ""
  property string streamError: ""
  property bool mirroring: false
  property string streamingAddress: ""
  property bool extendSessionActive: false
  property bool pendingExtendStart: false
  property string networkDescription: ""
  property string firewallError: ""
  property bool firewallManaged: false
  property bool virtualDisplayActive: false
  property string virtualDisplayInfo: ""
  property string virtualDisplayError: ""

  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.45)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property string localeName: Qt.locale().name

  function t(key, values) { return I18n.t(root.localeName, key, values) }

  function open() {
    root.controller.show()
    Qt.callLater(function() {
      if (!root.opened) return
      if (root.pairingPromptActive) pairingCode.forceActiveFocus()
      else keyCatcher.forceActiveFocus()
    })
  }

  function close() { root.controller.hide() }
  function toggle() { if (root.opened) root.close(); else root.open() }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(400))
    contentHeight: panel.fittedContentHeight(contentColumn.implicitHeight, Style.space(620))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()

      Flickable {
        id: panelScroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: contentColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: contentColumn
          width: parent.width
          spacing: Style.spacing.panelGap

          PanelHero {
            title: root.t("airplayMirror")
            meta: root.mirroring
              ? root.t("mirroringTo", { name: root.selectedName })
              : (root.selectedAddress === "" ? root.t("chooseReceiver")
                : (root.receiverAvailable ? root.t("readyFor", { name: root.selectedName }) : root.t("searchingLocalNetwork")))
            foreground: root.foreground
            fontFamily: root.fontFamily

            iconComponent: Component {
              Text {
                text: "󰐨"
                textFormat: Text.PlainText
                color: root.mirroring ? Color.accent : root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.display
              }
            }

            trailingControl: Component {
              PanelActionButton {
                iconText: "󰑐"
                tooltipText: root.t("discoverReceivers")
                foreground: root.foreground
                hoverColor: Color.accent
                fontFamily: root.fontFamily
                onClicked: if (root.hostWidget) root.hostWidget.discover()
              }
            }
          }

          Text {
            visible: root.streamError !== ""
            width: parent.width
            text: root.streamError
            textFormat: Text.PlainText
            color: Color.urgent
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
          }

          PanelSectionHeader {
            visible: root.pairingPromptActive && root.pairingRequired && root.selectedAddress !== ""
            text: root.t("pairNewReceiver")
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          Text {
            visible: root.pairingPromptActive && root.pairingRequired && root.selectedAddress !== ""
            width: parent.width
            text: root.t("pinHelp")
            textFormat: Text.PlainText
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
          }

          Row {
            visible: root.pairingPromptActive && root.pairingRequired && root.selectedAddress !== ""
            width: parent.width
            spacing: Style.spacing.sm

            TextField {
              id: pairingCode
              width: Style.space(120)
              placeholderText: root.t("pin")
              maximumLength: 4
              inputMethodHints: Qt.ImhDigitsOnly
              validator: RegularExpressionValidator { regularExpression: /\d{0,4}/ }
              onAccepted: if (pairButton.enabled) pairButton.clicked()
            }

            Button {
              id: pairButton
              text: root.t("pairAndConnect")
              enabled: pairingCode.text.length === 4
              onClicked: {
                if (root.hostWidget) root.hostWidget.pair(pairingCode.text)
                pairingCode.text = ""
              }
            }
          }

          Rectangle {
            visible: root.virtualDisplayActive || root.virtualDisplayError !== ""
            width: parent.width
            implicitHeight: virtualBanner.implicitHeight + Style.spacing.md * 2
            radius: Style.cornerRadius
            color: Style.hoverFillFor(root.virtualDisplayActive ? Color.accent : root.foreground, root.foreground)
            border.width: root.virtualDisplayActive ? 1 : 0
            border.color: root.virtualDisplayActive ? Color.accent : "transparent"

            Column {
              id: virtualBanner
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.spacing.rowPaddingX
              anchors.rightMargin: Style.spacing.rowPaddingX
              spacing: Style.spacing.xs

              Text {
                visible: root.virtualDisplayActive
                width: parent.width
                text: root.t("virtualDisplayActive", { info: root.virtualDisplayInfo || "3840x2160@60 · scale 2" })
                textFormat: Text.PlainText
                color: Color.accent
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                wrapMode: Text.WordWrap
              }

              Text {
                visible: root.virtualDisplayError !== ""
                width: parent.width
                text: root.virtualDisplayError
                textFormat: Text.PlainText
                color: Color.urgent
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                wrapMode: Text.WordWrap
              }

              Button {
                visible: root.virtualDisplayActive
                text: root.t("removeVirtualDisplay")
                onClicked: if (root.hostWidget) root.hostWidget.disableVirtualDisplay()
              }
            }
          }

          PanelSeparator { foreground: root.foreground }

          PanelSectionHeader {
            text: root.t("receivers")
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          Text {
            visible: root.discoveryError !== ""
            width: parent.width
            text: root.discoveryError
            textFormat: Text.PlainText
            color: root.discoveryError === root.t("noReceivers") ? root.dim : Color.urgent
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
          }

          Repeater {
            model: root.receivers

            delegate: Rectangle {
              id: receiverRow
              required property var modelData
              readonly property bool selected: modelData.address === root.selectedAddress
              readonly property bool paired: modelData.paired === true
              readonly property bool hovered: rowClick.containsMouse
              readonly property string streamTarget: root.streamingAddress !== "" ? root.streamingAddress : root.selectedAddress
              readonly property bool streaming: root.mirroring && modelData.address === streamTarget
              readonly property bool settingUpExtend: root.extendSessionActive && !root.mirroring
              readonly property bool pendingHere: selected && (root.pendingExtendStart || settingUpExtend)

              width: contentColumn.width
              implicitHeight: receiverContent.implicitHeight + Style.spacing.lg * 2
              radius: Style.cornerRadius
              color: selected
                ? Style.hoverFillFor(Color.accent, root.foreground)
                : (hovered ? Style.hoverFillFor(root.foreground, root.foreground) : "transparent")
              border.width: selected ? 1 : 0
              border.color: selected ? Color.accent : "transparent"

              Item {
                id: receiverContent
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.spacing.rowPaddingX
                anchors.rightMargin: Style.spacing.rowPaddingX
                implicitHeight: Math.max(receiverLabels.implicitHeight, actionRow.implicitHeight)

                Text {
                  id: receiverGlyph
                  text: receiverRow.paired ? "󰄬" : "󰐨"
                  textFormat: Text.PlainText
                  color: receiverRow.paired ? Color.accent : root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.icon
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.left: parent.left
                }

                Column {
                  id: receiverLabels
                  anchors.left: receiverGlyph.right
                  anchors.leftMargin: Style.spacing.lg
                  anchors.right: actionRow.left
                  anchors.rightMargin: Style.spacing.lg
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.spacing.xxs

                  Text {
                    width: parent.width
                    text: receiverRow.modelData.name
                    textFormat: Text.PlainText
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                    font.bold: true
                    elide: Text.ElideRight
                  }

                  Text {
                    width: parent.width
                    text: receiverRow.modelData.address
                    textFormat: Text.PlainText
                    color: root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    elide: Text.ElideRight
                  }
                }

                MouseArea {
                  id: rowClick
                  anchors.left: parent.left
                  anchors.right: actionRow.left
                  anchors.top: parent.top
                  anchors.bottom: parent.bottom
                  hoverEnabled: true
                  enabled: !(root.pendingExtendStart || (root.extendSessionActive && !root.mirroring))
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (!root.hostWidget) return
                    if (receiverRow.selected) root.hostWidget.clearSelection()
                    else root.hostWidget.selectReceiver(receiverRow.modelData.name, receiverRow.modelData.address, receiverRow.modelData.deviceId)
                  }
                }

                Row {
                  id: actionRow
                  spacing: Style.spacing.xs
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter

                  PanelActionButton {
                    visible: !receiverRow.streaming && !receiverRow.pendingHere
                    enabled: !root.mirroring && !root.pendingExtendStart && !root.extendSessionActive
                    iconText: "󰐨"
                    tooltipText: root.t("mirrorTooltip")
                    foreground: root.foreground
                    hoverColor: Color.accent
                    fontFamily: root.fontFamily
                    onClicked: {
                      if (!root.hostWidget) return
                      root.hostWidget.selectReceiver(receiverRow.modelData.name, receiverRow.modelData.address, receiverRow.modelData.deviceId)
                      root.hostWidget.startMirror()
                    }
                  }

                  PanelActionButton {
                    visible: !receiverRow.streaming && !receiverRow.pendingHere
                    enabled: !root.mirroring && !root.pendingExtendStart && !root.extendSessionActive
                    iconText: "󰍺"
                    tooltipText: root.t("extendTooltip")
                    foreground: root.foreground
                    hoverColor: Color.accent
                    fontFamily: root.fontFamily
                    onClicked: {
                      if (!root.hostWidget) return
                      root.hostWidget.selectReceiver(receiverRow.modelData.name, receiverRow.modelData.address, receiverRow.modelData.deviceId)
                      root.hostWidget.startExtend()
                    }
                  }

                  PanelActionButton {
                    visible: receiverRow.streaming || receiverRow.pendingHere
                    iconText: "󰓛"
                    tooltipText: receiverRow.pendingHere
                      ? root.t("cancelExtendTooltip")
                      : (root.extendSessionActive ? root.t("stopExtendTooltip") : root.t("stopTooltip"))
                    foreground: root.foreground
                    hoverColor: Color.urgent
                    fontFamily: root.fontFamily
                    onClicked: if (root.hostWidget) root.hostWidget.stop()
                  }

                  PanelActionButton {
                    iconText: "󰆴"
                    tooltipText: root.t("forgetTooltip")
                    foreground: root.foreground
                    hoverColor: Color.urgent
                    visible: receiverRow.paired
                    fontFamily: root.fontFamily
                    onClicked: if (root.hostWidget) root.hostWidget.forgetReceiver(receiverRow.modelData)
                  }
                }
              }
            }
          }

          PanelSeparator { visible: root.selectedAddress !== "" && root.receiverAvailable; foreground: root.foreground }

          PanelSectionHeader {
            visible: root.selectedAddress !== "" && root.receiverAvailable
            text: root.t("networkAndFirewall")
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          Text {
            visible: root.selectedAddress !== "" && root.receiverAvailable && root.networkDescription !== ""
            width: parent.width
            text: root.t("activeNetwork", { network: root.networkDescription })
            textFormat: Text.PlainText
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
          }

          Text {
            visible: root.selectedAddress !== "" && root.receiverAvailable
            width: parent.width
            text: root.firewallManaged
              ? root.t("firewallManaged", { address: root.selectedAddress })
              : root.t("firewallHelp", { address: root.selectedAddress })
            textFormat: Text.PlainText
            color: root.firewallManaged ? Color.accent : root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
          }

          Text {
            visible: root.firewallError !== ""
            width: parent.width
            text: root.firewallError
            textFormat: Text.PlainText
            color: Color.urgent
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
          }

          Button {
            visible: root.selectedAddress !== "" && root.receiverAvailable && !root.firewallManaged
            text: root.t("allowFirewall")
            onClicked: if (root.hostWidget) root.hostWidget.allowSelectedReceiver()
          }

          Text {
            width: parent.width
            text: root.t("openReceiverList")
            textFormat: Text.PlainText
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
          }
        }
      }
    }
  }

  Connections {
    target: root
    function onPairingPromptActiveChanged() {
      if (!root.pairingPromptActive) return
      Qt.callLater(function() {
        if (!root.opened) return
        panelScroll.contentY = 0
        pairingCode.forceActiveFocus()
      })
    }
  }
}
