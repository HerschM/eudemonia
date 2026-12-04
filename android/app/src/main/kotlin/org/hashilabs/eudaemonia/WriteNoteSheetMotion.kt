package org.hashilabs.eudaemonia

import android.os.Build
import android.view.View
import android.view.Window
import android.view.WindowInsets
import android.view.WindowInsetsAnimation
import android.view.animation.DecelerateInterpolator
import androidx.annotation.RequiresApi

/**
 * Where the compose window's sheet sits; pure so it can be unit-tested.
 *
 * The sheet rests on whatever covers the bottom of the screen: the keyboard, or the navigation bar
 * when the keyboard is away. The first time the keyboard comes up, the sheet comes up with it as one
 * piece: it starts a full sheet height lower and reaches its place as the keyboard reaches its own.
 */
object WriteNoteSheetPlacement {

    /** The height the sheet must stay clear of at the bottom of the window. */
    fun bottomInset(keyboard: Int, systemBars: Int): Int = maxOf(keyboard, systemBars, 0)

    /**
     * The sheet's vertical shift from the bottom edge of the window (negative is up).
     * [entrance] runs 0 to 1 while the sheet comes up with the keyboard and is 1 ever after.
     */
    fun translationY(bottomInset: Int, sheetHeight: Int, entrance: Float): Float =
        -bottomInset + (1f - entrance.coerceIn(0f, 1f)) * sheetHeight
}

/**
 * Keeps [sheet] on top of the keyboard, frame by frame, and brings it in together with the keyboard
 * instead of first showing it at the bottom and then pushing it up (user report 2026-12-04: "first
 * the box pops up, then after a while the keyboard opens up underneath").
 *
 * Android gives a window the keyboard only once it has the focus, which on the lock screen is about
 * half a second after it is shown (the system's own transition); until then only the dimmed screen
 * is visible. If no keyboard has started to come by [fallbackDelayMs] after the focus (a hardware
 * keyboard, a keyboard app that fails), the sheet comes up by itself.
 *
 * Needs Android 11 (insets animation callbacks). Before that the window is resized by the system
 * and the sheet is simply shown; [attach] does nothing there.
 */
class WriteNoteSheetMotion(
    private val window: Window,
    private val root: View,
    private val sheet: View,
    private val fallbackDelayMs: Long = 450,
) {

    private var entered = false
    private var entering = false
    private var keyboardMoving = false
    private var fallbackPosted = false

    private val fallback = Runnable { if (!entered && !entering) enterAlone() }

    fun attach() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            entered = true
            return
        }
        attachFollowingTheKeyboard()
    }

    /** The window has the focus: the keyboard has been asked for; start waiting for it. */
    fun onWindowFocused() {
        if (entered || entering || fallbackPosted) return
        fallbackPosted = true
        root.postDelayed(fallback, fallbackDelayMs)
    }

    fun detach() {
        root.removeCallbacks(fallback)
        sheet.animate().cancel()
    }

    @RequiresApi(Build.VERSION_CODES.R)
    private fun attachFollowingTheKeyboard() {
        window.setDecorFitsSystemWindows(false)
        sheet.alpha = 0f

        root.setOnApplyWindowInsetsListener { _, insets ->
            if (!keyboardMoving) {
                if (!entered && !entering && insets.isVisible(WindowInsets.Type.ime())) {
                    // The keyboard is simply there (animations switched off, or it was already up).
                    markEntered()
                }
                if (entered) place(insets, entrance = 1f)
            }
            insets
        }

        root.setWindowInsetsAnimationCallback(object :
            WindowInsetsAnimation.Callback(DISPATCH_MODE_STOP) {

            override fun onPrepare(animation: WindowInsetsAnimation) {
                if (isKeyboard(animation)) keyboardMoving = true
            }

            override fun onStart(
                animation: WindowInsetsAnimation,
                bounds: WindowInsetsAnimation.Bounds,
            ): WindowInsetsAnimation.Bounds {
                // The root insets already describe where the keyboard will end up.
                val comingUp = root.rootWindowInsets?.isVisible(WindowInsets.Type.ime()) == true
                if (isKeyboard(animation) && !entered && comingUp) {
                    entering = true
                    root.removeCallbacks(fallback)
                    sheet.animate().cancel()
                    sheet.alpha = 1f
                }
                return bounds
            }

            override fun onProgress(
                insets: WindowInsets,
                runningAnimations: MutableList<WindowInsetsAnimation>,
            ): WindowInsets {
                val keyboard = runningAnimations.firstOrNull { isKeyboard(it) } ?: return insets
                if (entering) {
                    place(insets, entrance = keyboard.interpolatedFraction)
                } else if (entered) {
                    place(insets, entrance = 1f)
                }
                return insets
            }

            override fun onEnd(animation: WindowInsetsAnimation) {
                if (!isKeyboard(animation)) return
                keyboardMoving = false
                if (entering) markEntered()
                if (entered) root.rootWindowInsets?.let { place(it, entrance = 1f) }
            }
        })
    }

    @RequiresApi(Build.VERSION_CODES.R)
    private fun isKeyboard(animation: WindowInsetsAnimation): Boolean =
        animation.typeMask and WindowInsets.Type.ime() != 0

    private fun markEntered() {
        entering = false
        entered = true
        root.removeCallbacks(fallback)
        sheet.alpha = 1f
    }

    @RequiresApi(Build.VERSION_CODES.R)
    private fun place(insets: WindowInsets, entrance: Float) {
        val bottom = WriteNoteSheetPlacement.bottomInset(
            keyboard = insets.getInsets(WindowInsets.Type.ime()).bottom,
            systemBars = insets.getInsets(WindowInsets.Type.systemBars()).bottom,
        )
        sheet.translationY = WriteNoteSheetPlacement.translationY(bottom, sheet.height, entrance)
    }

    /** No keyboard came: the sheet slides up from the bottom edge by itself. */
    private fun enterAlone() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        val insets = root.rootWindowInsets
        val bottom = if (insets == null) {
            0
        } else {
            WriteNoteSheetPlacement.bottomInset(
                keyboard = insets.getInsets(WindowInsets.Type.ime()).bottom,
                systemBars = insets.getInsets(WindowInsets.Type.systemBars()).bottom,
            )
        }
        markEntered()
        sheet.translationY = WriteNoteSheetPlacement.translationY(bottom, sheet.height, entrance = 0f)
        sheet.animate()
            .translationY(WriteNoteSheetPlacement.translationY(bottom, sheet.height, entrance = 1f))
            .setDuration(180)
            .setInterpolator(DecelerateInterpolator())
            .start()
    }
}
