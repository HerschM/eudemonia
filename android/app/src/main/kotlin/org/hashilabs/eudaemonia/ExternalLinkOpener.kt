package org.hashilabs.eudaemonia

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri

/**
 * Hands a web address to the phone's browser when the user taps a link in the app (the privacy
 * policy in Settings). Only `https` addresses are accepted, and only an activity may call it: no
 * service or receiver opens a browser.
 */
object ExternalLinkOpener {
    const val CHANNEL = "org.hashilabs.eudaemonia/external_links"
    const val METHOD_OPEN = "open"
    const val ARGUMENT_URL = "url"

    private const val SCHEME = "https://"

    fun isAllowed(url: String?): Boolean =
        url != null && url.startsWith(SCHEME) && url.length > SCHEME.length && url.none { it.isWhitespace() }

    /** False when the address is not allowed or no app on the phone opens web pages. */
    fun open(activity: Activity, url: String?): Boolean {
        if (!isAllowed(url)) return false
        return try {
            activity.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addCategory(Intent.CATEGORY_BROWSABLE))
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }
}
