import QtQuick
import Quickshell
import Quickshell.Io
import "Model.js" as Model

// One process owner for the shell. Bar widgets exist once per monitor, so
// polling, the API key file, and inbox notifications live here.
Item {
  id: root

  property string omarchyPath: ""
  property var shell: null
  property var manifest: null
  property var barWidgetRegistry: null
  property var pluginRegistry: null

  property string linkState: "checking"
  property string message: "Проверка сервера…"
  property string serverUrl: ""
  property bool hasKey: false
  property bool notifyInbox: false
  property bool inboxSupported: false
  property int inboxCount: 0
  property var inbox: []
  property int inboxTotal: 0
  property var inboxPage: []
  property int inboxOffset: 0
  property bool inboxPageReady: false
  property var queue: []
  property int queueTotal: 0
  property int userId: -1
  property bool playerAvailable: false
  property bool playerPlaying: false
  property bool playerPaused: false
  property string playerIdentity: ""
  property string playerTitle: ""
  property string playerPodcast: ""
  property int playerEpisodeId: -1
  property real playerPosition: 0
  property real playerDuration: 0
  property bool busy: false
  property string lastActionMessage: ""

  property int refreshIntervalMin: 5
  property bool showTitle: true
  property int maxTitleChars: 28
  property int queueLimit: 6

  property int _seenInbox: -1
  property bool _inboxPrimed: false
  property var _pending: null

  readonly property string helperPath: {
    var raw = String(Qt.resolvedUrl("bin/pinepods-companion"))
    return decodeURIComponent(raw.replace(/^file:\/\//, ""))
  }

  readonly property string firstTitle: inbox.length > 0 ? String(inbox[0].title || "") : (queue.length > 0 ? String(queue[0].title || "") : "")

  function configure(nextSettings) {
    var s = nextSettings || ({})
    if (s.refreshIntervalMin !== undefined && s.refreshIntervalMin !== null)
      refreshIntervalMin = Math.max(1, Math.min(60, Model.asInt(s.refreshIntervalMin, 5)))
    if (s.showTitle !== undefined && s.showTitle !== null)
      showTitle = s.showTitle === true
    if (s.maxTitleChars !== undefined && s.maxTitleChars !== null)
      maxTitleChars = Math.max(8, Math.min(48, Model.asInt(s.maxTitleChars, 28)))
    if (s.queueLimit !== undefined && s.queueLimit !== null)
      queueLimit = Math.max(3, Math.min(12, Model.asInt(s.queueLimit, 6)))
    refreshTimer.interval = refreshIntervalMin * 60 * 1000
  }

  function refresh() {
    run(["status"], null, applyStatus)
  }

  function loadInboxPage(offset) {
    var size = Math.max(3, Math.min(12, queueLimit))
    var total = Math.max(inboxTotal, inboxCount)
    var start = Math.max(0, Model.asInt(offset, 0))
    if (total > 0 && start >= total)
      start = Math.floor((total - 1) / size) * size
    inboxOffset = start
    run(["inbox", "--offset", String(start), "--limit", String(size)], null, function(data) {
      if (!data || data.ok !== true) {
        lastActionMessage = data && data.message ? String(data.message) : "Не удалось прочитать входящие."
        return
      }
      inboxPage = sanitizeQueue(data.inbox)
      inboxTotal = Math.max(inboxPage.length, Model.asInt(data.inboxTotal, inboxTotal))
      inboxOffset = Math.max(0, Model.asInt(data.offset, start))
      inboxPageReady = true
    })
  }

  function saveCredentials(url, key) {
    var payload = JSON.stringify({ serverUrl: String(url || ""), apiKey: String(key || "") })
    lastActionMessage = "Сохраняю и проверяю…"
    run(["save"], payload, function(data) {
      if (!data || data.ok !== true) {
        linkState = data && data.state ? String(data.state) : "error"
        message = data && data.message ? String(data.message) : "Не удалось сохранить. Проверьте адрес сервера и API-ключ."
        lastActionMessage = message
        return
      }
      lastActionMessage = "Сохранено"
      refresh()
    })
  }

  function openApiKeysPage(url) {
    var payload = JSON.stringify({ serverUrl: String(url || "") })
    run(["open-keys"], payload, function(data) {
      lastActionMessage = data && data.message ? String(data.message) : "Не удалось открыть страницу API-ключей."
    })
  }

  function playNext(episodeId, isYoutube) {
    run(["bump", "--episode-id", String(episodeId), "--youtube", isYoutube ? "1" : "0"], null, afterMutation)
  }

  function queueNext(episodeId, isYoutube) {
    lastActionMessage = "Ставлю следующим…"
    run(["queue-next", "--episode-id", String(episodeId), "--youtube", isYoutube ? "1" : "0"], null, function(data) {
      if (!data || data.ok !== true) {
        lastActionMessage = data && data.message ? String(data.message) : "Сервер не принял выпуск в очередь."
        return
      }
      lastActionMessage = "Поставлено следующим"
      refresh()
    })
  }

  function playEpisode(episodeId, isYoutube) {
    lastActionMessage = "Запускаю…"
    run(["play", "--episode-id", String(episodeId), "--youtube", isYoutube ? "1" : "0"], null, function(data) {
      if (data && data.player) applyPlayer(data.player)
      lastActionMessage = data && data.message ? String(data.message) : "Не удалось начать воспроизведение."
      if (data && data.ok === true) refreshPlayer()
    })
  }

  function refreshPlayer() {
    run(["player"], null, function(data) {
      if (data && data.player) applyPlayer(data.player)
    })
  }

  function resumeLocal() {
    run(["resume"], null, function(data) {
      if (data && data.player) applyPlayer(data.player)
      lastActionMessage = data && data.message ? String(data.message) : "Не удалось продолжить."
    })
  }

  function togglePlayback() {
    if (playerPlaying) pauseLocal()
    else if (playerPaused) resumeLocal()
  }

  function seekLocal(seconds) {
    var position = Math.max(0, Number(seconds) || 0)
    run(["seek", "--position", String(position)], null, function(data) {
      if (data && data.player) applyPlayer(data.player)
      if (!data || data.ok !== true)
        lastActionMessage = data && data.message ? String(data.message) : "Не удалось перемотать."
    })
  }

  function toggleInboxEpisode(episodeId, isYoutube) {
    if (playerEpisodeId === episodeId && playerPlaying) pauseLocal()
    else playEpisode(episodeId, isYoutube)
  }

  function removeFromQueue(episodeId, isYoutube) {
    run(["remove", "--episode-id", String(episodeId), "--youtube", isYoutube ? "1" : "0"], null, afterMutation)
  }

  function openPinepods() {
    run(["open"], null, function(data) {
      lastActionMessage = data && data.message ? String(data.message) : "Не удалось открыть PinePods."
    })
  }

  function pauseLocal() {
    run(["pause"], null, function(data) {
      lastActionMessage = data && data.message ? String(data.message) : "Не удалось поставить паузу."
      if (data && data.player) applyPlayer(data.player)
      else refreshPlayer()
    })
  }

  function setNotifyInbox(enabled) {
    run(["set-notify", "--enabled", enabled ? "1" : "0"], null, function(data) {
      if (data && data.ok === true) notifyInbox = data.notifyInbox === true
      lastActionMessage = notifyInbox ? "Уведомления о входящих включены" : "Уведомления о входящих выключены"
    })
  }

  function afterMutation(data) {
    if (!data || data.ok !== true) {
      lastActionMessage = data && data.message ? String(data.message) : "Сервер не принял изменение очереди."
      if (data && data.state) {
        linkState = String(data.state)
        message = lastActionMessage
      }
      return
    }
    lastActionMessage = ""
    refresh()
  }

  function applyPlayer(player) {
    var p = player || ({})
    playerAvailable = p.available === true
    playerPlaying = p.playing === true
    playerPaused = p.paused === true
    playerIdentity = Model.clip(p.identity || "", 80)
    playerTitle = (p.available === true) ? Model.clip(p.title || "", 200) : ""
    playerPodcast = Model.clip(p.podcast || "", 120)
    playerEpisodeId = Model.asInt(p.episodeId, -1)
    playerPosition = Math.max(0, Number(p.position) || 0)
    playerDuration = Math.max(0, Number(p.duration) || 0)
  }

  function applyStatus(data) {
    if (!data || typeof data !== "object") {
      linkState = "error"
      message = "Не удалось прочитать ответ сервера"
      return
    }
    hasKey = data.hasKey === true
    serverUrl = Model.clip(data.serverUrl || "", 2048)
    if (data.notifyInbox === true || data.notifyInbox === false)
      notifyInbox = data.notifyInbox === true
    applyPlayer(data.player)
    if (data.ok === true && data.state === "ready") {
      linkState = "ready"
      message = "Подключено"
      userId = Model.asInt(data.userId, -1)
      inboxSupported = data.inboxSupported === true
      inboxCount = inboxSupported ? Math.max(0, Model.asInt(data.inboxCount, 0)) : 0
      inbox = inboxSupported ? sanitizeQueue(data.inbox) : []
      inboxTotal = inboxSupported ? Math.max(inbox.length, Model.asInt(data.inboxTotal, inboxCount)) : 0
      queue = sanitizeQueue(data.queue)
      queueTotal = Math.max(queue.length, Model.asInt(data.queueTotal, queue.length))
      maybeNotifyInbox()
      return
    }
    linkState = data.state ? String(data.state) : "error"
    message = data.message ? Model.clip(data.message, 180) : Model.statusLabel(linkState)
    if (lastActionMessage === "Сохранено" || lastActionMessage === "Сохраняю и проверяю…")
      lastActionMessage = message
    if (linkState !== "ready") {
      queue = []
      queueTotal = 0
      inbox = []
      inboxTotal = 0
      inboxSupported = false
      inboxCount = 0
    }
  }

  function sanitizeQueue(rows) {
    var source = Array.isArray(rows) ? rows : []
    var out = []
    for (var i = 0; i < source.length && out.length < 20; i++) {
      var row = source[i]
      if (!row) continue
      var id = Model.asInt(row.episodeId, -1)
      if (id < 0) continue
      out.push({
        episodeId: id,
        title: Model.clip(row.title || "", 200),
        podcast: Model.clip(row.podcast || "", 120),
        isYoutube: row.isYoutube === true,
        queued: row.queued === true,
        queuePosition: row.queuePosition
      })
    }
    return out
  }

  function maybeNotifyInbox() {
    if (!inboxSupported) return
    if (!_inboxPrimed) {
      _seenInbox = inboxCount
      _inboxPrimed = true
      return
    }
    if (notifyInbox && inboxCount > _seenInbox) {
      var added = inboxCount - _seenInbox
      var body = added === 1 ? "Во входящих новый выпуск" : ("Во входящих новых выпусков: " + added)
      run(["notify", "--title", "PinePods", "--body", body], null, function() {})
    }
    _seenInbox = inboxCount
  }

  function run(args, stdinText, callback) {
    if (proc.running) {
      _pending = { args: args, stdinText: stdinText, callback: callback }
      return
    }
    busy = true
    proc.callback = callback
    proc.stdinText = stdinText
    proc.stdinEnabled = stdinText !== null
    proc.command = ["python3", root.helperPath].concat(args)
    proc.running = true
  }

  function helperMissingMessage() {
    return "Не удалось запустить помощник плагина. Проверьте, что установлен python3 и файл bin/pinepods-companion."
  }

  Process {
    id: proc
    property var callback: null
    property string stdinText: ""
    stdout: StdioCollector { waitForEnd: true }
    stderr: StdioCollector { waitForEnd: true }

    onStarted: {
      if (stdinEnabled) {
        if (stdinText !== "") write(stdinText)
        stdinEnabled = false
      }
    }

    onExited: function(exitCode) {
      var text = stdout ? String(stdout.text || "") : ""
      var err = stderr ? String(stderr.text || "") : ""
      var data = null
      try { data = JSON.parse(text) } catch (e) { data = null }
      if (!data || typeof data !== "object") {
        data = { ok: false, state: "error", message: root.helperMissingMessage() }
        if (err) data.message = root.helperMissingMessage()
      }
      var cb = callback
      callback = null
      stdinText = ""
      stdinEnabled = false
      root.busy = false
      if (cb) cb(data)
      if (root._pending) {
        var next = root._pending
        root._pending = null
        root.run(next.args, next.stdinText, next.callback)
      }
    }
  }

  Timer {
    id: refreshTimer
    interval: root.refreshIntervalMin * 60 * 1000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Timer {
    id: playerTimer
    interval: 2000
    repeat: true
    running: true
    onTriggered: root.refreshPlayer()
  }
}
