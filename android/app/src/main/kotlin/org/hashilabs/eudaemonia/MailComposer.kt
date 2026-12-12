package org.hashilabs.eudaemonia

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build

/**
 * Hands a mail draft to the phone's mail app when the user taps `Send feedback` in Settings. Only a
 * plain address is accepted, and only an activity may call it: no service or receiver opens a mail
 * app. The app sends nothing itself; the draft's body is empty except for a last line that names
 * the build, so a report says which version it is about.
 */
object MailComposer {
    const val CHANNEL = "org.hashilabs.eudaemonia/mail"
    const val METHOD_COMPOSE = "compose"
    const val ARGUMENT_TO = "to"
    const val ARGUMENT_SUBJECT = "subject"

    private val FORBIDDEN = charArrayOf('?', '&', ',', ';')

    /**
     * One address with something on both sides of its single `@`, and no whitespace and none of
     * `?`, `&`, `,` and `;`: nothing that could add a second recipient or a field to the draft.
     */
    fun isPlainAddress(to: String?): Boolean {
        if (to == null) return false
        if (to.any { it.isWhitespace() || it in FORBIDDEN }) return false
        if (to.count { it == '@' } != 1) return false
        val at = to.indexOf('@')
        return at > 0 && at < to.length - 1
    }

    /** `Eudae 1.0.0 (4) · Android 16 · Pixel 7a`. */
    fun buildLine(versionName: String, versionCode: Long, androidRelease: String, model: String): String =
        "Eudae $versionName ($versionCode) · Android $androidRelease · $model"

    /** Two empty lines to write in, then [line]. */
    fun bodyWith(line: String): String = "\n\n$line"

    /** False when the address is refused or no mail app on the phone takes the draft. */
    fun compose(activity: Activity, to: String?, subject: String?): Boolean {
        if (!isPlainAddress(to)) return false
        val intent = Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:")).apply {
            putExtra(Intent.EXTRA_EMAIL, arrayOf(to))
            putExtra(Intent.EXTRA_SUBJECT, subject ?: "")
            putExtra(Intent.EXTRA_TEXT, bodyWith(currentBuildLine(activity)))
        }
        return try {
            activity.startActivity(intent)
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    @Suppress("DEPRECATION")
    private fun currentBuildLine(activity: Activity): String {
        var name = "unknown"
        var code = 0L
        try {
            val info = activity.packageManager.getPackageInfo(activity.packageName, 0)
            name = info.versionName ?: name
            code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode else info.versionCode.toLong()
        } catch (e: PackageManager.NameNotFoundException) {
            // The line then names no version; the draft is still worth sending.
        }
        return buildLine(name, code, Build.VERSION.RELEASE ?: "", Build.MODEL ?: "")
    }
}
