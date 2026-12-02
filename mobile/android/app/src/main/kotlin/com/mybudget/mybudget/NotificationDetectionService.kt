package com.mybudget.mybudget

import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import java.security.MessageDigest
import org.json.JSONArray
import org.json.JSONObject

/**
 * Reads only apps explicitly selected by the user. Notification text is used
 * transiently on-device and is never persisted or sent to the API.
 */
class NotificationDetectionService : NotificationListenerService() {
    override fun onNotificationPosted(sbn: StatusBarNotification) {
        val prefs = getSharedPreferences(PREFS, MODE_PRIVATE)
        if (!prefs.getBoolean("enabled", false)) return
        val allowed = prefs.getStringSet("selected_packages", emptySet()) ?: emptySet()
        if (sbn.packageName !in allowed) return

        val extras = sbn.notification.extras
        val text = listOf(
            extras.getCharSequence("android.title"),
            extras.getCharSequence("android.text"),
            extras.getCharSequence("android.bigText"),
            extras.getCharSequence("android.subText"),
        ).filterNotNull().joinToString(" ").take(MAX_TEXT_LENGTH)

        // Require an explicit FCFA/XOF/XAF marker and a payment-related word.
        // This intentionally favors missed matches over creating false entries.
        val match = AMOUNT_REGEX.find(text) ?: return
        val normalized = text.lowercase()
        val isIncome = INCOME_WORDS.any(normalized::contains)
        val isExpense = EXPENSE_WORDS.any(normalized::contains)
        if (!isIncome && !isExpense) return

        val amount = match.groupValues[1]
            .replace(Regex("[\\s.,\\u00a0]"), "")
            .toLongOrNull() ?: return
        if (amount <= 0 || amount > MAX_AMOUNT) return

        val candidates = try {
            JSONArray(prefs.getString("candidates", "[]") ?: "[]")
        } catch (_: Exception) {
            JSONArray()
        }
        val id = sha256("${sbn.key}:${sbn.postTime}")
        if ((0 until candidates.length()).any { candidates.optJSONObject(it)?.optString("id") == id }) return

        val appName = try {
            packageManager.getApplicationLabel(packageManager.getApplicationInfo(sbn.packageName, 0)).toString()
        } catch (_: Exception) {
            sbn.packageName
        }
        val candidate = JSONObject()
            .put("id", id)
            .put("amount", amount)
            .put("type", if (isIncome && !isExpense) "income" else "expense")
            .put("source", appName)
            .put("timestamp", sbn.postTime)

        val updated = JSONArray()
        // Retain at most 20 unreviewed candidates, newest first.
        updated.put(candidate)
        for (index in 0 until candidates.length()) {
            val existing = candidates.optJSONObject(index) ?: continue
            if (existing.optString("id") != id && updated.length() < MAX_CANDIDATES) {
                updated.put(existing)
            }
        }
        prefs.edit().putString("candidates", updated.toString()).apply()
    }

    companion object {
        const val PREFS = "mybudget_notification_detection"
        private const val MAX_TEXT_LENGTH = 1800
        private const val MAX_CANDIDATES = 20
        private const val MAX_AMOUNT = 1_000_000_000L
        private val AMOUNT_REGEX = Regex(
            "(?i)([0-9]{1,3}(?:[ .,'’\\u00a0][0-9]{3})+|[0-9]+)\\s*(?:F\\s?CFA|FCFA|XOF|XAF)\\b"
        )
        private val INCOME_WORDS = listOf("reçu", "recu", "received", "deposit", "dépôt", "depot", "credit")
        private val EXPENSE_WORDS = listOf("paiement", "payment", "achat", "purchase", "transfert", "transfer", "retrait", "withdrawal", "débit", "debit")

        fun dismissCandidate(context: android.content.Context, id: String?) {
            if (id.isNullOrBlank()) return
            val prefs = context.getSharedPreferences(PREFS, MODE_PRIVATE)
            val current = try {
                JSONArray(prefs.getString("candidates", "[]") ?: "[]")
            } catch (_: Exception) {
                JSONArray()
            }
            val kept = JSONArray()
            for (index in 0 until current.length()) {
                val candidate = current.optJSONObject(index) ?: continue
                if (candidate.optString("id") != id) kept.put(candidate)
            }
            prefs.edit().putString("candidates", kept.toString()).apply()
        }

        private fun sha256(value: String): String = MessageDigest.getInstance("SHA-256")
            .digest(value.toByteArray())
            .joinToString("") { "%02x".format(it) }
    }
}
