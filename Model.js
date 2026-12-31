// Display helpers. No QML imports and no network state.

function clip(text, max) {
  var value = String(text || "").replace(/\s+/g, " ").trim()
  var limit = Math.max(1, Number(max) || 1)
  if (value.length <= limit) return value
  return value.substring(0, Math.max(0, limit - 1)).replace(/\s+$/, "") + "…"
}

function asInt(value, fallback) {
  var n = Number(value)
  if (!isFinite(n)) return fallback
  return Math.floor(n)
}

function queueRows(queue, limit) {
  var list = Array.isArray(queue) ? queue : []
  var cap = Math.max(0, asInt(limit, 6))
  return list.slice(0, cap)
}

function inboxRows(inbox, limit) {
  return queueRows(inbox, limit)
}

function formatClock(seconds) {
  var total = Math.max(0, Math.floor(Number(seconds) || 0))
  var hours = Math.floor(total / 3600)
  var minutes = Math.floor((total % 3600) / 60)
  var secs = total % 60
  var mm = (hours > 0 && minutes < 10 ? "0" : "") + String(minutes)
  var ss = (secs < 10 ? "0" : "") + String(secs)
  if (hours > 0) return String(hours) + ":" + mm + ":" + ss
  return String(minutes) + ":" + ss
}

function statusLabel(linkState) {
  switch (String(linkState || "")) {
    case "ready": return "Подключено"
    case "missing_key": return "Нужны адрес сервера и API-ключ"
    case "bad_key": return "Ключ не принят"
    case "bad_url": return "Адрес сервера указан неверно"
    case "unreachable": return "Сервер недоступен"
    case "error": return "Не удалось прочитать ответ сервера"
    default: return "Проверка сервера…"
  }
}
